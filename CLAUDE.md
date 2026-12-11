# Scintilla OS – Arbeitsregeln

Scintilla OS ist Lukas' eigene, bloatfreie Linux-Distribution: Arch Linux mit KDE Plasma als Basis, darauf ein Einrichtungs-Skript für Gaming (Nvidia, Steam, Proton) und eine möglichst tiefe Claude-Integration. Stack: Bash-Skripte, pacman und paru (AUR), KDE-Einstellungen über `kwriteconfig6`; die App Scintilla Orbit in `orbit/` ist Python mit PySide6 und QML. Doku: `README.md`. Planung und Entscheidungen: memex `Projekte/Scintilla OS/`.

Die alte Ubuntu-26.04/GNOME-Fassung liegt auf dem Branch `ubuntu`.

## Antworten
Kurz und verständlich, auf Deutsch. Keine eigenen Erklär-Abschnitte.

## Zielsystem
- Arch Linux, KDE Plasma 6 (Wayland), Dual Boot neben Windows 11.
- Laptop Gigabyte Gaming A16 CVH: Intel i7-13620H, Nvidia RTX 5060 Laptop + Intel-iGPU (Hybridgrafik).
- Die Claude-Desktop-App kommt aus dem AUR-Paket `claude-desktop` (verpackt Anthropics offizielles `.deb`). Computer Use fehlt unter Linux.
- Getestet wird zuerst in einer QEMU-VM unter `~/vm/arch` (`bash ~/vm/arch/start.sh`), danach auf dem Laptop, Lukas' echtem System. Nvidia ist nur auf dem Laptop testbar.
- Skripte, die das System ändern (`install.sh`, alles mit `sudo`), startet Claude nie selbst. Lukas führt sie aus. Claude macht nur Syntax-Prüfungen und Befehle, die nur lesen.

## Delegation
- **Klein** (Frage, 1–3 Dateien, Doku, `.claude/`): selbst erledigen.
- **Normal** (mehr, neue Funktionen): ein `worker`-Subagent. Briefing: Ziel, schon gelesene Dateien, Grenzen, Prüfung. Bei Treibern, Partitionen, Bootloader oder dem Entfernen von Funktionen erst einen Plan zeigen und auf Freigabe warten.
- **`reviewer` nur, wenn Lukas „review“ sagt.** Dessen 🔴/🟠-Befunde selbst beheben oder einmal an denselben Worker zurückgeben.
- Abschlussbericht: was sich geändert hat, Prüfungen, was nur Lukas testen kann (Skript ausführen), Commit-Vorschlag.

## Git
Committen und pushen, wenn Lukas es sagt. Conventional Commits, Englisch, höchstens 72 Zeichen. Nie force-pushen, nie nicht committete Änderungen verwerfen.

## Regeln
- Erst den betroffenen Code lesen, bestehenden Mustern folgen. Kleinste Änderung, die die Aufgabe erledigt.
- Skripte dürfen mehrfach laufen, ohne etwas kaputtzumachen: vorher prüfen, ob etwas schon installiert oder gesetzt ist.
- Shell-Skripte immer mit LF-Zeilenenden (`.gitattributes` erzwingt das), sonst laufen sie unter Linux nicht.
- Keine neuen Paketquellen, Abhängigkeiten oder Geheimnisse ohne Rückfrage.
- Doku, Berichte und Codekommentare auf Deutsch. Code, Log- und Fehlermeldungen auf Englisch.
- Aufbau der Shell-Skripte beibehalten (Vorbild: `install.sh`, `steps/`): Abschnitte mit Trennlinie `# ── Titel ───`, Reihenfolge Einstellungen → Hilfsfunktionen → Schritte (`Schritt 1: …`) → Ablauf. Kommentare sparsam: über jeder Funktion ein kurzer deutscher Einzeiler, sonst nur, wo ein Warum nicht aus dem Code hervorgeht.
- Ehrlich berichten, was geprüft wurde und was nicht. Alles, was nur auf echtem Linux testbar ist, ausdrücklich so nennen.

## Befehle
- Syntax-Prüfung: `validate`-Skill, eine Zeile pro Prüfung.
- Tests ohne Systemänderung: `bash tests/run.sh`; Orbit: `cd orbit && python3 -m unittest discover tests`
- Installieren (nur auf Arch mit KDE Plasma, als normaler Benutzer): `bash install.sh`, einzelne Bereiche: `bash install.sh <bereich>`
