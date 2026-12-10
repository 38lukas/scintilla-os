# Scintilla OS

Eine eigene, bloatfreie Linux-Distribution: **Ubuntu 26.04** als Basis, optimiert für **Gaming** und eine möglichst tiefe **Claude-Integration**.

*Scintilla* ist Latein für „Funke“, im Englischen auch „die kleinste Spur“, also kein Bloat. Logo: `assets/icons/scintilla.svg`; die App-Symbole der Scintilla-Apps liegen daneben (neu zeichnen mit `python3 tools/make-icons.py`).

## Stand

Am Anfang. `install.sh` prüft zuerst das System und richtet dann die Bereiche in dieser Reihenfolge ein:

- `base`: Grundpakete (`curl`, `git`, `gnupg`).
- `snapshots`: Schnappschüsse mit Timeshift (siehe unten).
- `debloat`: entfernt Telemetrie (auch `ubuntu-insights`), Fehlerberichte, Pro-Werbung, Kleinst-Apps, Handbücher, chinesische Eingabemethoden, VM-Software (QEMU), Drucken (`cups` samt Filtern, Treibern und Druckereinrichtung, HP-Treiber), Netzwerkfreigaben (`avahi`, `rygel`), Bildschirmleser und die Snaps `hwctl`, `snap-store` (App-Zentrum; `.deb`-Dateien dann mit `sudo apt install ./datei.deb`) und `firefox` (Firefox nur, wenn ein anderer Browser Standard ist). Blendet die Hilfe im App-Menü aus, schaltet unnötige Dienste und Autostarts ab.
- `claude`: Claude-Desktop-App und Claude Code (`claude` im Terminal) aus Anthropics apt-Quellen. Super+C: Claude-App, Super+Shift+C: Claude Code im Terminal, Rechtsklick im Dateimanager → Skripte → „Claude Code im Terminal“, eine Systemnotiz mit erkannter Hardware in `~/.claude/CLAUDE.md`, die Claude Code in jedem Ordner liest.
- `gaming`: 32-Bit-Unterstützung, Nvidia-Treiber über `ubuntu-drivers`, Steam, `gamemode`, MangoHud und GOverlay, der Heroic Games Launcher, der Befehl `prime-run`, Discord als Snap.
- `apps`: VS Code als Snap von Microsoft, `gnome-sushi` für die Datei-Vorschau mit der Leertaste, Gradia als Snap für Screenshots mit Pfeilen, Text und Schwärzen über Super+Shift+S, Spotify als Snap, die Befehle `scintilla-updates` und `scintilla-doctor`.
- `theme`: der Look (siehe unten).
- `desktop`: Claude, Terminal, Steam und Discord in der Taskleiste, Ordner „Unterhaltung“, „Gaming“ und „System“ in der App-Übersicht, Scintilla-Funke als Startknopf, Aktivitäten-Knopf ausgeblendet.
- `icons`: eigene Icons für System-Apps und orange Ordner (siehe unten).
- `entertainment`: Streaming-Dienste als Web-Apps im App-Menü (Crunchyroll und Netflix, öffnet sich in Chrome, Chromium, Brave oder Edge als eigenes Fenster, sonst als Tab im Standardbrowser).

Claude-App wieder entfernen: `sudo apt remove claude-desktop`, dann `sudo rm /etc/apt/sources.list.d/claude-desktop.list`.

Claude Code wieder entfernen: `sudo apt remove claude-code`, dann `sudo rm /etc/apt/sources.list.d/claude-code.list /etc/apt/keyrings/claude-code.asc`.

Entferntes zurückholen: `sudo apt install <paket>` bzw. `sudo snap install <snap>`, z. B. `sudo apt install cups` zum Drucken. Die Listen stehen oben in `steps/03-debloat.sh`. Abgeschaltete Autostarts: Datei in `~/.config/autostart/` löschen. Gesperrte Benutzerdienste: `systemctl --user unmask <dienst>`.

Steam wieder entfernen: `sudo apt remove steam-installer`.

Heroic wieder entfernen: `sudo apt remove heroic`.

Discord wieder entfernen: `sudo snap remove discord`.

`prime-run` wieder entfernen: `sudo rm /usr/local/bin/prime-run`. MangoHud und GOverlay: `sudo apt remove mangohud goverlay`.

VS Code bzw. Gradia wieder entfernen: `sudo snap remove code` bzw. `sudo snap remove gradia`. App-Ordner auflösen: in der App-Übersicht alle Apps aus dem Ordner ziehen, dann verschwindet er.

