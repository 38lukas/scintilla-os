# Scintilla OS – Arbeitsregeln

Scintilla OS ist Lukas' eigene, bloatfreie Linux-Distribution: Ubuntu 26.04 als Basis, darauf ein Einrichtungs-Skript für Gaming (Nvidia, Steam, Proton) und eine möglichst tiefe Claude-Integration. Stack: Bash-Skripte, `gsettings`/`dconf`, apt, GNOME-Erweiterungen, CSS-Theme. Doku: `README.md`. Planung und Entscheidungen: memex `Projekte/Scintilla OS/`.

## Lernprojekt: immer kurz erklären
Lukas lernt mit diesem Projekt Linux. Jede Antwort, die etwas ändert oder einen Linux-Begriff benutzt, endet mit einem Abschnitt **„Kurz erklärt“**:
- 2–5 Sätze in einfachem Deutsch, verständlich ohne Linux-Vorwissen.
- Fachbegriffe beim ersten Auftreten in einem Halbsatz erklären, z. B. „`apt`, der Paketmanager, also eine Art App Store für das Terminal“.
- Gern ein Vergleich aus dem Alltag oder mit Windows.
- Erklären, *was* passiert und *warum*, nicht jede Zeile.
- Bei Befehlen, die das System ändern (`sudo`, Partitionen, Treiber, Bootloader): ein Satz dazu, was schiefgehen kann und wie man es rückgängig macht.

## Zielsystem
- Ubuntu 26.04 LTS, GNOME, Dual Boot neben Windows 11.
- Laptop Gigabyte Gaming A16 CVH: Intel i7-13620H, Nvidia RTX 5060 Laptop + Intel-iGPU (Hybridgrafik). Laut Händlerangaben, nicht geprüft.
- Die Claude-Desktop-App gibt es nur für Debian/Ubuntu (`.deb`, Beta). Computer Use fehlt unter Linux.
- Entwickelt und getestet wird direkt auf dem Laptop. Das ist Lukas' echtes System, keine VM.
- Skripte, die das System ändern (`install.sh`, `theme.sh`, alles mit `sudo`), startet Claude nie selbst. Lukas führt sie aus. Claude macht nur Syntax-Prüfungen und Befehle, die nur lesen.

## Delegation
- **Klein** (Frage, 1–3 Dateien, Doku, `.claude/`): selbst erledigen.
- **Normal** (mehr, neue Funktionen): ein `worker`-Subagent. Briefing: Ziel, schon gelesene Dateien, Grenzen, Prüfung. Bei Treibern, Partitionen, Bootloader oder dem Entfernen von Funktionen erst einen Plan zeigen und auf Freigabe warten.
- **`reviewer` nur, wenn Lukas „review“ sagt.** Dessen 🔴/🟠-Befunde selbst beheben oder einmal an denselben Worker zurückgeben.
- Abschlussbericht: was sich geändert hat, Prüfungen, was nur Lukas testen kann (Skript ausführen), Commit-Vorschlag, dann „Kurz erklärt“.

## Git
Committen und pushen, wenn Lukas es sagt. Conventional Commits, Englisch, höchstens 72 Zeichen. Nie force-pushen, nie nicht committete Änderungen verwerfen.

## Regeln
- Erst den betroffenen Code lesen, bestehenden Mustern folgen. Kleinste Änderung, die die Aufgabe erledigt.
- Skripte dürfen mehrfach laufen, ohne etwas kaputtzumachen: vorher prüfen, ob etwas schon installiert oder gesetzt ist.
- Shell-Skripte immer mit LF-Zeilenenden (`.gitattributes` erzwingt das), sonst laufen sie unter Linux nicht.
- Keine neuen Paketquellen, Abhängigkeiten oder Geheimnisse ohne Rückfrage.
- Doku, Berichte und Codekommentare auf Deutsch. Code, Log- und Fehlermeldungen auf Englisch.
- Aufbau der Shell-Skripte beibehalten (Vorbild: `install.sh`, `theme.sh`): Abschnitte mit Trennlinie `# ── Titel ───`, Reihenfolge Einstellungen → Hilfsfunktionen → Schritte (`Schritt 1: …`) → Ablauf. Über jedem nicht selbsterklärenden Block ein kurzer deutscher Kommentar, der sagt, was passiert und warum.
- Ehrlich berichten, was geprüft wurde und was nicht. Alles, was nur auf echtem Linux testbar ist, ausdrücklich so nennen.

## Befehle
- Syntax-Prüfung: `validate`-Skill, eine Zeile pro Prüfung.
- Installieren (nur auf Ubuntu 26.04, als normaler Benutzer): `bash install.sh`
- Theme-Prototyp: `bash theme.sh`, zurücksetzen mit `bash theme.sh reset`
