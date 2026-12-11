"""Chat mit Claude Code für die Seite Claude: startet "claude -p" per QProcess, nie blockierend."""

import codecs
from pathlib import Path

from PySide6.QtCore import Property, QObject, QProcess, QTimer, Signal, Slot

from . import claude

STOP_GRACE_MS = 2000
RENDER_MS = 60
DEMO_LINE_MS = 15


class ClaudeChat(QObject):
    messagesChanged = Signal()
    streamingChanged = Signal()
    busyChanged = Signal()
    suggestionsChanged = Signal()
    draftChanged = Signal()

    # context: Funktion für den Zustandsblock, language: Funktion für die Sprache, translate: wie Backend._tr.
    # demo: Fixture-Datei, die statt claude abgespielt wird (Screenshots ohne Anmeldung).
    def __init__(self, parent, context, language, translate, demo=""):
        super().__init__(parent)
        self._context = context
        self._language = language
        self._tr = translate
        self._demo = Path(demo) if demo else None
        self._messages = []
        self._streaming = ""
        self._session = ""
        self._suggestions = []
        self._draft = ""
        self._proc = None
        self._parser = None
        self._decoder = None
        self._stderr = b""
        self._got_result = False
        self._stopped = False
        self._demo_lines = []
        self._render_timer = QTimer(self, singleShot=True, interval=RENDER_MS)
        self._render_timer.timeout.connect(self.streamingChanged)
        self._demo_timer = QTimer(self, interval=DEMO_LINE_MS)
        self._demo_timer.timeout.connect(self._demo_step)

    # ── Senden und Stoppen ───────────────────────────────────────────────────

    # Schickt eine Frage; Folgefragen setzen dieselbe Sitzung fort.
    @Slot(str)
    def send(self, question):
        question = question.strip()
        if not question or self._is_busy():
            return
        self._add({"role": "user", "text": question})
        self._parser = claude.StreamParser()
        self._decoder = codecs.getincrementaldecoder("utf-8")("replace")
        self._stderr, self._got_result, self._stopped = b"", False, False
        if self._demo:
            self._start_demo()
            return
        program = claude.find_claude()
        if not program:
            self._add_error(self._tr("Claude Code is not installed. Run: %1", claude.INSTALL_HINT))
            return
        claude.WORK_DIR.mkdir(parents=True, exist_ok=True)
        proc = QProcess(self)
        proc.setWorkingDirectory(str(claude.WORK_DIR))
        proc.setStandardInputFile(QProcess.nullDevice())
        proc.readyReadStandardOutput.connect(self._read)
        proc.readyReadStandardError.connect(self._read_error)
        proc.finished.connect(self._finished)
        proc.errorOccurred.connect(self._error)
        self._proc = proc
        self.busyChanged.emit()
        proc.start(program, claude.build_args(question, self._context(), self._language(), self._session))

    # Beendet die laufende Antwort (erst freundlich, dann hart).
    @Slot()
    def stop(self):
        if self._demo_timer.isActive():
            self._demo_timer.stop()
            self._stopped = True
            self._done()
            return
        proc = self._proc
        if proc is None:
            return
        self._stopped = True
        proc.terminate()
        QTimer.singleShot(STOP_GRACE_MS, lambda: proc.kill() if self._proc is proc else None)

    # Neuer Chat: Verlauf und Sitzung vergessen.
    @Slot()
    def newChat(self):
        self._demo_timer.stop()
        proc, self._proc = self._proc, None
        if proc is not None:
            proc.finished.disconnect(self._finished)
            proc.errorOccurred.disconnect(self._error)
            proc.kill()
            proc.finished.connect(proc.deleteLater)
        self.busyChanged.emit()
        self._messages, self._streaming, self._session = [], "", ""
        self.messagesChanged.emit()
        self.streamingChanged.emit()

    # Beim Beenden der App: Prozess sofort stoppen.
    def shutdown(self):
        self._demo_timer.stop()
        if self._proc is not None and self._proc.state() != QProcess.NotRunning:
            self._proc.kill()
            self._proc.waitForFinished(1000)

    # ── Ausgabe von claude ───────────────────────────────────────────────────

    # Liest neue Zeilen von stdout.
    def _read(self):
        if self._proc is not None:
            self._handle(self._parser.feed(self._decoder.decode(bytes(self._proc.readAllStandardOutput()))))

    # Sammelt stderr für Fehlermeldungen.
    def _read_error(self):
        if self._proc is not None:
            self._stderr += bytes(self._proc.readAllStandardError())

    # Übernimmt die Ereignisse des Parsers in den Verlauf.
    def _handle(self, events):
        for event in events:
            kind = event["kind"]
            if kind == "session":
                self._session = event["id"]
            elif kind == "text":
                self._streaming += event["text"]
                if not self._render_timer.isActive():
                    self._render_timer.start()
            elif kind == "tool":
                self._commit()
                self._add({"role": "tool", "text": self._tr(event["verb"], event["detail"])})
            elif kind == "result":
                self._got_result = True
                self._session = event["session"] or self._session
                self._commit()
                if not event["ok"]:
                    self._add_error(self._error_text(event["error"], event["text"]))

    # Meldet, wenn claude nicht starten konnte.
    def _error(self, error):
        if error == QProcess.FailedToStart and self._proc is not None:
            self._proc.deleteLater()
            self._proc = None
            self._add_error(self._tr("Could not start claude."))
            self._done()

    # Wertet das Ende aus: ohne result-Ereignis zählt stderr.
    def _finished(self, code, _status):
        proc, self._proc = self._proc, None
        if proc is None:
            return
        self._read_error()
        self._handle(self._parser.feed(self._decoder.decode(bytes(proc.readAllStandardOutput()), final=True)))
        self._handle(self._parser.flush())
        proc.deleteLater()
        if not self._got_result and not self._stopped:
            stderr = self._stderr.decode("utf-8", "replace").strip()
            kind = claude.classify_error(stderr=stderr)
            last = stderr.splitlines()[-1] if stderr else self._tr("exit %1", code)
            self._commit()
            self._add_error(self._error_text(kind, last))
        self._done()

    # Ende einer Antwort (auch nach Stopp).
    def _done(self):
        self._commit()
        if self._stopped:
            self._add({"role": "note", "text": self._tr("Stopped.")})
        self.busyChanged.emit()

    # Verständliche Meldung zu einer Fehlerart.
    def _error_text(self, kind, detail):
        if kind in claude.ERROR_TEXTS:
            return self._tr(claude.ERROR_TEXTS[kind])
        return self._tr("Claude reported an error: %1", detail or "?")

    # ── Verlauf ──────────────────────────────────────────────────────────────

    # Hängt einen Eintrag an (role: user, assistant, tool, note, error).
    def _add(self, entry):
        self._messages = [*self._messages, entry]
        self.messagesChanged.emit()

    # Fehler als eigener Eintrag.
    def _add_error(self, text):
        self._add({"role": "error", "text": text})

    # Schreibt den gerade gestreamten Text als fertige Antwort in den Verlauf.
    def _commit(self):
        text, self._streaming = self._streaming.strip(), ""
        self._render_timer.stop()
        if text:
            self._add({"role": "assistant", "text": text, "parts": claude.split_answer(text)})
        self.streamingChanged.emit()

    # ── Demo (--demo-claude) ─────────────────────────────────────────────────

    # Spielt eine aufgezeichnete Unterhaltung Zeile für Zeile ab; für Englisch die Fassung "<name>-en", wenn es sie gibt.
    def _start_demo(self):
        english = self._demo.with_name(f"{self._demo.stem}-en{self._demo.suffix}")
        demo = english if self._language() == "en" and english.is_file() else self._demo
        self._demo_lines = demo.read_text(encoding="utf-8").splitlines()
        self._demo_timer.start()
        self.busyChanged.emit()

    # Nächste Zeile der Aufzeichnung.
    def _demo_step(self):
        if not self._demo_lines:
            self._demo_timer.stop()
            self._done()
            return
        self._handle(self._parser.parse_line(self._demo_lines.pop(0)))

    # ── Zustand ──────────────────────────────────────────────────────────────

    # Neue Vorschläge (das Backend leitet sie aus dem Zustand ab).
    def set_suggestions(self, items):
        if items != self._suggestions:
            self._suggestions = items
            self.suggestionsChanged.emit()

    # Zustandsblock, der mitgeschickt wird (für die Vorschau).
    @Slot(result=str)
    def contextText(self):
        return self._context()

    # Läuft gerade eine Antwort (Prozess oder Demo)?
    def _is_busy(self):
        return self._proc is not None or self._demo_timer.isActive()

    def _get_busy(self):
        return self._is_busy()

    def _get_messages(self):
        return self._messages

    def _get_streaming(self):
        return claude.split_answer(self._streaming)

    def _get_suggestions(self):
        return self._suggestions

    def _get_draft(self):
        return self._draft

    def _set_draft(self, text):
        if text != self._draft:
            self._draft = text
            self.draftChanged.emit()

    busy = Property(bool, _get_busy, notify=busyChanged)
    messages = Property("QVariantList", _get_messages, notify=messagesChanged)
    streaming = Property("QVariantList", _get_streaming, notify=streamingChanged)
    suggestions = Property("QVariantList", _get_suggestions, notify=suggestionsChanged)
    draft = Property(str, _get_draft, _set_draft, notify=draftChanged)
