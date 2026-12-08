# Scintilla OS

Eine eigene, bloatfreie Linux-Distribution: **Ubuntu 26.04** als Basis, optimiert für **Gaming** und eine möglichst tiefe **Claude-Integration**.

*Scintilla* ist Latein für „Funke“, im Englischen auch „die kleinste Spur“, also kein Bloat.

## Stand

Am Anfang. `install.sh` prüft das System, installiert die Grundpakete (`curl`, `git`, `gnupg`) und die Claude-Desktop-App aus Anthropics apt-Quelle. Design und Gaming folgen.

Claude-App wieder entfernen: `sudo apt remove claude-desktop`, dann `sudo rm /etc/apt/sources.list.d/claude-desktop.list`.

## Installation

Auf einer frischen Ubuntu-26.04-Installation im Repo-Ordner, als normaler Benutzer (nicht mit `sudo`):

```bash
bash install.sh
```

Das Skript darf mehrfach laufen. Was schon erledigt ist, überspringt es.

## Theme-Prototyp

Look: clean, Schwarz und Orange. `theme.sh` setzt den dunklen Modus, schwarzen Hintergrund und ein schwarzes Dock. Dazu schreibt es eine CSS-Datei (`~/.config/gtk-4.0/gtk.css`) für echtes Schwarz und ein eigenes Orange in GNOME-Apps. Die Farbwerte stehen oben im Skript. Ändern, erneut ausführen: Desktop und Dock ändern sich sofort, Apps nach dem Neustart.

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
