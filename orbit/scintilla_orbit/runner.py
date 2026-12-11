"""Führt einen Scintilla-Ablauf in einer PTY aus und zeigt ihn in der App (statt in Konsole)."""

import fcntl
import os
import shutil
import signal
import struct
import subprocess
import termios
import time
from pathlib import Path

from PySide6.QtCore import Property, QObject, QProcess, QSocketNotifier, QTimer, Signal, Slot
from PySide6.QtGui import QGuiApplication

from . import collectors, i18n, terminal

COLUMNS = 100
ROWS = 40
RENDER_MS = 60
# So lange muss die Ausgabe ruhen, bevor eine Frage erkannt wird (Fragen kommen ohne Zeilenende).
PROMPT_QUIET_MS = 150
POLL_MS = 200
# Nach Abbrechen: so lange auf SIGINT warten, dann SIGTERM.
CANCEL_GRACE_MS = 6000


class Runner(QObject):
    changed = Signal()
    htmlChanged = Signal()
    promptChanged = Signal()
    # Ablauf, Exit-Code (negativ: Signal).
    finished = Signal(str, int)
    message = Signal(str, str)

    def __init__(self, parent=None):
        super().__init__(parent)
        # Übersetzt Meldungen (Text, Werte für %1, %2); das Backend setzt hier die gewählte Sprache ein.
        self.translate = lambda text, *args: i18n.translate("en", text, *args)
        self._flow = ""
        self._title = ""
        self._command = ""
        self._argv = []
        self._ok_codes = (0,)
        self._state = "idle"
        self._exit = 0
        self._started = 0.0
        self._ended = 0.0
        self._cancelled = False
        self._proc = None
        self._master = -1
        self._notifier = None
        self._screen = terminal.Screen()
        self._renderer = terminal.HtmlRenderer()
        self._html = ""
        self._prompt = {}
        # Zeile (Nummer, Text) der zuletzt beantworteten Frage: nicht noch einmal anzeigen.
        self._answered = None

        self._render_timer = QTimer(self, singleShot=True, interval=RENDER_MS)
        self._render_timer.timeout.connect(self._render)
        self._prompt_timer = QTimer(self, singleShot=True, interval=PROMPT_QUIET_MS)
        self._prompt_timer.timeout.connect(self._check_prompt)
        self._poll_timer = QTimer(self, interval=POLL_MS)
        self._poll_timer.timeout.connect(self._poll)

    # ── Starten und Beenden ──────────────────────────────────────────────────

    # Startet argv in einer neuen PTY (Ablauf, Titel, Befehl, Exit-Codes, die als Erfolg gelten).
    def start(self, flow, title, argv, ok_codes=(0,)):
        if self.running:
            return False
        master, slave = os.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", ROWS, COLUMNS, 0, 0))
        # TERM und Größe, damit die Skripte Farben und Fortschrittsbalken passend ausgeben; kein Pager, der wartet.
        env = {**os.environ, "TERM": "xterm-256color", "COLUMNS": str(COLUMNS), "LINES": str(ROWS),
               "PAGER": "cat", "GIT_PAGER": "cat", "SYSTEMD_PAGER": "cat"}
        # setsid --ctty: neue Sitzung mit der PTY als Terminal, damit sudo dort nach dem Passwort fragt.
        setsid = shutil.which("setsid")
        command = [setsid, "--ctty", "--wait", *argv] if setsid else list(argv)
        try:
            proc = subprocess.Popen(command, stdin=slave, stdout=slave, stderr=slave, env=env, cwd=Path.home(),
                                    close_fds=True, start_new_session=not setsid)
        except OSError as error:
            os.close(master)
            self.message.emit(self.translate("Could not start %1: %2", argv[0], error.strerror), "fail")
            return False
        finally:
            os.close(slave)
        os.set_blocking(master, False)

        self._proc, self._master = proc, master
        self._flow, self._title, self._argv, self._ok_codes = flow, title, list(argv), tuple(ok_codes)
        self._command = " ".join([Path(argv[0]).name, *argv[1:]])
        self._state, self._exit, self._cancelled = "running", 0, False
        self._started, self._ended = time.time() * 1000, 0.0
        self._screen = terminal.Screen()
        self._answered = None
        self._set_prompt({})
        self._notifier = QSocketNotifier(master, QSocketNotifier.Read, self)
        self._notifier.activated.connect(self._read)
        self._poll_timer.start()
        self._render()
        self.changed.emit()
        return True

    # Prüft, ob der Prozess beendet ist.
    def _poll(self):
        if self._proc is None or self._proc.poll() is None:
            return
        self._read()
        code = self._proc.returncode
        self._poll_timer.stop()
        self._close_pty()
        self._proc = None
        self._exit = code
        self._ended = time.time() * 1000
        self._state = "cancelled" if self._cancelled else "done" if code in self._ok_codes else "failed"
        self._prompt_timer.stop()
        self._set_prompt({})
        self._render()
        self.changed.emit()
        self.finished.emit(self._flow, code)

    # Schließt die PTY.
    def _close_pty(self):
        if self._notifier is not None:
            self._notifier.setEnabled(False)
            self._notifier.deleteLater()
            self._notifier = None
        if self._master >= 0:
            os.close(self._master)
            self._master = -1

    # Schickt ein Signal an die ganze Prozessgruppe des Ablaufs.
    def _signal(self, number):
        if self._proc is None:
            return
        try:
            os.killpg(self._proc.pid, number)
        except OSError:
            pass

    # Beim Schließen der App: wie beim Schließen eines Terminals SIGHUP an den Ablauf.
    def shutdown(self):
        if self.running:
            self._signal(signal.SIGHUP)
        self._poll_timer.stop()
        self._close_pty()

    # ── Ausgabe ──────────────────────────────────────────────────────────────

    # Liest alles, was in der PTY wartet.
    def _read(self):
        got = False
        while self._master >= 0:
            try:
                data = os.read(self._master, 65536)
            except BlockingIOError:
                break
            except OSError:
                # EIO: kein Prozess hält die PTY mehr offen.
                if self._notifier is not None:
                    self._notifier.setEnabled(False)
                break
            if not data:
                break
            self._screen.feed(data)
            got = True
        if got:
            if not self._render_timer.isActive():
                self._render_timer.start()
            self._prompt_timer.start()

    # Setzt den Bildschirm als HTML um.
    def _render(self):
        self._html = self._renderer.render(self._screen) if self._renderer.palette else ""
        self.htmlChanged.emit()

    # Erkennt eine offene Frage in der Cursorzeile.
    def _check_prompt(self):
        if not self.running:
            return
        line = (self._screen.cursor_row(), self._screen.cursor_text())
        prompt = None if line == self._answered else terminal.detect_prompt(line[1])
        if prompt and prompt["kind"] == "close":
            # "Press Enter to close." der --app-Modi: Orbit zeigt das Ende selbst an.
            self._answered = line
            self._write(b"\n")
            prompt = None
        self._set_prompt(prompt or {})

    def _set_prompt(self, prompt):
        if prompt != self._prompt:
            self._prompt = prompt
            self.promptChanged.emit()

    # Schreibt Bytes in die PTY.
    def _write(self, data):
        if self._master < 0:
            return False
        try:
            while data:
                written = os.write(self._master, data)
                data = data[written:]
        except OSError:
            return False
        return True

    # Merkt sich die beantwortete Frage und blendet sie aus.
    def _mark_answered(self):
        self._prompt_timer.stop()
        self._answered = (self._screen.cursor_row(), self._screen.cursor_text())
        self._set_prompt({})

    # ── Aktionen aus QML ─────────────────────────────────────────────────────

    # Schickt eine Antwort mit Enter (leer: nur Enter, also der Standard).
    @Slot(str)
    def answer(self, text):
        if self.running and self._write(text.encode() + b"\n"):
            self._mark_answered()

    # Schickt das sudo-Passwort; nie gespeichert oder angezeigt. Nur, wenn das Terminal kein Echo zeigt.
    @Slot(str)
    def sendPassword(self, password):
        if not self.running:
            return
        try:
            echo = termios.tcgetattr(self._master)[3] & termios.ECHO
        except termios.error:
            echo = True
        if echo:
            self.message.emit(self.translate("Password not sent: the terminal would show it."), "warn")
            return
        if self._write(password.encode() + b"\n"):
            self._mark_answered()

    # Bricht den Ablauf ab wie Strg+C; hilft das nicht, folgt SIGTERM.
    @Slot()
    def cancel(self):
        if not self.running:
            return
        self._cancelled = True
        self._signal(signal.SIGINT)
        proc = self._proc
        QTimer.singleShot(CANCEL_GRACE_MS, lambda: self._signal(signal.SIGTERM) if self._proc is proc else None)
        self.changed.emit()

    # Zurück zur Seite: leert die Ansicht.
    @Slot()
    def reset(self):
        if self.running:
            return
        self._state, self._flow, self._title, self._command = "idle", "", "", ""
        self._screen = terminal.Screen()
        self._render()
        self.changed.emit()

    # Startet denselben Ablauf noch einmal.
    @Slot()
    def rerun(self):
        if not self.running and self._argv:
            self.start(self._flow, self._title, self._argv, self._ok_codes)

    # Theme-Farben aus QML (Name -> "#rrggbb").
    @Slot("QVariantMap")
    def setPalette(self, palette):
        self._renderer.set_palette({key: str(value) for key, value in palette.items()})
        self._screen.invalidate()
        self._render()

    # Öffnet Claude Code in Konsole (TUI, läuft nicht eingebettet) und beantwortet die Frage mit Nein.
    @Slot()
    def askClaude(self):
        konsole = collectors.find_command("konsole")
        doctor = collectors.find_command("scintilla-doctor")
        if konsole and doctor:
            QProcess.startDetached(konsole, ["-e", doctor, "--claude"])
        else:
            self.message.emit(self.translate("Konsole or scintilla-doctor not found."), "fail")
        self.answer("n")

    # Kopiert das ganze Protokoll ohne Farben.
    @Slot()
    def copyAll(self):
        QGuiApplication.clipboard().setText(self._screen.plain_text())
        self.message.emit(self.translate("Log copied."), "info")

    # Text ohne Farben (für Tests und den Demo-Ablauf).
    def plain_text(self):
        return self._screen.plain_text()

    # ── Eigenschaften für QML ────────────────────────────────────────────────

    @property
    def running(self):
        return self._state == "running"

    def _get_flow(self):
        return self._flow

    def _get_title(self):
        return self._title

    def _get_command(self):
        return self._command

    def _get_state(self):
        return self._state

    def _get_exit(self):
        return self._exit

    def _get_started(self):
        return self._started

    def _get_ended(self):
        return self._ended

    def _get_cancelling(self):
        return self._cancelled and self.running

    def _get_html(self):
        return self._html

    def _get_prompt(self):
        return self._prompt

    flow = Property(str, _get_flow, notify=changed)
    title = Property(str, _get_title, notify=changed)
    command = Property(str, _get_command, notify=changed)
    state = Property(str, _get_state, notify=changed)
    exitCode = Property(int, _get_exit, notify=changed)
    startedAt = Property(float, _get_started, notify=changed)
    finishedAt = Property(float, _get_ended, notify=changed)
    cancelling = Property(bool, _get_cancelling, notify=changed)
    html = Property(str, _get_html, notify=htmlChanged)
    prompt = Property("QVariantMap", _get_prompt, notify=promptChanged)
