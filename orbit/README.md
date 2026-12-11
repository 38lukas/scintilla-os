# Scintilla Orbit

Teil von Scintilla OS (Ordner `orbit/`); installiert wird es mit `bash install.sh apps` aus dem Hauptordner.

Dashboard für Scintilla OS (Arch Linux mit KDE Plasma): System, Nvidia-Karte, Gesundheitscheck, Updates und Schnappschüsse auf einen Blick, dazu Leistungsmodi mit Gaming-Check, „Mit Windows neu starten“ und die Scintilla-Abläufe Install, Update und Snapshot. Oberfläche auf Deutsch oder Englisch. Dunkler, warmer Hintergrund mit aufsteigenden Funken, Glas-Karten, orangener Akzent.

Die Übersicht liest nur. Die drei Abläufe Install (`scintilla-install [bereich …]`, auch `reset-theme`), Update (`scintilla-doctor --app`) und Snapshot (`scintilla-snapshot create|restore`) laufen direkt in der App, ohne eigenes Konsole-Fenster, danach lädt das Dashboard neu.

## Abläufe in der App

- Jeder Ablauf läuft in einer eigenen PTY (`setsid --ctty`, `TERM=xterm-256color`, 100 Spalten, `PAGER=cat`), die Oberfläche blockiert nie. Es läuft immer nur einer; die Seitenleiste zeigt ihn mit pulsierendem Punkt, ein Klick springt zu seiner Seite.
- Die Konsole-Ansicht zeigt die Ausgabe mit den Farben des Themes (auch `\r`-Fortschrittszeilen), scrollt mit und lässt sich markieren oder ganz kopieren (Copy).
- Fragen werden zu Karten mit einem Knopf je Taste, der Standard ist hervorgehoben: `[?] … [a/y/N/l]` der Scintilla-Skripte, pacman-Fragen (`[Y/n]`, `[J/n]`, `Enter a selection (default=all):`) und der paru-Prompt `==>`. Darunter liegt immer ein Freitextfeld für alles andere.
- sudo-Passwort (`[sudo] Passwort für …:`): maskiertes Feld, die Eingabe geht direkt in die PTY und wird nie gespeichert, geloggt oder angezeigt. Orbit schickt es nur, wenn das Terminal gerade kein Echo zeigt.
- „Press Enter to close.“ beantwortet Orbit selbst und zeigt danach Done / Failed (exit N) mit Back und Run again. Beim Update heißt Exit-Code 1 nur: es bleiben Fehler.
- Stop schickt nach Rückfrage SIGINT an die Prozessgruppe (wie Strg+C), nach 6 Sekunden SIGTERM. Schließen der App während eines Ablaufs fragt nach und beendet ihn mit SIGHUP.
- Die Doctor-Frage „Ask Claude about the problems?“ wird zum Knopf „Ask Claude“: Claude Code ist ein TUI und öffnet sich deshalb als einzige Ausnahme in Konsole (`scintilla-doctor --claude`); der Ablauf in Orbit geht mit „nein“ weiter.

## Gaming und Leistungsmodus

Die Seite „Gaming“ schaltet zwischen vier Modi um: Energiesparen, Ausgewogen, Leistung und Gaming. Orbit ruft dafür `pkexec /usr/local/bin/scintilla-power set <modus>` auf (Helfer und polkit-Aktion kommen aus Scintilla OS, `bash install.sh apps`; ohne Passwort für den angemeldeten Benutzer), die Oberfläche blockiert dabei nicht, danach liest sie `scintilla-power status` neu. Was die Modi setzen, steht in der README von Scintilla OS. Gaming gilt bis zum nächsten Neustart und kostet Akku; Gigabytes Lüftermodi gibt es unter Linux nicht. Der aktive Modus steht auch in der Seitenleiste und auf der Übersicht.