Crunchyroll oder Netflix wieder entfernen: `rm ~/.local/share/applications/scintilla-crunchyroll.desktop` bzw. `scintilla-netflix.desktop`.

Nvidia-Treiber wieder entfernen: `sudo apt purge 'nvidia-*' 'libnvidia-*'`, dann neu starten (danach läuft wieder der freie Treiber nouveau).

## Installation

Auf einer frischen Ubuntu-26.04-Installation im Repo-Ordner, als normaler Benutzer (nicht mit `sudo`):

```bash
bash install.sh
```

Das Skript darf mehrfach laufen. Was schon erledigt ist, überspringt es.

Nur einzelne Bereiche einrichten, z. B. nur Gaming: `bash install.sh gaming`. Mehrere gehen auch (`bash install.sh claude theme`), sie laufen immer in fester Reihenfolge, die Systemprüfung immer zuerst. Bereiche: `base` (Grundpakete), `snapshots` (Timeshift, Schnappschüsse vor apt und `install.sh`), `debloat` (Entschlacken), `claude` (Desktop-App, Claude Code, Tastenkürzel, Dateimanager, Systemnotiz), `gaming` (32 Bit, Nvidia, Steam, Heroic, MangoHud, `prime-run`, Discord), `apps` (VS Code, Datei-Vorschau, Screenshots, Spotify, `scintilla-updates`, `scintilla-doctor`), `theme` (Look), `desktop` (Taskleiste, App-Ordner, Startknopf), `icons` (eigene Icons für System-Apps, siehe unten), `entertainment` (Crunchyroll und Netflix als Web-Apps).

Aufbau: `install.sh` steuert den Ablauf, `lib/common.sh` enthält gemeinsame Hilfsfunktionen, `steps/` die einzelnen Bereiche in der Reihenfolge, in der sie laufen (`01-system.sh` bis `10-entertainment.sh`, der Look steht in `07-theme.sh`), `bin/` die Helfer-Skripte `scintilla-updates`, `scintilla-doctor` und `scintilla-snapshot`, die `install.sh` ins System kopiert.

Tests: `bash tests/run.sh` prüft ohne Systemänderung die Heroic-Release-Abfrage, die Auswertung von `scintilla-updates`, die Prüfungen von `scintilla-doctor` und das Aufräumen der Schnappschüsse (mit Attrappen für curl, apt-get, sudo, timeshift, snap, fwupdmgr, git und die Systemwerkzeuge des Doctors, Daten in `tests/fixtures/`).

## Icons

Der Bereich `icons` (`steps/09-icons.sh`) ersetzt Icons von System-Apps: Für jede Datei `assets/icons/apps/<App-Kennung>.png` (z. B. `org.gnome.Settings.png` für „Einstellungen“) legt er eine Kopie des Starters in `~/.local/share/applications/` an, die auf das eigene Icon zeigt. Die Kopie entsteht bei jedem Lauf neu aus dem Original. Ordner im Dateimanager werden Scintilla-Orange statt Papirus-Blau (Überlagerung in `~/.local/share/icons/Papirus-Dark`, löschen macht sie wieder blau). Sichtbar nach Ab- und Anmelden. Rückgängig: die Kopie löschen. Den Startknopf (Scintilla-Funke statt GNOME-Fuß) und den ausgeblendeten Aktivitäten-Knopf daneben setzt der Bereich `desktop` (`steps/08-desktop.sh`).

## Schnappschüsse

Der Bereich `snapshots` (`steps/02-snapshots.sh`) installiert Timeshift (rsync-Modus) und macht automatisch einen Schnappschuss des Systems vor jedem apt-Lauf und vor jedem Lauf von `install.sh`. Gesichert wird das System, nicht `/home`. Die Schnappschüsse liegen in `/timeshift/snapshots/` auf der Root-Partition. Es bleiben die 3 neuesten, höchstens einer pro Stunde (Einstellungen oben in `steps/02-snapshots.sh`). Selbst in der Timeshift-App angelegte Schnappschüsse löscht das Skript nie. Eine vorhandene Timeshift-Konfiguration bleibt unangetastet. Das schützt das System vor kaputten Updates, ist aber keine Sicherung von `/home` und hilft nicht, wenn die Festplatte ausfällt.

Wiederherstellen: in der Timeshift-App oder mit `sudo timeshift --restore`. Startet das System nicht mehr: vom Ubuntu-USB-Stick starten („Ubuntu ausprobieren“), Timeshift dort installieren und wiederherstellen. Wegen Dual Boot mit Windows: GRUB beim Wiederherstellen nicht neu installieren (in der App unter „Bootloader-Optionen“ abwählen, im Terminal die Frage nach GRUB mit Nein beantworten), sonst kann der Windows-Eintrag im Bootmenü fehlen.

