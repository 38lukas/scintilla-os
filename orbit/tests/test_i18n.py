"""Tests für Übersetzungen und Einstellungen: Jeder Text der Oberfläche hat einen deutschen Eintrag."""

import ast
import re
import tempfile
import unittest
from pathlib import Path

from scintilla_orbit import claude, collectors, i18n, parsers, settings, terminal

PACKAGE = Path(__file__).parent.parent / "scintilla_orbit"
# Skripte von Scintilla OS, aus deren Ausgabe OUTPUT_DE stammt (fehlen in einer installierten Kopie von Orbit).
SCRIPTS = [*sorted((Path(__file__).parent.parent.parent / "bin").glob("scintilla-*")),
           *sorted((Path(__file__).parent.parent.parent / "steps").glob("*.sh")),
           Path(__file__).parent / "fixtures" / "fake-flow.sh"]
# Farbvariablen mitten im Text der Skripte, z. B. ${C_DIM}.
# Auch das Mehrzahl-s, das die Skripte anhängen: "file$( ((n == 1)) || echo s)".
SCRIPT_COLOR = re.compile(r"\$\{?C_[A-Z]+\}?|\$\( \(\([^)]*\)\) \|\| echo s\)")
# Die Mehrzahl-Formen selbst stehen deshalb nicht wörtlich in den Skripten.
BUILT_PLURALS = {"%1 config files to merge (pacdiff): %2", "%1 packages nothing depends on: %2",
                 "%1 new commits on GitHub. Pull before installing?"}
FIXTURES = Path(__file__).parent / "fixtures"
# tr("…") in QML, self._tr("…") und self.translate("…") in Python.
TR_CALL = re.compile(r'(?:\btr|_tr|translate)\(\s*"((?:[^"\\]|\\.)*)"')
PLACEHOLDER = re.compile(r"%\d")

# QML: alle Zeichenketten außerhalb von tr("…") und out("…").
QML_LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"')
QML_TR_CALL = re.compile(r'(?:\btr|\bout)\(\s*"(?:[^"\\]|\\.)*"')
QML_COMMENT = re.compile(r"(^|\s)//.*$")
WORD = re.compile(r"[A-Za-zÄÖÜäöüß]{2,}")
# Technisch, kein Text: Kennungen und Pfade (klein), Kürzel und Statuswörter (groß), Farben, Locale-Namen.
TECHNICAL = re.compile(r"[a-z0-9_./:\-]+|[A-Z]{2,5}|#[0-9A-Fa-f]{6}|[a-z]{2}_[A-Z]{2}")
# Eigennamen, Befehle und Formate, die in beiden Sprachen gleich sind.
QML_SAME = {"Claude", "Proton-GE", "Scintilla", "Scintilla Orbit", "Scintilla OS · Arch · Plasma", "Deutsch", "English",
            "Kernel ", "Plasma ", "pacman ", "  ·  AUR ", "scintilla-install ", "HH:mm", "Nunito", "JetBrains Mono",
            # Tasten für Shortcut und ein Wert aus der Doctor-Ausgabe, der nur verglichen wird.
            "Enter", "Return", "Ctrl+", "Ctrl+Q", "checked now"}

# Python: Aufrufe, deren Argumente in der Oberfläche landen, und Schlüssel von Daten für die Oberfläche.
PY_UI_CALLS = {"emit": ("notice", "message"), "_add_error": None, "_power_done": None, "start": ("_terminal",)}
PY_UI_KEYS = {"text", "label", "reason", "detail", "title", "summary"}
# Namen von Bereichen, die in beiden Sprachen gleich sind.
PY_SAME = {"Claude", "Apps"}
# Englische Wörter, die nach dem Übersetzen einer bekannten Doctor-Zeile nicht mehr vorkommen dürfen.
ENGLISH = re.compile(r"\b(module|loaded|not|no|is|are|days|old|pending|free|failed|installed|lines|files|"
                     r"needed|running|checked|nothing|older|reclaimable|packages|required|enabled|disabled)\b")


# Wahr, wenn eine Zeichenkette wie ein Text für Menschen aussieht (nicht wie eine Kennung).
def looks_like_text(literal):
    return bool(WORD.search(literal)) and not TECHNICAL.fullmatch(literal)


# Sammelt Zeichenketten aus QML, die nicht durch tr() oder out() gehen.
def qml_plain_texts():
    found = set()
    for path in PACKAGE.glob("qml/*.qml"):
        for line in path.read_text(encoding="utf-8").splitlines():
            line = QML_TR_CALL.sub("", QML_COMMENT.sub("", line))
            found.update((path.name, literal) for literal in QML_LITERAL.findall(line) if looks_like_text(literal))
    return found