Der Gaming-Check prüft nur über Dateien, ohne etwas auszuführen und ohne die Nvidia-Karte zu wecken: `prime-run`, GameMode samt Gruppe `gamemode`, MangoHud, Vulkan-Loader und die Vulkan-Treiber für Nvidia und Intel (pacman-Datenbank, ICD-Dateien) und ob der Steam-Starter `prime-run` nutzt. Die Startoption eines Spiels lässt sich nicht prüfen, sie steht als Tipp mit Kopierknopf darunter: `prime-run gamemoderun mangohud %command%`.

Die Karte „Proton-GE“ liest beim Öffnen der Seite und nach jeder Installation `scintilla-proton status` im Hintergrund (fragt das Netz, kann dauern) und zeigt installierte und neueste Version sowie „Aktuell“, „Update verfügbar“, „Nicht installiert“ oder „Offline“. „Installieren“ bzw. „Aktualisieren“ startet `scintilla-proton install` (ohne sudo) in der eingebetteten Konsole. Läuft Steam, erinnert die Karte daran, Steam neu zu starten. Fehlt der Befehl, zeigt sie `bash install.sh gaming`.

„Mit Windows neu starten“ auf der Übersicht ruft nach einer Rückfrage `pkexec /usr/local/bin/scintilla-power reboot-windows` auf: Windows startet einmalig, danach wieder Linux. Fehlt der Helfer, zeigt Orbit den Hinweis `bash install.sh apps`.

## Addon Claude

Optional und standardmäßig aus: Unter „Einstellungen“ schaltet „Claude-Chat in Orbit“ eine eigene Seite „Claude“ frei (gespeichert als `"claude": true` in `settings.json`). Ist das Addon aus, gibt es keinen Navipunkt und im Hintergrund läuft nichts. Fehlt `claude` (PATH oder `~/.local/bin/claude`), ist der Schalter gesperrt mit dem Hinweis `bash install.sh claude`.

