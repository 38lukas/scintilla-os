"""Datensammler für das Dashboard: lesen nur, ohne sudo und ohne Qt (damit testbar)."""

import glob
import grp
import json
import os
import platform
import pwd
import shutil
import socket
import subprocess
import time
from pathlib import Path

from . import parsers

try:
    import psutil
except ImportError:  # Ohne psutil zeigt das Dashboard nur, was es aus /proc und /sys bekommt.
    psutil = None

COMMANDS_DIR = "/usr/local/bin"
DEFAULT_REPO = Path.home() / "code" / "scintilla-os"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "scintilla-orbit"
DOCTOR_CACHE = CACHE_DIR / "doctor.json"
PCI_IDS = ("/usr/share/hwdata/pci.ids", "/usr/share/misc/pci.ids")
NVIDIA_VENDOR = "0x10de"
# Fester Pfad: Nur für ihn gilt die polkit-Aktion org.scintilla.power (pkexec ohne Passwort).
POWER_HELPER = "/usr/local/bin/scintilla-power"
POWER_MODES = ("power-saver", "balanced", "performance", "gaming")
# Nur zum Testen: Datei mit einer status-Ausgabe statt des echten Befehls (Screenshots ohne Netz und Steam).
PROTON_FIXTURE_ENV = "SCINTILLA_ORBIT_PROTON_STATUS"
STEAM_LAUNCH_OPTIONS = "prime-run gamemoderun mangohud %command%"
# Englische Ausgabe, damit das Auslesen unabhängig von der Systemsprache klappt.
C_ENV = {**os.environ, "LC_ALL": "C", "GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0"}


# Führt einen Befehl nur lesend aus; gibt (Exit-Code, Ausgabe) zurück, (None, "") wenn er fehlt oder hängt.
def run(args, timeout=10):
    try:
        done = subprocess.run(args, capture_output=True, text=True, timeout=timeout, env=C_ENV,
                              stdin=subprocess.DEVNULL, check=False)
    except (OSError, subprocess.SubprocessError):
        return None, ""
    return done.returncode, done.stdout


# Liest eine Textdatei; leer, wenn sie fehlt oder nicht lesbar ist.
def read_text(path):
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


# Findet einen Scintilla-Befehl im PATH oder in /usr/local/bin (leer, wenn er fehlt).
def find_command(name):
    found = shutil.which(name)
    if found:
        return found
    candidate = Path(COMMANDS_DIR) / name
    return str(candidate) if os.access(candidate, os.X_OK) else ""


# Gibt den Vornamen aus dem Benutzerkonto zurück, sonst den Benutzernamen.
def user_name():
    try:
        entry = pwd.getpwuid(os.getuid())
    except KeyError:
        return ""
    full = entry.pw_gecos.split(",")[0].strip()
    return full.split()[0] if full else entry.pw_name.split("-")[0].capitalize()


# Fragt die Plasma-Version einmal bei plasmashell ab (leer ohne Plasma).
def plasma_version():
    code, out = run(["plasmashell", "--version"], timeout=5)
    if code != 0:
        return ""
    return out.strip().rpartition(" ")[2]


# Wählt die aussagekräftigste Temperatur (CPU-Paket zuerst).
def cpu_temperature(sensors):
    preferred = (("coretemp", "Package id 0"), ("k10temp", "Tctl"), ("zenpower", "Tdie"), ("acpitz", ""))
    for chip, label in preferred:
        for entry in sensors.get(chip, []):
            if entry.label == label or not label:
                return float(entry.current)
    for entries in sensors.values():
        if entries:
            return float(entries[0].current)
    return None


# Prüft in /sys, ob ein Netzteil angeschlossen ist (None: unbekannt).
def mains_online(sysroot=""):
    for supply in glob.glob(f"{sysroot}/sys/class/power_supply/*"):
        if read_text(f"{supply}/type").strip() == "Mains":
            return read_text(f"{supply}/online").strip() == "1"
    return None


# Sammelt Akku und Netzteil.
def battery():
    info = psutil.sensors_battery() if psutil else None
    if info is None:
        return {"present": False, "percent": 0, "plugged": mains_online(), "secsLeft": -1}
    plugged = info.power_plugged if info.power_plugged is not None else mains_online()
    secs = info.secsleft if isinstance(info.secsleft, int) and info.secsleft > 0 else -1
    return {"present": True, "percent": round(info.percent), "plugged": plugged, "secsLeft": secs}


# Belegung der Laufwerke / und /home.
def disks(mounts=("/", "/home")):
    result = []
    for mount in mounts:
        try:
            usage = psutil.disk_usage(mount) if psutil else shutil.disk_usage(mount)
        except OSError:
            continue
        percent = usage.used / usage.total * 100 if usage.total else 0
        result.append({"mount": mount, "used": usage.used, "total": usage.total, "percent": round(percent, 1)})
    return result