Von Hand: „Scintilla Snapshot“ im App-Menü macht sofort einen, ohne Stundenregel, und fragt im Terminal nach dem Passwort.

Wieder entfernen: `sudo apt remove timeshift`, dann `sudo rm /etc/apt/apt.conf.d/80-scintilla-snapshot /usr/local/sbin/scintilla-snapshot`, `rm ~/.local/share/applications/scintilla-snapshot.desktop ~/.local/share/icons/hicolor/scalable/apps/scintilla-snapshot.svg` und `sudo rm -r /timeshift` (löscht alle Schnappschüsse).

## Scintilla Doctor: Gesundheitscheck und Updates

Der Bereich `apps` installiert die Befehle `scintilla-doctor` und `scintilla-updates` (Vorlagen in `bin/`) und die App „Scintilla Doctor“.

`scintilla-doctor` prüft nur lesend, ohne sudo: Nvidia-Modul, Treiber und PRIME-Modus, Secure Boot, freien Speicher auf `/` und `/home`, fehlgeschlagene Dienste, Alter der Schnappschüsse, offene apt- und Snap-Updates (ohne Auffrischen der Paketlisten), ob ein Neustart nötig ist und Fehler im Journal seit dem Start (WARN ab 20 Zeilen). Jede Zeile hat den Status `[OK]`, `[WARN]`, `[FAIL]` oder `[SKIP]` (Werkzeug fehlt oder braucht root), danach zeigt der Abschnitt „Clean“, was sich aufräumen ließe (nur lesend: heruntergeladene Pakete im apt-Cache, nicht mehr benötigte Pakete aus `apt-get autoremove`, Journal-Einträge älter als 2 Wochen, deaktivierte Snap-Revisionen; die Journal-Größe ist die Gesamtgröße und zählt nicht zur Summe; unter 500 MB nur „nothing to clean up“), am Ende steht unter „Result“ die Zahl der Warnungen und Fehler; bei einem FAIL endet er mit Exit-Code 1. `scintilla-doctor --claude` gibt das Ergebnis an Claude Code, das die Probleme erklärt und Lösungen vorschlägt (vor sudo fragt es nach).

Im App-Menü startet „Scintilla Doctor“ (`scintilla-doctor --app`) alles in einem Terminalfenster: erst die Prüfungen, dann die Update-Übersicht von `scintilla-updates`. Bei offenen Updates fragt sie `Install updates now? [a/y/N/l]`: `y` installiert die Pakete (`sudo apt full-upgrade`, `sudo snap refresh`), `a` zusätzlich eine neue Scintilla-Version (`git pull --ff-only` im Repo, bei Erfolg `bash install.sh`; schlägt der Pull wegen eigener Commits oder Änderungen fehl, startet `install.sh` nicht und nichts wird verworfen), `l` zeigt erst die Bug fixes. `a` erscheint nur, wenn es eine neue Scintilla-Version gibt, `l` nur bei Bug fixes. Danach fragt sie bei mindestens 500 MB `Clean up now? [y/N]` und räumt mit `y` auf (`sudo apt-get clean`, `sudo apt-get autoremove --purge -y`, `sudo journalctl --vacuum-time=2weeks`, `sudo snap remove <name> --revision=<rev>` je alter Revision; Papierkorb, `~/.cache`, Steam-Daten und `/home` bleiben unberührt) und nennt den frei gewordenen Platz. Wurde etwas installiert, prüft sie Nvidia und Neustart noch einmal. Gab es Warnungen oder Fehler, bietet sie an, Claude zu fragen. Das Fenster bleibt bis Enter offen. „Scintilla Install“ startet `bash install.sh` aus dem Repo-Ordner im Terminal (alles einrichten bzw. auf den neuesten Stand bringen).