# Name einer aufgerufenen Funktion und des Objekts davor, z. B. ("emit", "notice") für self.notice.emit(…).
def call_name(node):
    func = node.func
    if isinstance(func, ast.Attribute):
        owner = func.value
        return func.attr, owner.attr if isinstance(owner, ast.Attribute) else getattr(owner, "id", "")
    return getattr(func, "id", ""), ""


# Sammelt aus einem Python-Modul Texte, die an tr() vorbei in die Oberfläche gehen:
# feste Texte und f-Strings als Argument der Aufrufe in PY_UI_CALLS, f-Strings unter den Schlüsseln in PY_UI_KEYS.
# Gibt (Ort, Text) zurück; fester Text unter einem Schlüssel zählt als "table" und muss nur einen Eintrag haben.
def python_plain_texts(path):
    direct, table = [], []
    tree = ast.parse(path.read_text(encoding="utf-8"))
    for node in ast.walk(tree):
        if isinstance(node, ast.Call):
            name, owner = call_name(node)
            if name in PY_UI_CALLS and (PY_UI_CALLS[name] is None or owner in PY_UI_CALLS[name]):
                for arg in node.args:
                    for part in ([arg.body, arg.orelse] if isinstance(arg, ast.IfExp) else [arg]):
                        if isinstance(part, ast.JoinedStr):
                            direct.append((f"{path.name}:{part.lineno}", "f-string"))
                        elif isinstance(part, ast.Constant) and isinstance(part.value, str) and looks_like_text(part.value):
                            direct.append((f"{path.name}:{part.lineno}", part.value))
        elif isinstance(node, ast.Dict):
            for key, value in zip(node.keys, node.values):
                if not (isinstance(key, ast.Constant) and key.value in PY_UI_KEYS):
                    continue
                for part in ([value.body, value.orelse] if isinstance(value, ast.IfExp) else [value]):
                    if isinstance(part, ast.JoinedStr):
                        direct.append((f"{path.name}:{part.lineno}", "f-string"))
                    elif isinstance(part, ast.Constant) and isinstance(part.value, str) and looks_like_text(part.value):
                        table.append((f"{path.name}:{part.lineno}", part.value))
    return direct, table


# Sammelt alle Texte, die im Quelltext direkt an tr() gehen.
def source_texts():
    texts = set()
    for path in [*PACKAGE.glob("qml/*.qml"), *PACKAGE.glob("*.py")]:
        texts.update(TR_CALL.findall(path.read_text(encoding="utf-8")))
    return texts - set(i18n.LANGUAGES)