# Laufende Werte des Systems: CPU, RAM, Temperatur, Akku, Laufwerke, Laufzeit.
def system_stats():
    stats = {"hostname": socket.gethostname(), "kernel": platform.release(),
             "cpu": 0.0, "ramUsed": 0, "ramTotal": 0, "ramPercent": 0.0, "temp": None, "uptime": 0}
    if psutil:
        stats["cpu"] = psutil.cpu_percent(interval=None)
        memory = psutil.virtual_memory()
        stats.update(ramUsed=memory.total - memory.available, ramTotal=memory.total, ramPercent=memory.percent)
        stats["uptime"] = int(time.time() - psutil.boot_time())
        try:
            stats["temp"] = cpu_temperature(psutil.sensors_temperatures())
        except (OSError, AttributeError):
            pass
    else:
        uptime = read_text("/proc/uptime").split()
        stats["uptime"] = int(float(uptime[0])) if uptime else 0
    stats["battery"] = battery()
    stats["disks"] = disks()
    return stats


# Zustand der Nvidia-Karte nur aus /sys und /proc: weckt die Karte nie auf (kein nvidia-smi, kein lspci).
def gpu_status(sysroot=""):
    status = {"present": False, "state": "none", "rawState": "", "name": "", "driver": "", "slot": ""}
    for device in sorted(glob.glob(f"{sysroot}/sys/bus/pci/devices/*")):
        if read_text(f"{device}/vendor").strip() != NVIDIA_VENDOR:
            continue
        if not read_text(f"{device}/class").strip().startswith("0x03"):
            continue
        raw = read_text(f"{device}/power/runtime_status").strip()
        state = {"suspended": "sleeping", "suspending": "sleeping", "active": "active", "resuming": "active"}
        device_id = read_text(f"{device}/device").strip().removeprefix("0x").lower()
        name = ""
        for ids in PCI_IDS:
            name = parsers.parse_pci_name(read_text(f"{sysroot}{ids}"), "10de", device_id)
            if name:
                break
        status.update(present=True, rawState=raw, state=state.get(raw, "unknown"),
                      name=name or "NVIDIA GPU", slot=os.path.basename(device))
        break
    status["driver"] = parsers.parse_nvidia_version(read_text(f"{sysroot}/proc/driver/nvidia/version"))
    return status


# Findet das Scintilla-OS-Repo wie scintilla-install (dort eingetragener Pfad, sonst ~/code/scintilla-os).
def scintilla_repo():
    installed = find_command("scintilla-install")
    repo = parsers.parse_install_repo(read_text(installed)) if installed else ""
    return repo if repo and Path(repo, "install.sh").is_file() else str(DEFAULT_REPO)


# Zählt Commits, die schon geholt, aber noch nicht übernommen sind; ohne fetch (None: unbekannt).
def commits_behind(repo):
    if not Path(repo, ".git").exists():
        return None
    code, out = run(["git", "-C", repo, "rev-list", "--count", "HEAD..@{u}"], timeout=5)
    if code != 0:
        return None
    try:
        return int(out.strip())
    except ValueError:
        return None


# Liest die Snapper-Schnappschüsse von / ohne sudo; ohne Rechte oder Snapper ein Leerzustand mit Grund.
def snapshots():
    if not find_command("snapper"):
        return {"available": False, "reason": "Snapper is not installed. Set it up with the Snapshots area.",
                "items": []}
    code, out = run(["snapper", "--csvout", "-c", "root", "list",
                     "--columns", "number,type,date,description,userdata"], timeout=15)
    if code != 0:
        return {"available": False, "reason": "Snapshots are not readable for your user. "
                "Run the Snapshots area to set up Snapper.", "items": []}
    return {"available": True, "reason": "", "items": parsers.parse_snapper_csv(out)}


# Lädt das zuletzt gespeicherte Doctor-Ergebnis (None, wenn keins da ist).
def load_doctor_cache(path=DOCTOR_CACHE):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) and "checks" in data else None


# Speichert das Doctor-Ergebnis für den nächsten Start.
def save_doctor_cache(data, path=DOCTOR_CACHE):
    try:
        Path(path).parent.mkdir(parents=True, exist_ok=True)
        tmp = Path(f"{path}.tmp")
        tmp.write_text(json.dumps(data, indent=1), encoding="utf-8")
        tmp.replace(path)
    except OSError:
        pass


# Gibt den Pfad von scintilla-power zurück (leer, wenn der Helfer nicht installiert ist).
def power_helper(path=POWER_HELPER):
    return path if os.access(path, os.X_OK) else ""


# Liest den Leistungsmodus über "scintilla-power status" (nur lesend, ohne root).
def power_status(helper=None):
    helper = power_helper() if helper is None else helper
    status = {"available": bool(helper), "mode": "unknown", "gaming": False, "ppd": "", "epp": "", "scx": "",
              "scxFlags": "", "nvidiaPm": "", "nvidiaStatus": ""}
    if not helper:
        return status
    code, out = run([helper, "status"], timeout=10)
    if code == 0:
        status.update(parsers.parse_power_status(out))
    return status


