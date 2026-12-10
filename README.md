# Scintilla OS

Eine eigene, bloatfreie Linux-Distribution: **Arch Linux** mit **KDE Plasma** als Basis, optimiert für **Gaming** und eine möglichst tiefe **Claude-Integration**.

*Scintilla* ist Latein für „Funke“, im Englischen auch „die kleinste Spur“, also kein Bloat. Logo: `assets/icons/scintilla.svg`.

Die frühere Fassung auf Ubuntu-Basis liegt auf dem Branch `ubuntu`.

## Installation

1. Arch Linux mit `archinstall` installieren: Profil „Desktop → KDE Plasma“, Netzwerk „NetworkManager“.
2. Nach dem ersten Start als normaler Benutzer (nicht mit `sudo`):

```bash
git clone https://github.com/38lukas/scintilla-os.git ~/code/scintilla-os && cd ~/code/scintilla-os && bash install.sh
```

Das Skript darf mehrfach laufen. Was schon erledigt ist, überspringt es.

Nur einzelne Bereiche einrichten: `bash install.sh claude`. Mehrere gehen auch (`bash install.sh base claude`), sie laufen immer in fester Reihenfolge, die Systemprüfung immer zuerst.

## Bereiche

- `base`: aktualisiert das System, installiert Grundpakete (`curl`, `git`, `base-devel`, `konsole`, Dateimanager `dolphin`) und den AUR-Helfer `paru`.
- `system`: Kernel und Treiber für den Laptop: `linux-zen`, Microcode und Firmware, Intel- und Nvidia-Grafik (`nvidia-open-dkms`), Scheduler `scx_lavd`, multilib, schnelle Spiegelserver, Windows im GRUB-Menü, Bluetooth, Energieprofile und Schriften. Danach neu starten.
- `debloat`: entfernt Überflüssiges (derzeit `discover`). Zurückholen: `sudo pacman -S <paket>`.
- `claude`: Claude-Desktop-App (AUR-Paket `claude-desktop`) und Claude Code (`claude` im Terminal), Tastenkürzel, Eintrag im Dateimanager Dolphin und eine Systemnotiz in `~/.claude/CLAUDE.md`.
- `apps`: Google Chrome und VS Code (AUR), Discord sowie Crunchyroll und Netflix als Web-Apps im App-Menü.
- `gaming`: Steam, Heroic Games Launcher (AUR), GameMode und MangoHud. Nimmt den Benutzer in die Gruppe `gamemode` auf und startet Steam und Heroic mit `prime-run` auf der Nvidia-Karte (eigene Starter in `~/.local/share/applications`). Braucht multilib aus `system`.

Wie man etwas wieder entfernt, steht jeweils oben in der Datei des Bereichs in `steps/`.

## Stand des Umbaus

Noch nicht für Arch und KDE gebaut:

- Schnappschüsse (Snapper statt Timeshift)
- Theme, Desktop und Icons für KDE
- Proton-GE (optional, später)

Bekannte Fehler:

- Die Tastenkürzel Super+C (Claude) und Super+Shift+C (Claude Code) funktionieren noch nicht.
- Der Dolphin-Eintrag „Claude Code im Terminal“ funktioniert noch nicht.

## Aufbau

`install.sh` steuert den Ablauf, `lib/common.sh` enthält gemeinsame Hilfsfunktionen, `steps/` die einzelnen Bereiche. `assets/` und `tools/` enthalten Logo, Icons und Mauszeiger für den späteren KDE-Look.

Tests: `bash tests/run.sh` prüft ohne Systemänderung die Ausgabe-Helfer, die Paketinstallation (mit Attrappen für `pacman` und `sudo`), das Entfernen markierter Blöcke, die Helfer des Bereichs `system` (Konfigurationswerte, Hardware-Erkennung, `pacman.conf`) und die Nvidia-Starter des Bereichs `gaming`.
