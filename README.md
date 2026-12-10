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
- `apps`: Google Chrome und VS Code (AUR), Discord sowie Crunchyroll und Netflix als Web-Apps im App-Menü. Dazu die Apps „Scintilla Doctor“ und „Scintilla Install“ (siehe unten) und `pacman-contrib` für deren Werkzeuge `checkupdates` und `paccache`.
- `gaming`: Steam, Heroic Games Launcher (AUR), GameMode und MangoHud. Nimmt den Benutzer in die Gruppe `gamemode` auf und startet Steam und Heroic mit `prime-run` auf der Nvidia-Karte (eigene Starter in `~/.local/share/applications`). Braucht multilib aus `system`.

Wie man etwas wieder entfernt, steht jeweils oben in der Datei des Bereichs in `steps/`.

## Scintilla Doctor: Gesundheitscheck und Updates

Der Bereich `apps` installiert die Befehle `scintilla-doctor`, `scintilla-updates` und `scintilla-install` (Vorlagen in `bin/`) nach `/usr/local/bin` und die Apps „Scintilla Doctor“ und „Scintilla Install“ ins App-Menü. Beide öffnen ein Konsole-Fenster, das bis Enter offen bleibt.

`scintilla-doctor` prüft nur lesend, ohne sudo. Jede Zeile hat den Status `[OK]`, `[NOTE]` (Hinweis, zählt nicht), `[WARN]`, `[FAIL]` oder `[SKIP]` (Werkzeug fehlt oder nicht eingerichtet); bei einem FAIL endet er mit Exit-Code 1.

- **Nvidia**: Modul geladen, Treiberversion, `prime-run` vorhanden. **Nvidia DKMS**: Modul für jeden installierten Kernel gebaut. **Display**: an welcher Grafikkarte das interne Display hängt (an der Nvidia-Karte kostet das Akkulaufzeit).
- **Secure Boot**: an und Nvidia-Modul nicht geladen heißt, das unsignierte DKMS-Modul wird blockiert.
- **Kernel**: läuft der Zen-Kernel. **Reboot**: Neustart nötig, wenn der laufende Kernel oder der geladene Nvidia-Treiber nicht mehr der installierte ist. **Bootloader**: GRUB vorhanden, `grub.cfg` nicht älter als `/etc/default/grub`.
- **Storage**: freier Platz auf `/` und `/home`. **Btrfs**: Gerätefehler (`btrfs device stats`) und fehlende `compress`-Option. **Swap**: zram oder Swap aktiv.
- **Scheduler**: sched_ext-Scheduler (`scx_lavd`) aktiv. **Services**, **User units**: fehlgeschlagene Units des Systems und des Benutzers.
- **Snapshots**: Anzahl und Alter aus `snapper list`; ohne Snapper „not set up“.
- **Updates**: offene Updates aus `checkupdates` (fragt die Server ohne sudo; ohne `pacman-contrib` oder Netz der Stand des letzten `pacman -Sy`) und `paru -Qua` (AUR). **Mirrors**: Mirrorliste älter als 14 Tage. **Pacnew**: `.pacnew`- und `.pacsave`-Dateien in `/etc`. **WiFi**: `wireless-regdb` installiert.
- **Journal**: Fehlerzeilen seit dem Start (WARN ab 20); die harmlosen „ACPI BIOS Error“-Zeilen der Gigabyte-Firmware zählen nicht mit.

Danach zeigt „Clean“, was sich aufräumen ließe (ab 500 MB, sonst „nothing to clean up“): alte Dateien im Paket-Cache (`paccache`, die neuesten 2 Versionen bleiben), verwaiste Pakete (`pacman -Qdtq`), Journal-Einträge älter als 2 Wochen und die Ordner `paru/clone`, `yay` und `thumbnails` unter `~/.cache` (ab 50 MB, werden neu angelegt). `scintilla-doctor --claude` gibt das Ergebnis an Claude Code, das die Probleme erklärt.

Die App „Scintilla Doctor“ (`scintilla-doctor --app`) zeigt nach den Prüfungen die Update-Übersicht von `scintilla-updates`: `[Scintilla]` (neue Commits auf GitHub), `[Important]` (Kernel, Nvidia, Firmware: Neustart; Plasma: ab- und anmelden; systemd, glibc, mesa: Neustart empfohlen), `[AUR]`, `[Firmware]` (aus `fwupdmgr`, falls installiert; nur angezeigt) und `[Packages]` (der Rest, eingeklappt). `Install updates now? [a/y/N/l]`: `y` installiert die Pakete (`sudo pacman -Syu`, `paru -Sua`), `a` zusätzlich eine neue Scintilla-Version (`git pull --ff-only`, bei Erfolg `bash install.sh`), `l` zeigt erst die übrigen Paketnamen. Danach fragt sie `Clean up now? [y/N]` und räumt mit `y` auf (`sudo paccache -rk2`, `sudo pacman -Rns <verwaiste>` mit pacmans eigener Rückfrage, `sudo journalctl --vacuum-time=2weeks`, Löschen der genannten Cache-Ordner). Wurde etwas installiert, prüft sie Nvidia, DKMS und Neustart noch einmal. Bei Warnungen oder Fehlern bietet sie an, Claude zu fragen.

„Scintilla Install“ (`scintilla-install`) startet `bash install.sh` aus dem Repo-Ordner. Gibt es auf GitHub neue Commits, fragt sie vorher, ob sie geholt werden sollen (`git pull --ff-only`; verworfen wird nie etwas). Bereiche gehen als Argumente: `scintilla-install apps`.

Wieder entfernen: `sudo rm /usr/local/bin/scintilla-{doctor,updates,install}`, dann `rm ~/.local/share/applications/scintilla-{doctor,install}.desktop ~/.local/share/icons/hicolor/scalable/apps/scintilla-{doctor,install}.svg`

## Stand des Umbaus

Noch nicht für Arch und KDE gebaut:

- Schnappschüsse (Snapper statt Timeshift)
- Theme, Desktop und Icons für KDE
- Proton-GE (optional, später)

Bekannte Fehler:

- Die Tastenkürzel Super+C (Claude) und Super+Shift+C (Claude Code) funktionieren noch nicht.
- Der Dolphin-Eintrag „Claude Code im Terminal“ funktioniert noch nicht.

## Aufbau

`install.sh` steuert den Ablauf, `lib/common.sh` enthält gemeinsame Hilfsfunktionen, `steps/` die einzelnen Bereiche, `bin/` die Befehle der Scintilla-Apps. `assets/` und `tools/` enthalten Logo, Icons und Mauszeiger für den späteren KDE-Look.

Tests: `bash tests/run.sh` prüft ohne Systemänderung die Ausgabe-Helfer, die Paketinstallation (mit Attrappen für `pacman` und `sudo`), das Entfernen markierter Blöcke, die Helfer des Bereichs `system` (Konfigurationswerte, Hardware-Erkennung, `pacman.conf`) die Nvidia-Starter des Bereichs `gaming` sowie `scintilla-updates`, `scintilla-doctor` und `scintilla-install` (mit Attrappen für alle Systemwerkzeuge, Daten aus `tests/fixtures/`).