- Orbit fragt das installierte Claude Code mit dem eigenen Login, ohne API-Schlüssel und ohne Python-SDK: `claude -p --output-format stream-json --verbose --include-partial-messages` per `QProcess`, die Oberfläche blockiert nie. Folgefragen gehen mit `--resume <session_id>` weiter, „Neuer Chat“ fängt frisch an, Stopp beendet den Prozess.
- Nur lesende Werkzeuge: `--tools Read,Grep,Glob,Bash`, Bash nur mit der Liste `ALLOWED_TOOLS` in `scintilla_orbit/claude.py` (`journalctl`, `systemctl status`/`--failed`, `pacman -Q`/`-Qi`, `scintilla-doctor`, `scintilla-power status`, `scintilla-proton status`, `df`, `free`, `lsblk`, `uname`, zum Filtern hinter einer Pipe `head`, `tail`, `grep`, `wc`). `--permission-mode dontAsk` lehnt alles andere ab, ohne nachzufragen; Edit, Write, Web, `journalctl --vacuum…` und `~/.ssh` sind ausdrücklich verboten. `--strict-mcp-config` lädt keine MCP-Server.
- Arbeitsordner ist der leere Ordner `~/.cache/scintilla-orbit/claude`, damit kein Projekt-`CLAUDE.md` mitkommt (`~/.claude/CLAUDE.md` gilt weiter).
- Mit `--append-system-prompt` gehen ein kurzer englischer Prompt (Antwortsprache = Orbit-Sprache) und der aktuelle Zustand aus den vorhandenen Sammlern mit: Host, Kernel, Laufzeit, CPU, RAM, Temperatur, Akku, Laufwerke, Nvidia, Leistungsmodus, Updates, letzter Schnappschuss und die WARN/FAIL-Zeilen aus dem Doctor-Zwischenspeicher. Über dem Eingabefeld lässt sich aufklappen, was genau gesendet wird.
- Antworten erscheinen beim Schreiben, Werkzeug-Aufrufe als dezente Zeile („liest …“). Schlägt Claude einen Befehl in einem ```` ```orbit-run ```` -Block vor, wird er zur Karte mit „Kopieren“ und „In Konsole ausführen“; ausgeführt wird erst nach einer Rückfrage mit dem genauen Befehl, als `bash -c` in der eingebetteten Konsole (sudo-Passwortfeld wie bei den anderen Abläufen, nur ein Ablauf gleichzeitig).
- Bei leerem Chat stehen Vorschläge aus dem Zustand da (Journal-Warnung, Nvidia wach, Fehler, Updates). Auf der Seite „Updates & Zustand“ hat jede WARN/FAIL-Zeile einen Knopf „Claude fragen“, der die Frage vorbefüllt.
- Nicht angemeldet, Limit erreicht, Netzfehler: verständliche Meldung im Chat (aus dem `result`-Ereignis oder stderr).

## Fenster und Tastatur

- Strg+1 … Strg+7 wechselt die Seite (Claude nur mit Addon), F5 lädt die aktuelle Seite neu (Übersicht und „Updates & Zustand“: neue Prüfung), Strg+Q beendet. Enter bestätigt eine Rückfrage nur, wenn sie nichts Gefährliches auslöst.
- Endet ein Ablauf oder stellt er eine Frage, während das Fenster nicht aktiv ist, meldet sich Orbit in der Kontrollleiste. Das Ende steht außerdem als Hinweis unten rechts, und der Ablauf bleibt in der Seitenleiste mit der Farbe des Ergebnisses stehen, bis seine Seite geöffnet oder dort „Zurück“ gedrückt wurde.
- Orbit läuft nur einmal: Ein zweiter Start holt das offene Fenster nach vorn (mit `--page` auch auf die Seite) und beendet sich. Der Eintrag im App-Menü hat dafür die Aktionen „Updates & Zustand“, „Gaming“ und „Schnappschüsse“.
- Die Fenstergröße steht beim Schließen als `"window"` in `settings.json`. Animationen laufen nur im aktiven Fenster; ist es minimiert, fragt Orbit die schnellen Werte nur alle 30 Sekunden ab. Der Gesundheitscheck läuft von selbst neu, wenn sein Ergebnis älter als 30 Minuten ist und kein Ablauf läuft.

## Sprache

Unter „Einstellungen“ lässt sich die Sprache wählen, Deutsch oder Englisch; sie gilt sofort, ohne Neustart. Ohne gespeicherte Wahl gilt die Systemsprache, sonst Englisch. Die Wahl steht in `~/.config/scintilla-orbit/settings.json`. Die Rohausgabe der Scintilla-Skripte in der Konsole bleibt Englisch. Wo Orbit daraus eigene Oberfläche macht (Prüfzeilen und Aufräum-Liste des Doctors, Fragen als Karte, bekannte Schnappschuss-Beschreibungen), übersetzt es bekannte Zeilen über die Tabelle `OUTPUT_DE`; unbekannte Zeilen bleiben Englisch. Zahlen, Datum und Einheiten folgen der Sprache. Die Texte stehen in `scintilla_orbit/i18n.py`: Schlüssel ist der englische Text. `tests/test_i18n.py` prüft, dass jeder Text der Oberfläche einen deutschen Eintrag hat und dass in QML und Python kein Text an `tr()` vorbeigeht.

## Installation

Braucht Python 3, PySide6, psutil und `setsid` (util-linux, auf Arch immer da):

```bash
sudo pacman -S pyside6 python-psutil
bash install.sh
```

`install.sh` läuft ohne sudo und darf mehrfach laufen. Es kopiert das Programm nach `~/.local/share/scintilla-orbit` und legt den Starter `~/.local/bin/scintilla-orbit`, den Eintrag im App-Menü und das Symbol an. Aus dem Repo starten geht auch: `bin/scintilla-orbit`.

Optionen: `--page overview|install|health|snapshots|gaming|claude|settings` (Startseite), `--lang en|de` (Sprache nur für diesen Start, die gespeicherte Wahl bleibt), `--screenshot <pfad>` (Bild nach ein paar Sekunden speichern und beenden).

Zum Testen ohne Systemänderung: `bin/scintilla-orbit --demo-console` startet statt eines echten Skripts `tests/fixtures/fake-flow.sh` (Farben, Fortschrittszeile, Fragen, Passwort-Prompt wie bei sudo, aber ohne sudo), beantwortet alles automatisch und meldet `Demo console: PASS` oder `FAIL` (Exit-Code 0 oder 1). Mit `--screenshot <pfad>` entsteht das Bild bei der letzten offenen Frage.

Für Bilder der Claude-Seite ohne Anmeldung und ohne Kontingent: `bin/scintilla-orbit --demo-claude --page claude` schaltet das Addon nur für diesen Start ein und spielt statt `claude` die Aufzeichnung `tests/fixtures/claude-conversation.jsonl` ab (mit Werkzeug-Zeile und orbit-run-Karte; auf Englisch `claude-conversation-en.jsonl`); mit `--page settings` oder `--page health` zeigt es den Schalter bzw. „Claude fragen“, ohne etwas zu senden.

Für Bilder der Proton-GE-Karte ohne Netz und ohne den Befehl: `SCINTILLA_ORBIT_PROTON_STATUS=tests/fixtures/proton-update.txt bin/scintilla-orbit --page gaming` liest die Datei statt `scintilla-proton status`; Installieren ruft weiter den echten Befehl auf.

## Screenshots

_Platzhalter_

## Datenquellen

- System: psutil (CPU, RAM, Temperatur, Akku, `/` und `/home`), `plasmashell --version`.
- Nvidia: nur `/sys/bus/pci/devices/*/power/runtime_status` und `/proc/driver/nvidia/version`. Die Karte wird nie geweckt, kein `nvidia-smi`.
- Health und Updates: `scintilla-doctor` ohne Argument (liest nur), Ergebnis in `~/.cache/scintilla-orbit/doctor.json`. Neue Scintilla-Commits: `git rev-list HEAD..@{u}` ohne fetch.
- Snapshots: `snapper --csvout -c root list` ohne sudo; ohne Rechte oder Snapper ein Leerzustand.
- Leistungsmodus: `scintilla-power status` (liest nur, ohne root). Proton-GE: `scintilla-proton status` (ohne root). Gaming-Check: `/var/lib/pacman/local`, `/usr/share/vulkan/icd.d`, `/etc/group` und `~/.local/share/applications/steam.desktop`.

Fehlt etwas (VM, kein Nvidia, kein Snapper), zeigt die Karte das statt eines Fehlers.

## Aufbau

- `scintilla_orbit/app.py`: Start, Kommandozeile.
- `scintilla_orbit/backend.py`: Brücke zu QML (Eigenschaften, Aktionen, Hintergrund-Threads).
- `scintilla_orbit/runner.py`: Abläufe in der PTY (Lesen über `QSocketNotifier`, Antworten, Abbrechen).
- `scintilla_orbit/terminal.py`: ANSI-Umsetzung und Erkennen von Fragen, ohne Qt und testbar.
- `scintilla_orbit/collectors.py`, `parsers.py`: Datensammler und Parser ohne Qt, testbar.
- `scintilla_orbit/claude.py`: Addon Claude ohne Qt, testbar (Aufruf, Zustandsblock, Stream-JSON-Parser, orbit-run-Blöcke); `claude_chat.py`: der `QProcess`-Teil, Seite `qml/ClaudePage.qml`.
- `scintilla_orbit/i18n.py`, `settings.py`: Übersetzungen und Einstellungen ohne Qt, testbar; in QML übersetzt `Lang.tr("…")` (`qml/Lang.qml`).
- `scintilla_orbit/qml/`: Oberfläche, Seiten `GamingPage.qml` und `SettingsPage.qml`, Konsole-Ansicht in `ConsoleView.qml` und `PromptCard.qml`; alle Farben und der Partikel-Stil (`particleStyle`: `sparks` oder `ice`) in `Theme.qml`.
- `scintilla_orbit/assets/`: Logo, Symbole der Seiten, Windows-Symbol, Partikel-Sprites.
- `bin/`, `data/`: Starter, `.desktop`-Datei, App-Symbol.
- `tests/`: `python3 -m unittest discover tests`