# Namen der Gruppen, in denen der Prozess gerade ist (erst nach dem Anmelden aktuell).
def session_groups():
    names = set()
    for gid in {os.getgid(), *os.getgroups()}:
        try:
            names.add(grp.getgrgid(gid).gr_name)
        except KeyError:
            pass
    return names


# Wahr, wenn der Benutzer in /etc/group als Mitglied der Gruppe eingetragen ist.
def group_has_member(group, user, sysroot=""):
    for line in read_text(f"{sysroot}/etc/group").splitlines():
        fields = line.split(":")
        if len(fields) >= 4 and fields[0] == group:
            return user in fields[3].split(",")
    return False


# Prüft die Spiele-Einrichtung nur über Dateien (pacman-Datenbank, Starter, Gruppen): führt nichts aus und weckt
# die Nvidia-Karte nicht. Jede Prüfung: Name, Status (OK oder WARN) und ein fester englischer Text.
def gaming_checks(sysroot="", home=None, user=None, groups=None):
    home = Path.home() if home is None else Path(home)
    user = pwd.getpwuid(os.getuid()).pw_name if user is None else user
    groups = session_groups() if groups is None else groups
    try:
        packages = parsers.parse_pacman_local(os.listdir(f"{sysroot}/var/lib/pacman/local"))
    except OSError:
        packages = set()
    checks = []

    def add(name, ok, good, bad):
        checks.append({"name": name, "status": "OK" if ok else "WARN", "detail": good if ok else bad})

    def has_file(path):
        return os.path.exists(f"{sysroot}{path}")

    add("prime-run", has_file("/usr/bin/prime-run"), "available, starts programs on the Nvidia GPU",
        "missing. Run: bash install.sh system")
    if "gamemode" not in packages:
        add("GameMode", False, "", "not installed. Run: bash install.sh gaming")
    elif "gamemode" in groups:
        add("GameMode", True, "installed, you are in the gamemode group", "")
    elif group_has_member("gamemode", user, sysroot):
        add("GameMode", False, "", "installed, but the gamemode group is not active yet. Log out and back in")
    else:
        add("GameMode", False, "", "installed, but you are not in the gamemode group. Run: bash install.sh gaming")
    add("MangoHud", "mangohud" in packages, "installed", "not installed. Run: bash install.sh gaming")
    add("Vulkan", "vulkan-icd-loader" in packages, "loader installed (vulkan-icd-loader)",
        "vulkan-icd-loader is missing. Run: bash install.sh system")
    add("Vulkan Nvidia", "nvidia-utils" in packages and has_file("/usr/share/vulkan/icd.d/nvidia_icd.json"),
        "driver installed (nvidia-utils)", "driver missing (nvidia-utils). Run: bash install.sh system")
    add("Vulkan Intel", "vulkan-intel" in packages and has_file("/usr/share/vulkan/icd.d/intel_icd.json"),
        "driver installed (vulkan-intel)", "driver missing (vulkan-intel). Run: bash install.sh system")
    execs = [line for line in read_text(home / ".local/share/applications/steam.desktop").splitlines()
             if line.startswith("Exec=")]
    if "steam" not in packages:
        add("Steam", False, "", "not installed. Run: bash install.sh gaming")
    else:
        add("Steam", bool(execs) and all(line.startswith("Exec=prime-run ") for line in execs),
            "launcher starts Steam with prime-run on the Nvidia GPU",
            "launcher does not use prime-run, games start on the Intel GPU. Run: bash install.sh gaming")
    return checks


# Zustand für die Karte: current, update, none (nicht installiert), offline (keine neueste Version bekannt).
def proton_state(installed, latest):
    if not installed:
        return "none"
    if not latest:
        return "offline"
    return "current" if latest in installed else "update"


# Liest "scintilla-proton status" (fragt das Netz, kann dauern); available ist falsch, wenn der Befehl fehlt.
def proton_status(helper=None, fixture=None):
    fixture = os.environ.get(PROTON_FIXTURE_ENV, "") if fixture is None else fixture
    helper = find_command("scintilla-proton") if helper is None else helper
    status = {"available": bool(helper or fixture), "installed": [], "latest": "", "steamRunning": False,
              "state": "missing"}
    if fixture:
        code, out = 0, read_text(fixture)
    elif helper:
        code, out = run([helper, "status"], timeout=60)
    else:
        return status
    parsed = parsers.parse_proton_status(out) if code == 0 else {"valid": False}
    if not parsed["valid"]:
        return {**status, "state": "error"}
    status.update(installed=parsed["installed"], latest=parsed["latest"], steamRunning=parsed["steamRunning"],
                  state=proton_state(parsed["installed"], parsed["latest"]))
    return status
