"""Brücke zwischen den Datensammlern und der QML-Oberfläche."""

import time
from concurrent.futures import ThreadPoolExecutor

from PySide6.QtCore import Property, QObject, QProcess, QTimer, Signal, Slot
from PySide6.QtGui import QGuiApplication

from . import claude, collectors, i18n, parsers, settings
from .claude_chat import ClaudeChat
from .runner import Runner

SYSTEM_INTERVAL_MS = 2000
# Fenster minimiert: Niemand sieht die Werte, seltener abfragen.
SYSTEM_INTERVAL_HIDDEN_MS = 30_000
SLOW_INTERVAL_MS = 60_000
CPU_HISTORY = 60
DOCTOR_TIMEOUT_MS = 150_000
# Älter als das: beim Start neu prüfen, sonst nur den Zwischenspeicher zeigen.
DOCTOR_MAX_AGE_S = 30 * 60

# Exit-Codes von pkexec: Anmeldung abgebrochen oder nicht erlaubt.
PKEXEC_DENIED = (126, 127)

# Fenstergröße: Standard und Grenzen für den gespeicherten Wert.
WINDOW_DEFAULT = (1280, 800)
WINDOW_MIN = (1060, 680)
WINDOW_MAX = (7680, 4320)

# Kurzbeschreibungen nach dem Abschnitt "Bereiche" der README von Scintilla OS; die Oberfläche übersetzt sie.
AREAS = [
    {"id": "base", "label": "Base", "text": "System update, base packages, Konsole, Dolphin, paru"},
    {"id": "system", "label": "System", "text": "Zen kernel, Intel + Nvidia drivers, scx_lavd, mirrors, GRUB. Reboot after"},
    {"id": "snapshots", "label": "Snapshots", "text": "Snapper for /, before every update, bootable from GRUB"},
    {"id": "debloat", "label": "Debloat", "text": "Removes what Scintilla does not need (Discover)"},
    {"id": "claude", "label": "Claude", "text": "Claude Desktop, Claude Code, shortcuts, Dolphin entry"},
    {"id": "apps", "label": "Apps", "text": "Chrome, VS Code, Discord, web apps, Scintilla tools"},
    {"id": "gaming", "label": "Gaming", "text": "Steam, Heroic, GameMode, MangoHud on the Nvidia GPU"},
    {"id": "theme", "label": "Theme", "text": "Warm near-black with terracotta orange. Log out after"},
]


# Gibt eine gespeicherte Fenstergröße in gültigen Grenzen zurück (Standard, wenn sie fehlt oder kaputt ist).
def window_size(saved):
    try:
        width, height = (int(value) for value in saved)
    except (TypeError, ValueError):
        return WINDOW_DEFAULT
    return (min(max(width, WINDOW_MIN[0]), WINDOW_MAX[0]), min(max(height, WINDOW_MIN[1]), WINDOW_MAX[1]))


