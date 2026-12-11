"""Parser für die Ausgaben von scintilla-doctor und snapper (ohne Qt, damit testbar)."""

import csv
import io
import re

STATUSES = ("OK", "NOTE", "WARN", "FAIL", "SKIP")

_ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
_RULE = re.compile(r"^── (?P<title>.+?) ─{3,}(?: (?P<extra>.*))?$")
_REPORT = re.compile(r"^\[(?P<status>OK|NOTE|WARN|FAIL|SKIP)\]\s+(?P<rest>.*)$")
# Die Größe kann fehlen (Journal: vorher unbekannt).
_CLEAN = re.compile(r"^\[(?P<group>[^\]]+)\]\s+(?:(?P<size>\d[\d.]*[KMGT]?B)\s+)?(?P<text>.*)$")
_RESULT = re.compile(r"^(?P<warns>\d+) warnings? · (?P<fails>\d+) failures?$")
_PACMAN = re.compile(r"pacman: (?P<count>\d+) pending(?: \((?P<source>[^)]*)\))?")
_AUR = re.compile(r"AUR: (?P<count>\d+) pending")

# Spalten von report() in scintilla-doctor: Status %-8s, Name %-12s, ein Leerzeichen, Detail.
_NAME_START, _NAME_WIDTH = 8, 12


# Entfernt Farbcodes, falls die Ausgabe doch aus einem Terminal stammt.
def strip_ansi(text):
    return _ANSI.sub("", text)


# Teilt den Rest einer Ergebniszeile in Name und Detail (feste Spaltenbreite, Namen mit Leerzeichen).
def _split_name(line, rest):
    end = _NAME_START + _NAME_WIDTH
    if len(line) > end and line[end] == " " and line[_NAME_START - 1] == " " and line[_NAME_START] != " ":
        return line[_NAME_START:end].strip(), line[end + 1:].strip()
    name, _, detail = rest.partition(" ")
    return name.strip(), detail.strip()


# Liest Pacman- und AUR-Zähler aus dem Detail der Prüfung Updates.
def parse_updates_detail(detail):
    pacman = _PACMAN.search(detail or "")
    aur = _AUR.search(detail or "")
    result = {
        "known": pacman is not None,
        "pacman": int(pacman.group("count")) if pacman else 0,
        "aur": int(aur.group("count")) if aur else 0,
        "source": (pacman.group("source") or "") if pacman else "",
    }
    result["total"] = result["pacman"] + result["aur"]
    return result


# Zerlegt die Ausgabe von "scintilla-doctor" (ohne Terminal) in Prüfungen, Aufräumen und Ergebnis.
def parse_doctor(text):
    checks, clean_items = [], []
    counts = {status: 0 for status in STATUSES}
    header, clean_summary, section = "", "", ""
    warnings = failures = None
    for raw in strip_ansi(text).splitlines():
        line = raw.rstrip()
        if not line:
            continue
        rule = _RULE.match(line)
        if rule:
            section = rule.group("title")
            if section == "Scintilla Doctor":
                header = (rule.group("extra") or "").strip()
            elif section == "Clean":
                clean_summary = (rule.group("extra") or "").strip()
            continue
        report = _REPORT.match(line)
        if report:
            status = report.group("status")
            name, detail = _split_name(line, report.group("rest"))
            if section == "Clean":
                clean_summary = clean_summary or detail
                continue
            checks.append({"status": status, "name": name, "detail": detail})
            counts[status] += 1
            continue
        clean = _CLEAN.match(line) if section == "Clean" else None
        if clean:
            clean_items.append({k: clean.group(k) or "" for k in ("group", "size", "text")})
            continue
        result = _RESULT.match(line)
        if result:
            warnings, failures = int(result.group("warns")), int(result.group("fails"))

    updates = {"known": False, "pacman": 0, "aur": 0, "total": 0, "source": ""}
    for check in checks:
        if check["name"] == "Updates" and check["status"] != "SKIP":
            updates = parse_updates_detail(check["detail"])
    return {
        "header": header,
        "checks": checks,
        "counts": counts,
        "warnings": counts["WARN"] if warnings is None else warnings,
        "failures": counts["FAIL"] if failures is None else failures,
        "clean": {"summary": clean_summary, "items": clean_items},
        "updates": updates,
        "complete": warnings is not None,
    }


# Liest "snapper --csvout list --columns number,type,date,description,userdata"; neueste zuerst, ohne Nummer 0.
def parse_snapper_csv(text):
    snapshots = []
    for row in csv.DictReader(io.StringIO(text or "")):
        try:
            number = int((row.get("number") or "").strip())
        except ValueError:
            continue
        if number <= 0:
            continue
        userdata = row.get("userdata") or ""
        snapshots.append({
            "number": number,
            "type": (row.get("type") or "").strip(),
            "date": (row.get("date") or "").strip(),
            "description": (row.get("description") or "").strip(),
            "important": "important=yes" in userdata,
        })
    snapshots.sort(key=lambda s: s["number"], reverse=True)
    return snapshots


# Liest die Treiberversion aus /proc/driver/nvidia/version (leer, wenn keine).
def parse_nvidia_version(text):
    for line in (text or "").splitlines():
        if line.startswith("NVRM"):
            match = re.search(r"\s(\d+\.\d+(?:\.\d+)*)\s", line + " ")
            if match:
                return match.group(1)
    return ""


# Sucht den Gerätenamen in pci.ids (Inhalt, Hersteller- und Geräte-ID ohne 0x, klein).
def parse_pci_name(text, vendor, device):
    in_vendor = False
    for line in (text or "").splitlines():
        if not line or line.startswith("#"):
            continue
        if not line.startswith("\t"):
            in_vendor = line.startswith(vendor + "  ")
            continue
        if in_vendor and not line.startswith("\t\t") and line[1:].startswith(device + "  "):
            return line[1 + len(device):].strip()
    return ""


# Liest den Repo-Pfad aus dem installierten scintilla-install (leer, wenn nicht ersetzt).
def parse_install_repo(text):
    match = re.search(r'^readonly REPO="([^"]*)"', text or "", re.M)
    if not match or match.group(1) == "@REPO@":
        return ""
    return match.group(1)


# Liest die key=value-Zeilen von "scintilla-power status".
def parse_power_status(text):
    keys = {"mode": "mode", "ppd": "ppd", "epp": "epp", "scx": "scx", "scx_flags": "scxFlags",
            "nvidia_pm": "nvidiaPm", "nvidia_status": "nvidiaStatus"}
    result = {}
    for line in text.splitlines():
        key, sep, value = line.partition("=")
        if not sep:
            continue
        if key == "gaming":
            result["gaming"] = value.strip() == "yes"
        elif key in keys:
            result[keys[key]] = value.strip()
    return result


# Liest "scintilla-proton status" (key=value); valid ist falsch, wenn keine bekannte Zeile dabei war.
def parse_proton_status(text):
    result = {"valid": False, "installed": [], "latest": "", "steamRunning": False}
    for line in text.splitlines():
        key, sep, value = line.partition("=")
        value = value.strip()
        if not sep or key not in ("installed", "latest", "steam_running"):
            continue
        result["valid"] = True
        if key == "installed":
            result["installed"] = [name.strip() for name in value.split(",") if name.strip()]
        elif key == "latest":
            result["latest"] = value
        else:
            result["steamRunning"] = value == "yes"
    return result


# Gibt die Namen der installierten Pakete aus den Ordnernamen der pacman-Datenbank zurück (name-version-release).
def parse_pacman_local(entries):
    return {entry.rsplit("-", 2)[0] for entry in entries if entry.count("-") >= 2}
