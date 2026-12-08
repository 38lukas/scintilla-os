# Scintilla OS

Eine eigene, bloatfreie Linux-Distribution: **Ubuntu 26.04** als Basis, optimiert für **Gaming** und eine möglichst tiefe **Claude-Integration**.

*Scintilla* ist Latein für „Funke“, im Englischen auch „die kleinste Spur“, also kein Bloat.

## Stand

Am Anfang. `install.sh` prüft das System, installiert die Grundpakete (`curl`, `git`, `gnupg`), entfernt Telemetrie, Fehlerberichte, Pro-Werbung und Kleinst-Apps, schaltet unnötige Dienste ab, installiert die Claude-Desktop-App und Claude Code (`claude` im Terminal) aus Anthropics apt-Quellen und setzt zum Schluss den Look über `theme.sh`. Gaming folgt.

Claude-App wieder entfernen: `sudo apt remove claude-desktop`, dann `sudo rm /etc/apt/sources.list.d/claude-desktop.list`.

Claude Code wieder entfernen: `sudo apt remove claude-code`, dann `sudo rm /etc/apt/sources.list.d/claude-code.list /etc/apt/keyrings/claude-code.asc`.

## Installation

Auf einer frischen Ubuntu-26.04-Installation im Repo-Ordner, als normaler Benutzer (nicht mit `sudo`):

```bash
bash install.sh
```

Das Skript darf mehrfach laufen. Was schon erledigt ist, überspringt es.

## Theme-Prototyp

Look: clean, warmes Fast-Schwarz und Claude-Orange (`#D97757`). Die Palette ist dieselbe wie in den Claude-Orange-Themes für VS Code und Windows Terminal. `theme.sh` setzt den dunklen Modus, Hintergrund und Dock, eine CSS-Datei (`~/.config/gtk-4.0/gtk.css`) für GNOME-Apps und eine Palette für das Terminal (Ptyxis). Die Farbwerte stehen oben im Skript. Ändern, erneut ausführen: Desktop und Dock ändern sich sofort, Apps nach dem Neustart.

```bash
bash theme.sh          # anwenden
bash theme.sh reset    # zurück zu Ubuntus Standard
```

## Plan

1. Ein Skript `install.sh` macht aus einer frischen Ubuntu-Installation Scintilla OS.
2. Entwickelt und getestet wird zuerst in einer Ubuntu-VM, danach auf dem echten Laptop.
3. Dann kommt die Claude-Integration (Skills, MCP-Server) direkt auf dem System dazu.

## Lernprojekt

Das Projekt ist auch zum Linux-Lernen gedacht. Claude erklärt jeden Schritt kurz in einfachem Deutsch, siehe `CLAUDE.md`.