class TranslationTest(unittest.TestCase):
    def test_every_source_text_is_translated(self):
        texts = source_texts()
        self.assertGreater(len(texts), 100)
        self.assertEqual(sorted(texts - set(i18n.DE)), [])

    def test_texts_from_data_are_translated(self):
        # Die Bereiche stehen in backend.py, das Qt braucht; hier nur ihre Texte aus dem Quelltext.
        source = (PACKAGE / "backend.py").read_text(encoding="utf-8")
        texts = set(re.findall(r'"text": "([^"]+)"', source[source.index("AREAS = ["):source.index("class Backend")]))
        self.assertEqual(len(texts), 8)
        texts.update(terminal.KEY_LABELS.values())
        texts.update([*claude.SUGGESTIONS, *claude.TOOL_VERBS.values(), *claude.ERROR_TEXTS.values()])
        with tempfile.TemporaryDirectory() as root:
            for groups in (set(), {"gamemode"}):
                texts.update(check["detail"] for check in
                             collectors.gaming_checks(sysroot=root, home=root, user="lukas", groups=groups))
        self.assertEqual(sorted(texts - set(i18n.DE)), [])

    def test_qml_texts_go_through_tr(self):
        # Was in QML nicht in tr() steht, ist entweder ein Eintrag (Datenlisten, später tr(modelData.label))
        # oder in beiden Sprachen gleich.
        plain = {(name, text) for name, text in qml_plain_texts() if text not in i18n.DE and text not in QML_SAME}
        self.assertEqual(sorted(plain), [])

    def test_python_texts_go_through_tr(self):
        for path in sorted(PACKAGE.glob("*.py")):
            direct, table = python_plain_texts(path)
            # terminal.py gibt bei Fragen den Text des Skripts weiter, den übersetzt out().
            known = set(i18n.DE) | set(i18n.OUTPUT_DE) | PY_SAME | {terminal.CLOSE_TEXT}
            self.assertEqual(direct, [], path.name)
            self.assertEqual([entry for entry in table if entry[1] not in known], [], path.name)

    def test_prompt_labels_are_translated(self):
        lines = ["[?] Install updates now? [a/y/N/l] ", "[?] Continue? ", "[?] Ask Claude about the problems? [y/N] ",
                 ":: Proceed with installation? [Y/n] ", "Enter a selection (default=all): ", "==> "]
        prompts = [terminal.detect_prompt(line) for line in lines]
        self.assertNotIn(None, prompts)
        labels = {option["label"] for prompt in prompts for option in prompt["options"]}
        self.assertGreaterEqual(len(labels), 7)
        self.assertEqual(sorted(labels - set(i18n.DE)), [])
        self.assertEqual(i18n.translate_output("de", prompts[-1]["text"]), "Wert eingeben (leer für keinen)")

    def test_placeholders_match(self):
        for english, german in [*i18n.DE.items(), *i18n.OUTPUT_DE.items()]:
            self.assertEqual(sorted(PLACEHOLDER.findall(english)), sorted(PLACEHOLDER.findall(german)), english)

    def test_doctor_output_is_translated(self):
        out = lambda text: i18n.translate_output("de", text)
        for name in ("doctor-ok.txt", "doctor-problems.txt"):
            result = parsers.parse_doctor((FIXTURES / name).read_text(encoding="utf-8"))
            texts = [text for check in result["checks"] for text in (check["name"], check["detail"])]
            texts += [result["clean"]["summary"], result["updates"]["source"]]
            texts += [item[key] for item in result["clean"]["items"] for key in ("group", "size", "text")]
            for text in texts:
                self.assertIsNone(ENGLISH.search(out(text)), f"{text} -> {out(text)}")
                self.assertEqual(i18n.translate_output("en", text), text)
        self.assertEqual(out("module loaded, driver 620.85.02, prime-run available"),
                         "Modul geladen, Treiber 620.85.02, prime-run vorhanden")
        self.assertEqual(out("pacman: 12 pending (last sync 3h ago), AUR: 2 pending; install with: scintilla-doctor --app"),
                         "pacman: 12 offen (letzter Abgleich vor 3 Std.), AUR: 2 offen; installieren mit: scintilla-doctor --app")
        self.assertEqual(out("13, newest 20 days old, is snapper-timeline.timer enabled?: bash install.sh snapshots"),
                         "13, der neueste ist 20 Tage alt, ist snapper-timeline.timer eingeschaltet?: bash install.sh snapshots")
        self.assertEqual(out("/: 3 GB free (4%), see Clean"), "/: 3 GB frei (4 %), siehe Aufräumen")
        self.assertEqual(out("2.1GB reclaimable"), "2,1 GB lassen sich freigeben")
        self.assertEqual(out("Snapshots"), "Schnappschüsse")
        self.assertEqual(out("Restore snapshot 7 now?"), "Schnappschuss 7 jetzt zurückspielen?")

    def test_output_patterns_still_exist_in_scripts(self):
        # Ändert jemand einen Text in den Skripten, bliebe die Zeile in Orbit unbemerkt Englisch.
        if len(SCRIPTS) < 5:
            self.skipTest("Scintilla OS scripts not found next to orbit/")
        source = SCRIPT_COLOR.sub("", "\n".join(path.read_text(encoding="utf-8") for path in SCRIPTS))
        missing = []
        for english in set(i18n.OUTPUT_DE) - BUILT_PLURALS:
            # Jedes feste Stück zwischen den Platzhaltern muss wörtlich vorkommen.
            pieces = [piece for piece in PLACEHOLDER.split(english) if len(piece.strip()) >= 2]
            if not all(piece in source for piece in pieces):
                missing.append(english)
        self.assertEqual(sorted(missing), [])

    def test_unknown_output_stays(self):
        for text in ("", "zram0 4 GB", "pacman -S --needed pyside6", "Some new line, never seen before"):
            self.assertEqual(i18n.translate_output("de", text), text)

    def test_translate(self):
        self.assertEqual(i18n.translate("de", "Mode: %1", "Gaming"), "Modus: Gaming")
        self.assertEqual(i18n.translate("en", "Mode: %1", "Gaming"), "Mode: Gaming")
        self.assertEqual(i18n.translate("de", "Not in the table %1", 3), "Not in the table 3")
        self.assertEqual(i18n.table("en"), {})

    def test_system_language(self):
        self.assertEqual(i18n.system_language({"LANG": "de_DE.UTF-8"}), "de")
        self.assertEqual(i18n.system_language({"LANG": "fr_FR.UTF-8"}), "en")
        self.assertEqual(i18n.system_language({"LANG": "de_DE.UTF-8", "LC_MESSAGES": "en_US.UTF-8"}), "en")
        self.assertEqual(i18n.system_language({}), "en")


class SettingsTest(unittest.TestCase):
    def test_save_and_load(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root, "orbit", "settings.json")
            self.assertEqual(settings.load(path), {})
            self.assertTrue(settings.save({"language": "de"}, path))
            self.assertEqual(settings.load(path), {"language": "de"})
            path.write_text("not json", encoding="utf-8")
            self.assertEqual(settings.load(path), {})


if __name__ == "__main__":
    unittest.main()
