"""Einstellungen von Orbit in ~/.config/scintilla-orbit/settings.json, ohne Qt (damit testbar)."""

import json
import os
from pathlib import Path

SETTINGS_FILE = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "scintilla-orbit" / "settings.json"


# Lädt die Einstellungen (leer, wenn die Datei fehlt oder kaputt ist).
def load(path=SETTINGS_FILE):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


# Speichert die Einstellungen; gibt zurück, ob es geklappt hat.
def save(data, path=SETTINGS_FILE):
    try:
        Path(path).parent.mkdir(parents=True, exist_ok=True)
        tmp = Path(f"{path}.tmp")
        tmp.write_text(json.dumps(data, indent=1) + "\n", encoding="utf-8")
        tmp.replace(path)
    except OSError:
        return False
    return True