`scintilla-updates` zeigt vor einem Upgrade, was `sudo apt full-upgrade` tun würde, und ändert nichts. Nur wenn die Paketlisten älter als eine Stunde sind, frischt er sie vorher mit `sudo apt-get update` auf. Angezeigt wird je Zeile die Gruppe in Klammern: `[Scintilla]` (neue Commits auf GitHub; prüft per `git fetch` das Repo, aus dem installiert wurde, ohne Netz still übersprungen), `[Security]`, `[Third-party]` wie Chrome oder Claude, `[Snap]` und `[Firmware]` (aus `fwupdmgr get-updates`, nur angezeigt: BIOS-Updates bewusst von Hand mit `fwupdmgr update`) mit alter → neuer Version, `[Bug fixes]` (in der App eingeklappt), `[Important]`: wichtige Pakete mit ihrer Folge (Kernel und Nvidia: Neustart, GRUB/shim: Bootloader, GNOME Shell: ab- und wieder anmelden, systemd/libc6/dbus: Neustart empfohlen), neu installierte und entfernte Pakete (`[New]`, `[Removed]`), von Ubuntu noch zurückgehaltene Updates (`[Phased]`); die Trennlinie nennt die Zahl offener Updates und die Download-Größe.

Die frühere App „Scintilla Updates“ entfernt der Bereich `apps` automatisch.

Wieder entfernen: `sudo rm /usr/local/bin/scintilla-{doctor,updates}`, dann `rm ~/.local/share/applications/scintilla-{doctor,install}.desktop ~/.local/share/icons/hicolor/scalable/apps/scintilla-{doctor,install}.svg`

## Gaming

Ist Secure Boot an, erscheint nach dem Neustart nach der Treiber-Installation ein blauer Bildschirm „Perform MOK management“: „Enroll MOK“ wählen und das Passwort eingeben, das bei der Treiber-Installation festgelegt wurde, sonst lädt der Nvidia-Treiber nicht. `install.sh` weist am Ende darauf hin.

Spiele laufen standardmäßig auf der sparsamen Intel-Grafik, bis sie die Nvidia-Karte anfordern („on-demand“). In Steam: Rechtsklick auf ein Spiel → Eigenschaften → Startoptionen:

```
prime-run gamemoderun mangohud %command%
```

`prime-run` startet das Spiel auf der Nvidia-Karte, `gamemoderun` schaltet GameMode ein (mehr CPU-Leistung), `mangohud` blendet FPS und Temperaturen ein (Einstellungen über die App GOverlay). Jeden Teil kann man auch weglassen.

Spiele von Epic, GOG und Amazon laufen über den Heroic Games Launcher: In Heroic beim Store anmelden (z. B. Epic-Login), Spiel installieren, es läuft mit Proton bzw. Wine. Heroic kommt als `.deb` aus den offiziellen GitHub-Releases (Prüfsumme wird verglichen) und wird bei jedem `bash install.sh gaming` auf das neueste Release gebracht.

## Theme

Look: clean, warmes Fast-Schwarz und Claude-Orange (`#D97757`). Die Palette ist dieselbe wie in den Claude-Orange-Themes für VS Code und Windows Terminal. Der Bereich `theme` (`steps/07-theme.sh`) setzt den dunklen Modus, den Glas-Effekt [Blur My Shell](https://extensions.gnome.org/extension/3193/blur-my-shell/), eine CSS-Datei (`~/.config/gtk-4.0/gtk.css`) für GNOME-Apps und eine Palette für das Terminal (Ptyxis), die Icons `Papirus-Dark`, einen eigenen Mauszeiger (dunkel mit orangem Rand, Dateien in `assets/cursors/`, neu zeichnen mit `python3 tools/make-cursors.py`), die Schriften Nunito (Oberfläche) und JetBrains Mono (Terminal) und die Taskleiste [Simple Taskbar](https://extensions.gnome.org/extension/10448/simple-taskbar/) statt Ubuntus Dock. Dazu kommen [Rounded Window Corners Reborn](https://extensions.gnome.org/extension/7048/rounded-window-corners-reborn/) (runde Fensterecken) und `fastfetch`: Jedes neue Terminal zeigt das Scintilla-Logo und die Systemdaten (Vorlagen in `assets/fastfetch/`). Eine eigene fastfetch-Konfiguration bleibt unangetastet. Alle Erweiterungen kommen von extensions.gnome.org und werden nach dem Ab- und wieder Anmelden sichtbar. Aktualisiert werden sie von GNOME selbst (App „Erweiterungen“). Die Farbwerte stehen oben in `steps/07-theme.sh`. Ändern, erneut ausführen: Desktop und Dock ändern sich sofort, Apps nach dem Neustart.

```bash
bash install.sh theme        # anwenden
bash install.sh reset-theme  # zurück zu Ubuntus Standard
```

## Plan

1. Ein Skript `install.sh` macht aus einer frischen Ubuntu-Installation Scintilla OS.
2. Entwickelt und getestet wird direkt auf dem Laptop.
3. Dann kommt die Claude-Integration (Skills, MCP-Server) direkt auf dem System dazu.
