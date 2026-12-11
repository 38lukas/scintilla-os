"""Tests für Übersetzungen und Einstellungen: Jeder Text der Oberfläche hat einen deutschen Eintrag."""

import re
import tempfile
import unittest
from pathlib import Path

from scintilla_orbit import claude, collectors, i18n, settings, terminal

PACKAGE = Path(__file__).parent.parent / "scintilla_orbit"
# tr("…") in QML, self._tr("…") und self.translate("…") in Python.
TR_CALL = re.compile(r'(?:\btr|_tr|translate)\(\s*"((?:[^"\\]|\\.)*)"')
PLACEHOLDER = re.compile(r"%\d")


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

    def test_placeholders_match(self):
        for english, german in i18n.DE.items():
            self.assertEqual(sorted(PLACEHOLDER.findall(english)), sorted(PLACEHOLDER.findall(german)), english)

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
