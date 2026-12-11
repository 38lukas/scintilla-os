"""Startet Scintilla Orbit: Qt-Anwendung, Backend und QML-Oberfläche."""

import argparse
import signal
import sys
from pathlib import Path

PACKAGE_DIR = Path(__file__).resolve().parent
QML_MAIN = PACKAGE_DIR / "qml" / "Main.qml"
ICON_FILE = PACKAGE_DIR.parent / "data" / "scintilla-orbit.svg"
SCREENSHOT_DELAY_MS = 4000
# Versteckter Testablauf (--demo-console): Skript aus dem Repo, das nichts ändert und kein sudo aufruft.
DEMO_SCRIPT = PACKAGE_DIR.parent / "tests" / "fixtures" / "fake-flow.sh"
DEMO_SECRET = "orbit-demo-secret"
DEMO_TIMEOUT_MS = 30_000
DEMO_ANSWER_DELAY_MS = 500
# Versteckte Claude-Demo (--demo-claude): spielt eine aufgezeichnete Unterhaltung statt claude ab.
DEMO_CLAUDE = PACKAGE_DIR.parent / "tests" / "fixtures" / "claude-conversation.jsonl"
DEMO_CLAUDE_DELAY_MS = 600


# Liest die Kommandozeile.
def parse_args(argv):
    parser = argparse.ArgumentParser(prog="scintilla-orbit", description="Scintilla OS dashboard")
    parser.add_argument("--screenshot", metavar="PATH", help="save a screenshot after a few seconds and quit")
    parser.add_argument("--page", choices=["overview", "install", "health", "snapshots", "gaming", "claude", "settings"],
                        default="overview", help="page to open at start")
    parser.add_argument("--lang", choices=["en", "de"], help="language for this start only (the saved setting stays)")
    parser.add_argument("--demo-console", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--demo-claude", action="store_true", help=argparse.SUPPRESS)
    return parser.parse_args(argv)


# Speichert ein Bild des Fensters; gibt zurück, ob es geklappt hat.
def grab(window, path):
    image = window.grabWindow()
    ok = not image.isNull() and image.save(path)
    print(f"Screenshot {'saved to' if ok else 'failed:'} {path}")
    return ok


# Speichert ein Bild des Fensters und beendet die App.
def save_screenshot(app, window, path):
    app.exit(0 if grab(window, path) else 1)


# Testablauf: beantwortet Frage und Passwort-Prompt, prüft, dass die Antworten ankommen und das Passwort
# nirgends sichtbar ist; das Bild entsteht bei der letzten offenen Frage. Ergebnis: Exit-Code 0 oder 1.
def run_demo(app, window, backend, screenshot):
    from PySide6.QtCore import QTimer

    term = backend.terminal
    done = set()

    def finish(ok, reason):
        if "result" in done:
            return
        done.add("result")
        print(f"Demo console: {'PASS' if ok else 'FAIL'} ({reason})")
        app.exit(0 if ok else 1)

    def later(step, action):
        if step not in done:
            done.add(step)
            QTimer.singleShot(DEMO_ANSWER_DELAY_MS, action)

    def last_question():
        text = term.plain_text()
        if "answer=<y>" not in text:
            return finish(False, "answer to the question did not arrive")
        if f"password received ({len(DEMO_SECRET)} characters)" not in text:
            return finish(False, "password did not arrive")
        if DEMO_SECRET in text or DEMO_SECRET in term.html:
            return finish(False, "password is visible in the log")
        if screenshot and not grab(window, screenshot):
            return finish(False, "screenshot failed")
        term.answer("y")

    def on_prompt():
        prompt = term.prompt
        if prompt.get("kind") == "choice" and prompt.get("text") == "Install demo packages?":
            later("question", lambda: term.answer("y"))
        elif prompt.get("kind") == "password":
            later("password", lambda: term.sendPassword(DEMO_SECRET))
        elif prompt.get("kind") == "choice" and prompt.get("text") == "Finish the demo?":
            later("last", last_question)

    def on_finished(_flow, code):
        if term.state != "done" or code != 0:
            return finish(False, f"state {term.state}, exit {code}")
        if "finish=<y>" not in term.plain_text():
            return finish(False, "last answer did not arrive")
        finish(True, "colors, question, password and auto-close work")

    if not DEMO_SCRIPT.is_file():
        print(f"Demo script not found: {DEMO_SCRIPT}", file=sys.stderr)
        app.exit(1)
        return
    term.promptChanged.connect(on_prompt)
    term.finished.connect(on_finished)
    QTimer.singleShot(DEMO_TIMEOUT_MS, lambda: finish(False, "timeout"))
    backend.startDemo(DEMO_SCRIPT)


def main(argv=None):
    args = parse_args(sys.argv[1:] if argv is None else argv)
    try:
        from PySide6.QtCore import QTimer, QUrl
        from PySide6.QtGui import QGuiApplication, QIcon
        from PySide6.QtQml import QQmlApplicationEngine
        from PySide6.QtQuickControls2 import QQuickStyle
    except ImportError:
        print("PySide6 is missing. Install it with: sudo pacman -S pyside6", file=sys.stderr)
        return 1
    from .backend import Backend
    if args.demo_claude and not DEMO_CLAUDE.is_file():
        print(f"Demo conversation not found: {DEMO_CLAUDE}", file=sys.stderr)
        return 1

    # Eigene Komponenten auf Basic, damit der Plasma-Stil nichts überschreibt.
    QQuickStyle.setStyle("Basic")
    app = QGuiApplication(sys.argv[:1])
    app.setApplicationName("Scintilla Orbit")
    app.setOrganizationName("Scintilla")
    app.setDesktopFileName("scintilla-orbit")
    app.setWindowIcon(QIcon.fromTheme("scintilla-orbit", QIcon(str(ICON_FILE))))

    backend = Backend(language=args.lang, claude_demo=str(DEMO_CLAUDE) if args.demo_claude else "")
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.setInitialProperties({"startPage": "install" if args.demo_console else args.page})
    engine.load(QUrl.fromLocalFile(str(QML_MAIN)))
    if not engine.rootObjects():
        print("Could not load the QML interface.", file=sys.stderr)
        return 1
    window = engine.rootObjects()[0]

    app.aboutToQuit.connect(backend.shutdown)
    backend.start()
    if args.demo_console:
        # Erst starten, wenn die Oberfläche ihre Farben an den Runner gegeben hat.
        QTimer.singleShot(300, lambda: run_demo(app, window, backend, args.screenshot))
    elif args.demo_claude and args.page == "claude":
        from .claude import SUGGEST_JOURNAL
        QTimer.singleShot(DEMO_CLAUDE_DELAY_MS, lambda: backend.claude.send(backend._tr(SUGGEST_JOURNAL)))
    if args.screenshot and not args.demo_console:
        QTimer.singleShot(SCREENSHOT_DELAY_MS, lambda: save_screenshot(app, window, args.screenshot))
    # Strg+C im Terminal beendet die App sofort.
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    return app.exec()
