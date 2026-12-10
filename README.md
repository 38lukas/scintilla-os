# Scintilla OS

Eine eigene, bloatfreie Linux-Distribution: **Arch Linux** mit **KDE Plasma** als Basis, optimiert für **Gaming** und eine möglichst tiefe **Claude-Integration**.

*Scintilla* ist Latein für „Funke“, im Englischen auch „die kleinste Spur“, also kein Bloat. Logo: `assets/icons/scintilla.svg`.

Dieser Branch (`arch`) ist der Umbau auf Arch Linux. Der Branch `main` enthält noch die frühere Fassung auf einer anderen Basis.

## Installation

1. Arch Linux mit `archinstall` installieren: Profil „Desktop → KDE Plasma“, Netzwerk „NetworkManager“.
2. Nach dem ersten Start als normaler Benutzer (nicht mit `sudo`):

```bash
git clone -b arch https://github.com/38lukas/scintilla-os.git ~/code/scintilla-os && cd ~/code/scintilla-os && bash install.sh
```

Das Skript darf mehrfach laufen. Was schon erledigt ist, überspringt es.

Nur einzelne Bereiche einrichten: `bash install.sh claude`. Mehrere gehen auch (`bash install.sh base claude`), sie laufen immer in fester Reihenfolge, die Systemprüfung immer zuerst.

## Bereiche

- `base`: aktualisiert das System, installiert Grundpakete (`curl`, `git`, `base-devel`, `konsole`) und den AUR-Helfer `paru`.
- `debloat`: entfernt Überflüssiges (derzeit `discover`). Zurückholen: `sudo pacman -S <paket>`.
- `claude`: Claude-Desktop-App (AUR-Paket `claude-desktop`) und Claude Code (`claude` im Terminal), Tastenkürzel, Eintrag im Dateimanager Dolphin und eine Systemnotiz in `~/.claude/CLAUDE.md`.
- `entertainment`: Google Chrome (AUR) sowie Crunchyroll und Netflix als Web-Apps im App-Menü.

Wie man etwas wieder entfernt, steht jeweils oben in der Datei des Bereichs in `steps/`.

## Stand des Umbaus

Noch nicht für Arch und KDE gebaut:

- Schnappschüsse (Snapper statt Timeshift)
- Gaming (Nvidia, Steam, Proton)
- Apps
- Theme, Desktop und Icons für KDE

Bekannte Fehler:

- Die Tastenkürzel Super+C (Claude) und Super+Shift+C (Claude Code) funktionieren noch nicht.
- Der Dolphin-Eintrag „Claude Code im Terminal“ funktioniert noch nicht.

## Aufbau

`install.sh` steuert den Ablauf, `lib/common.sh` enthält gemeinsame Hilfsfunktionen, `steps/` die einzelnen Bereiche. `assets/` und `tools/` enthalten Logo, Icons und Mauszeiger für den späteren KDE-Look.

Tests: `bash tests/run.sh` prüft ohne Systemänderung die Ausgabe-Helfer, die Paketinstallation (mit Attrappen für `pacman` und `sudo`) und das Entfernen markierter Blöcke.