class Backend(QObject):
    systemChanged = Signal()
    gpuChanged = Signal()
    healthChanged = Signal()
    updatesChanged = Signal()
    snapshotsChanged = Signal()
    actionChanged = Signal()
    powerChanged = Signal()
    gamingChanged = Signal()
    protonChanged = Signal()
    languageChanged = Signal()
    claudeChanged = Signal()
    notice = Signal(str, str)
    # Eine zweite Instanz wurde gestartet: Fenster nach vorn holen, optional mit Seite (--page).
    pageRequested = Signal(str)
    # Ergebnisse aus dem Hintergrund-Thread kommen über dieses Signal in den GUI-Thread.
    _delivered = Signal(str, object)

    # language: Sprache nur für diesen Start (--lang), ohne die gespeicherte Einstellung zu ändern.
    # claude_demo: Fixture, die das Addon Claude statt claude abspielt (schaltet es nur für diesen Start ein).
    def __init__(self, parent=None, language=None, claude_demo=""):
        super().__init__(parent)
        saved_settings = settings.load()
        saved = saved_settings.get("language")
        self._lang = next((lang for lang in (language, saved) if lang in i18n.LANGUAGES), i18n.system_language())
        self._window = window_size(saved_settings.get("window"))
        self._doctor_tried = 0
        self._proton_ran = False
        self._power = {**collectors.power_status(helper=""), "busy": False, "pending": ""}
        self._power_proc = None
        self._gaming = []
        self._proton = {**collectors.proton_status(helper="", fixture=""), "available": True, "loading": True,
                        "ranHere": False}
        self._pool = ThreadPoolExecutor(max_workers=2, thread_name_prefix="orbit")
        self._pending = set()
        self._cpu_history = []
        self._plasma = None
        self._system = {}
        self._gpu = {"present": False, "state": "none", "name": "", "driver": ""}
        self._repo = ""
        self._commits = -1
        self._snapshots = {"available": False, "loading": True, "reason": "", "items": []}
        self._user = collectors.user_name()
        self._health = {"available": True, "running": False, "checkedAt": 0, "reason": "",
                        "checks": [], "counts": {}, "warnings": 0, "failures": 0,
                        "clean": {"summary": "", "items": []}, "header": "",
                        "updates": {"known": False, "pacman": 0, "aur": 0, "total": 0, "source": ""}}
        cached = collectors.load_doctor_cache()
        if cached:
            self._health.update(cached)
            self._health["running"] = False

        self._doctor = None
        self._doctor_out = b""
        self._doctor_timer = QTimer(self, singleShot=True, interval=DOCTOR_TIMEOUT_MS)
        self._doctor_timer.timeout.connect(self._doctor_timeout)
        self._terminal = Runner(self)
        self._terminal.translate = self._tr
        self._terminal.changed.connect(self.actionChanged)
        self._terminal.finished.connect(self._flow_finished)
        self._terminal.message.connect(self.notice)

        self._claude_enabled = bool(claude_demo) or saved_settings.get("claude") is True
        self._claude_available = bool(claude_demo) or bool(claude.find_claude())
        self._claude = ClaudeChat(self, self._claude_context, lambda: self._lang, self._tr, demo=claude_demo)
        for signal in (self.healthChanged, self.gpuChanged, self.updatesChanged, self.claudeChanged):
            signal.connect(self._claude_suggestions)

        self._delivered.connect(self._on_delivered)
        self._fast = QTimer(self, interval=SYSTEM_INTERVAL_MS)
        self._fast.timeout.connect(self._poll_fast)
        self._slow = QTimer(self, interval=SLOW_INTERVAL_MS)
        self._slow.timeout.connect(self._poll_slow)

    # ── Start und Abfragen ───────────────────────────────────────────────────

    # Startet die Abfragen; der Doctor läuft nur, wenn der Zwischenspeicher zu alt ist (siehe _poll_slow).
    def start(self):
        self._poll_fast()
        self._poll_slow()
        self._fast.start()
        self._slow.start()

    # Beendet laufende Hintergrundarbeit beim Schließen.
    def shutdown(self):
        self._fast.stop()
        self._slow.stop()
        if self._doctor and self._doctor.state() != QProcess.NotRunning:
            self._doctor.kill()
            self._doctor.waitForFinished(1000)
        # Der Helfer selbst läuft als root weiter und bringt den Moduswechsel zu Ende.
        if self._power_proc is not None:
            self._power_proc.finished.disconnect(self._power_finished)
            self._power_proc.errorOccurred.disconnect(self._power_error)
        self._terminal.shutdown()
        self._claude.shutdown()
        self._pool.shutdown(wait=False, cancel_futures=True)

    # Führt einen Sammler im Hintergrund aus, höchstens einmal gleichzeitig je Art.
    def _submit(self, kind, func):
        if kind in self._pending:
            return
        self._pending.add(kind)

        def job():
            try:
                result = func()
            except Exception as error:  # noqa: BLE001 – ein defekter Sammler darf die App nicht stoppen
                result = error
            self._delivered.emit(kind, result)

        self._pool.submit(job)

    # Schnelle Werte: CPU, RAM, Temperatur, Akku, GPU-Zustand.
    def _poll_fast(self):
        def collect():
            if self._plasma is None:
                self._plasma = collectors.plasma_version()
            return collectors.system_stats(), collectors.gpu_status()
        self._submit("system", collect)

    # Langsame Werte: Schnappschüsse und Commits im lokalen Scintilla-Repo.
    def _poll_slow(self):
        self._submit("snapshots", collectors.snapshots)

        def commits():
            repo = collectors.scintilla_repo()
            return repo, collectors.commits_behind(repo)
        self._submit("commits", commits)
        self.refreshGaming()
        # Ergebnis zu alt: neu prüfen, aber nicht während eines Ablaufs und nicht öfter als der letzte Versuch erlaubt.
        newest = max(self._health.get("checkedAt", 0), self._doctor_tried)
        if not self._terminal.running and time.time() - newest > DOCTOR_MAX_AGE_S:
            self.recheckHealth()

    # Übernimmt ein Ergebnis aus dem Hintergrund im GUI-Thread.
    @Slot(str, object)
    def _on_delivered(self, kind, result):
        self._pending.discard(kind)
        if isinstance(result, Exception):
            print(f"scintilla-orbit: {kind} collector failed: {result}")
            if kind == "proton":
                self._proton.update(loading=False, state="error")
                self.protonChanged.emit()
            return
        if kind == "system":
            stats, gpu = result
            self._cpu_history = (self._cpu_history + [stats["cpu"]])[-CPU_HISTORY:]
            stats["cpuHistory"] = list(self._cpu_history)
            stats["plasma"] = self._plasma or ""
            self._system = stats
            self.systemChanged.emit()
            if gpu != self._gpu:
                self._gpu = gpu
                self.gpuChanged.emit()
        elif kind == "snapshots":
            self._snapshots = {**result, "loading": False}
            self.snapshotsChanged.emit()
        elif kind == "commits":
            self._repo, behind = result
            self._commits = -1 if behind is None else behind
            self.updatesChanged.emit()
        elif kind == "power":
            self._power = {**result, "busy": self._power["busy"], "pending": self._power["pending"]}
            self.powerChanged.emit()
        elif kind == "gaming":
            self._gaming = result
            self.gamingChanged.emit()
        elif kind == "proton":
            self._proton = {**result, "loading": False, "ranHere": self._proton_ran}
            self.protonChanged.emit()

    # ── Doctor ───────────────────────────────────────────────────────────────

    # Startet "scintilla-doctor" ohne Argument (liest nur, ohne sudo) im Hintergrund.
    @Slot()
    def recheckHealth(self):
        if self._doctor is not None:
            return
        self._doctor_tried = time.time()
        program = collectors.find_command("scintilla-doctor")
        if not program:
            self._health.update(available=False, running=False,
                                reason="scintilla-doctor not found. Install the Apps area of Scintilla OS.")
            self.healthChanged.emit()
            return
        self._doctor = QProcess(self)
        self._doctor_out = b""
        self._doctor.setProcessChannelMode(QProcess.SeparateChannels)
        self._doctor.setStandardInputFile(QProcess.nullDevice())
        self._doctor.readyReadStandardOutput.connect(self._doctor_read)
        self._doctor.finished.connect(self._doctor_finished)
        self._doctor.errorOccurred.connect(self._doctor_error)
        self._doctor.start(program, [])
        self._doctor_timer.start()
        self._health.update(available=True, running=True, reason="")
        self.healthChanged.emit()

    # Sammelt die Ausgabe des Doctors.
    def _doctor_read(self):
        self._doctor_out += bytes(self._doctor.readAllStandardOutput())

    # Bricht einen hängenden Doctor ab.
    def _doctor_timeout(self):
        if self._doctor:
            self._doctor.kill()

    # Meldet, wenn der Doctor nicht starten konnte.
    def _doctor_error(self, error):
        if error == QProcess.FailedToStart:
            self._doctor_done(None)

    # Wertet die Ausgabe aus (Exit-Code 1 heißt nur: mindestens ein FAIL).
    def _doctor_finished(self, _code, status):
        self._doctor_read()
        self._doctor_done(self._doctor_out.decode("utf-8", "replace") if status == QProcess.NormalExit else None)

    # Übernimmt das Ergebnis und speichert es für den nächsten Start.
    def _doctor_done(self, text):
        self._doctor_timer.stop()
        if self._doctor:
            self._doctor.deleteLater()
            self._doctor = None
        parsed = parsers.parse_doctor(text) if text else None
        if not parsed or not parsed["checks"]:
            self._health.update(running=False)
            self.healthChanged.emit()
            self.notice.emit(self._tr("Health check failed or timed out."), "warn")
            return
        parsed["checkedAt"] = int(time.time())
        collectors.save_doctor_cache(parsed)
        self._health.update(parsed, running=False, available=True, reason="")
        self.healthChanged.emit()
        self.updatesChanged.emit()

    # ── Abläufe in der App ───────────────────────────────────────────────────

    # Startet einen Scintilla-Befehl eingebettet (Name, Argumente, Ablauf, Titel, Exit-Codes für Erfolg).
    def _launch(self, name, args, flow, title, ok_codes=(0,)):
        if self._terminal.running:
            self.notice.emit(self._tr("%1 is still running.", self._terminal.title), "warn")
            return
        program = collectors.find_command(name)
        if not program:
            self.notice.emit(self._tr("%1 not found. Install the Apps area of Scintilla OS.", name), "fail")
            return
        self._terminal.start(flow, title, [program, *args], ok_codes)

    # Nach einem Ablauf: Schnappschüsse und Commits neu lesen, nach Install und Update auch den Gesundheitscheck.
    def _flow_finished(self, flow, code):
        self._flow_notice(flow, code)
        self._poll_slow()
        if flow in ("install", "update"):
            self.recheckHealth()
        elif flow == "proton":
            self._proton_ran = True
            self.refreshProton()

    # Meldet das Ende eines Ablaufs als Hinweis, damit man es auch auf einer anderen Seite mitbekommt.
    def _flow_notice(self, flow, code):
        title, state = self._terminal.title, self._terminal.state
        if state == "cancelled":
            self.notice.emit(self._tr("%1 was cancelled.", title), "warn")
        elif state == "failed" and code < 0:
            self.notice.emit(self._tr("%1 failed (signal %2).", title, -code), "fail")
        elif state == "failed":
            self.notice.emit(self._tr("%1 failed (exit %2).", title, code), "fail")
        elif flow == "update" and code == 1:
            self.notice.emit(self._tr("%1 finished, failures remain.", title), "warn")
        else:
            self.notice.emit(self._tr("%1 finished.", title), "info")

    # Installiert Bereiche (leere Liste: alle).
    @Slot(list)
    def runInstall(self, areas):
        valid = {area["id"] for area in AREAS}
        chosen = [area for area in areas if area in valid]
        title = self._tr("Install %1", ", ".join(chosen)) if chosen else self._tr("Install all areas")
        self._launch("scintilla-install", chosen, "install", title)

    # Stellt das Plasma-Standardaussehen wieder her (install.sh reset-theme).
    @Slot()
    def resetTheme(self):
        self._launch("scintilla-install", ["reset-theme"], "install", self._tr("Reset theme"))

    # Prüfungen, Updates und Aufräumen; Exit-Code 1 heißt nur: es bleiben Fehler (FAIL).
    @Slot()
    def runUpdate(self):
        self._launch("scintilla-doctor", ["--app"], "update", self._tr("Update & clean up"), (0, 1))

    # Legt einen Schnappschuss an (Beschreibung optional); ohne --app, damit nichts auf Enter wartet.
    @Slot(str)
    def createSnapshot(self, description):
        description = " ".join(description.split())
        self._launch("scintilla-snapshot", ["create", *([description] if description else [])], "snapshot",
                     self._tr("Create snapshot"))

    # Spielt einen Schnappschuss zurück; das Skript zeigt die Schritte und fragt selbst noch einmal.
    @Slot(int)
    def restoreSnapshot(self, number):
        if number > 0:
            self._launch("scintilla-snapshot", ["restore", str(number)], "snapshot",
                         self._tr("Restore snapshot #%1", number))

    # Testablauf ohne Systemänderung (--demo-console): Skript aus tests/fixtures.
    def startDemo(self, script):
        self._terminal.start("install", self._tr("Demo run"), ["bash", str(script)])

    # Liest die Schnappschüsse sofort neu.
    @Slot()
    def refreshSnapshots(self):
        self._poll_slow()

    # ── Leistungsmodus und Windows-Neustart ──────────────────────────────────

    # Liest Leistungsmodus und Gaming-Check neu (beides nur lesend, im Hintergrund).
    @Slot()
    def refreshGaming(self):
        self._submit("power", collectors.power_status)
        self._submit("gaming", collectors.gaming_checks)

    # Liest den Proton-GE-Stand neu (mit Netzabfrage, daher nur beim Öffnen der Seite und nach install).
    @Slot()
    def refreshProton(self):
        self._proton["loading"] = True
        self.protonChanged.emit()
        self._submit("proton", collectors.proton_status)

    # Installiert die neueste Proton-GE-Version eingebettet (ohne sudo).
    @Slot()
    def installProton(self):
        self._launch("scintilla-proton", ["install"], "proton", self._tr("Install Proton-GE"))

    # Startet "pkexec scintilla-power …" im Hintergrund; pending zeigt der Oberfläche, was gerade läuft.
    def _run_power(self, args, pending):
        if self._power_proc is not None:
            return
        helper = collectors.power_helper()
        if not helper:
            self.notice.emit(self._tr("scintilla-power is not installed. Run: bash install.sh apps"), "fail")
            return
        proc = QProcess(self)
        proc.setStandardInputFile(QProcess.nullDevice())
        proc.finished.connect(self._power_finished)
        proc.errorOccurred.connect(self._power_error)
        self._power_proc = proc
        self._power.update(busy=True, pending=pending)
        self.powerChanged.emit()
        proc.start("pkexec", [helper, *args])

    # Räumt nach dem Helfer auf und liest den Zustand neu.
    def _power_done(self, message):
        if self._power_proc is None:
            return
        self._power_proc.deleteLater()
        self._power_proc = None
        self._power.update(busy=False, pending="")
        self.powerChanged.emit()
        if message:
            self.notice.emit(message, "fail")
        self.refreshGaming()

    # Meldet, wenn pkexec nicht starten konnte.
    def _power_error(self, error):
        if error == QProcess.FailedToStart:
            self._power_done(self._tr("pkexec not found (package polkit)."))

    # Wertet das Ende des Helfers aus; seine Fehlermeldung bleibt Englisch und steht als Zitat hinter "meldet:".
    def _power_finished(self, code, status):
        if self._power_proc is None:
            return
        errors = bytes(self._power_proc.readAllStandardError()).decode("utf-8", "replace").strip().splitlines()
        if status == QProcess.NormalExit and code == 0:
            self._power_done("")
        elif code in PKEXEC_DENIED:
            self._power_done(self._tr("Not allowed. Run once: bash install.sh apps"))
        else:
            self._power_done(self._tr("scintilla-power reports: %1", errors[-1].removeprefix("[Error] ")) if errors
                             else self._tr("scintilla-power failed."))

    # Wechselt den Leistungsmodus (power-saver, balanced, performance, gaming).
    @Slot(str)
    def setPowerMode(self, mode):
        if mode in collectors.POWER_MODES:
            self._run_power(["set", mode], mode)

    # Startet einmalig Windows; die Rückfrage stellt die Oberfläche vorher.
    @Slot()
    def rebootWindows(self):
        self._run_power(["reboot-windows"], "windows")

    # ── Addon Claude ─────────────────────────────────────────────────────────

    # Zustandsblock für Claude aus den schon gesammelten Daten.
    def _claude_context(self):
        return claude.build_context(self._system, self._gpu, self._power, self._health, self._get_updates(),
                                    self._snapshots)

    # Vorschläge neu ableiten; ist das Addon aus, passiert nichts.
    def _claude_suggestions(self):
        if self._claude_enabled:
            self._claude.set_suggestions(claude.suggestions(self._health, self._gpu, self._get_updates()))

    # Schaut erneut, ob claude installiert ist (beim Öffnen der Einstellungen).
    @Slot()
    def recheckClaude(self):
        available = self._claude_available or bool(claude.find_claude())
        if available != self._claude_available:
            self._claude_available = available
            self.claudeChanged.emit()

    # Schaltet das Addon an oder aus und speichert die Wahl; aus heißt: Chat stoppen und leeren.
    @Slot(bool)
    def setClaudeEnabled(self, enabled):
        if enabled == self._claude_enabled or (enabled and not self._claude_available):
            return
        self._claude_enabled = enabled
        if not enabled:
            self._claude.newChat()
        if not settings.save({**settings.load(), "claude": enabled}):
            self.notice.emit(self._tr("Could not save the settings."), "warn")
        self.claudeChanged.emit()

    # Führt einen von Claude vorgeschlagenen Befehl eingebettet aus, erst nach Bestätigung in der Oberfläche.
    @Slot(str)
    def runClaudeCommand(self, command):
        command = command.strip()
        if not command or not self._claude_enabled:
            return
        if self._terminal.running:
            self.notice.emit(self._tr("%1 is still running.", self._terminal.title), "warn")
            return
        self._terminal.start("claude", self._tr("Command from Claude"), ["bash", "-c", command])

    # ── Fenster ──────────────────────────────────────────────────────────────

    # Merkt sich die Fenstergröße für den nächsten Start.
    @Slot(int, int)
    def saveWindowSize(self, width, height):
        size = window_size([width, height])
        if size != self._window:
            self._window = size
            settings.save({**settings.load(), "window": list(size)})

    # Fenster minimiert oder wieder da: die schnellen Werte seltener oder wieder alle zwei Sekunden abfragen.
    @Slot(bool)
    def setWindowHidden(self, hidden):
        self._fast.setInterval(SYSTEM_INTERVAL_HIDDEN_MS if hidden else SYSTEM_INTERVAL_MS)
        if not hidden:
            self._poll_fast()

    # Holt das Fenster nach vorn (Start einer zweiten Instanz), optional gleich auf eine Seite.
    def requestPage(self, page):
        self.pageRequested.emit(page)

    # ── Sprache und Zwischenablage ───────────────────────────────────────────

    # Übersetzt einen Text der Oberfläche in die gewählte Sprache.
    def _tr(self, text, *args):
        return i18n.translate(self._lang, text, *args)

    # Übersetzt eine bekannte Zeile aus der Ausgabe der Scintilla-Skripte (Prüfzeilen, Fragen); sonst unverändert.
    @Slot(str, result=str)
    def translateOutput(self, text):
        return i18n.translate_output(self._lang, text)

    # Stellt die Sprache um und speichert sie; die Oberfläche zeichnet sich sofort neu.
    @Slot(str)
    def setLanguage(self, language):
        if language not in i18n.LANGUAGES or language == self._lang:
            return
        self._lang = language
        if not settings.save({**settings.load(), "language": language}):
            self.notice.emit(self._tr("Could not save the settings."), "warn")
        self.languageChanged.emit()

    # Kopiert einen Text in die Zwischenablage.
    @Slot(str)
    def copyText(self, text):
        QGuiApplication.clipboard().setText(text)
        self.notice.emit(self._tr("Copied."), "info")

    # ── Eigenschaften für QML ────────────────────────────────────────────────

    def _get_system(self):
        return self._system

    def _get_gpu(self):
        return self._gpu

    def _get_health(self):
        return {key: value for key, value in self._health.items() if key != "updates"}

    def _get_updates(self):
        return {**self._health.get("updates", {}), "commits": self._commits, "repo": self._repo}

    def _get_snapshots(self):
        return self._snapshots

    def _get_action(self):
        return self._terminal.title if self._terminal.running else ""

    def _get_terminal(self):
        return self._terminal

    def _get_user(self):
        return self._user

    def _get_areas(self):
        return AREAS

    def _get_power(self):
        return self._power

    def _get_gaming(self):
        return self._gaming

    def _get_proton(self):
        return self._proton

    def _get_language(self):
        return self._lang

    def _get_translations(self):
        return i18n.table(self._lang)

    def _get_claude(self):
        return self._claude

    def _get_claude_enabled(self):
        return self._claude_enabled

    def _get_claude_available(self):
        return self._claude_available

    def _get_launch_options(self):
        return collectors.STEAM_LAUNCH_OPTIONS

    def _get_window_width(self):
        return self._window[0]

    def _get_window_height(self):
        return self._window[1]

    system = Property("QVariantMap", _get_system, notify=systemChanged)
    gpu = Property("QVariantMap", _get_gpu, notify=gpuChanged)
    health = Property("QVariantMap", _get_health, notify=healthChanged)
    updates = Property("QVariantMap", _get_updates, notify=updatesChanged)
    snapshots = Property("QVariantMap", _get_snapshots, notify=snapshotsChanged)
    actionRunning = Property(str, _get_action, notify=actionChanged)
    terminal = Property(QObject, _get_terminal, constant=True)
    userName = Property(str, _get_user, constant=True)
    areas = Property("QVariantList", _get_areas, constant=True)
    power = Property("QVariantMap", _get_power, notify=powerChanged)
    gamingChecks = Property("QVariantList", _get_gaming, notify=gamingChanged)
    proton = Property("QVariantMap", _get_proton, notify=protonChanged)
    language = Property(str, _get_language, notify=languageChanged)
    translations = Property("QVariantMap", _get_translations, notify=languageChanged)
    launchOptions = Property(str, _get_launch_options, constant=True)
    windowWidth = Property(int, _get_window_width, constant=True)
    windowHeight = Property(int, _get_window_height, constant=True)
    claude = Property(QObject, _get_claude, constant=True)
    claudeEnabled = Property(bool, _get_claude_enabled, notify=claudeChanged)
    claudeAvailable = Property(bool, _get_claude_available, notify=claudeChanged)
