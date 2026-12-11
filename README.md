# Scintilla OS

Eine eigene, bloatfreie Linux-Distribution: **Arch Linux** mit **KDE Plasma** als Basis, optimiert für **Gaming** und eine möglichst tiefe **Claude-Integration**.

*Scintilla* ist Latein für „Funke“, im Englischen auch „die kleinste Spur“, also kein Bloat. Logo: `assets/icons/scintilla.svg`.

Die frühere Fassung auf Ubuntu-Basis liegt auf dem Branch `ubuntu`.

## Installation

1. Arch Linux mit `archinstall` installieren: Profil „Desktop → KDE Plasma“, Netzwerk „NetworkManager“, Dateisystem btrfs mit den Standard-Subvolumes (`@` als `/`, nötig für `snapshots`), Bootloader GRUB, Swap auf zram. Diese drei richtet `install.sh` nicht selbst ein.
2. Nach dem ersten Start als normaler Benutzer (nicht mit `sudo`):

```bash
git clone https://github.com/38lukas/scintilla-os.git ~/code/scintilla-os && cd ~/code/scintilla-os && bash install.sh
```

Das Skript darf mehrfach laufen. Was schon erledigt ist, überspringt es; die Hinweise zum Ab- und Anmelden unter „Result“ kommen nur, wenn sich dafür etwas geändert hat.

Nur einzelne Bereiche einrichten: `bash install.sh claude`. Mehrere gehen auch (`bash install.sh base claude`), sie laufen immer in fester Reihenfolge, die Systemprüfung immer zuerst.

## Bereiche

- `base`: aktualisiert das System, installiert Grundpakete (`curl`, `git`, `base-devel`, `konsole`, Dateimanager `dolphin`) und den AUR-Helfer `paru` (ohne das Debug-Paket `paru-bin-debug`).
- `system`: Kernel und Treiber für den Laptop: `linux-zen`, Microcode und Firmware, Intel- und Nvidia-Grafik (`nvidia-open-dkms`), Scheduler `scx_lavd`, multilib, schnelle Spiegelserver (`reflector`, die Liste wird beim ersten Lauf gleich neu erzeugt), Windows im GRUB-Menü, `efibootmgr`, Bluetooth, Energieprofile, Firewall (siehe unten), Schriften, zram (halber Arbeitsspeicher, zstd; `vm.swappiness=180` und `vm.page-cluster=0` in `/etc/sysctl.d/99-scintilla-zram.conf`), btrfs mit Kompression und `noatime` (die alte `/etc/fstab` bleibt als `/etc/fstab.scintilla.bak`) und natürliches Scrollen auf dem Touchpad. Danach neu starten.
- `snapshots`: Schnappschüsse von `/` mit Snapper, vor jedem Paket-Update und im GRUB-Menü startbar (siehe unten). Braucht btrfs mit dem Subvolume `@` als `/`, sonst überspringt sich der Bereich.
- `debloat`: entfernt Überflüssiges (siehe unten). Zurückholen: `sudo pacman -S <paket>`.
- `claude`: Claude-Desktop-App (AUR-Paket `claude-desktop`) und Claude Code (`claude` im Terminal), Tastenkürzel, Eintrag im Dateimanager Dolphin und eine Systemnotiz in `~/.claude/CLAUDE.md`.
- `apps`: Google Chrome und VS Code (AUR), Discord, Spotify (`spotify-launcher`, lädt Spotify beim ersten Start von Spotifys Servern) sowie Crunchyroll und Netflix als Web-Apps im App-Menü. Dazu die App „Scintilla Orbit“ und die Scintilla-Befehle (siehe unten) sowie `pacman-contrib` für deren Werkzeuge `checkupdates` und `paccache`.
- `gaming`: Steam, Heroic Games Launcher (AUR), GameMode und MangoHud. Nimmt den Benutzer in die Gruppe `gamemode` auf und startet Steam und Heroic mit `prime-run` auf der Nvidia-Karte (eigene Starter in `~/.local/share/applications`). Dazu der Befehl `scintilla-proton` und, falls noch keine Version da ist, die neueste Proton-GE (siehe unten). Braucht multilib aus `system`.
- `theme`: der Scintilla-Look, warmes Fast-Schwarz mit Terrakotta-Orange (siehe unten). Danach ab- und wieder anmelden.

Wie man etwas wieder entfernt, steht jeweils oben in der Datei des Bereichs in `steps/`.

### Firewall

`system` installiert `ufw`, sperrt eingehende Verbindungen, lässt ausgehende frei und schaltet die Firewall ein (`ufw.service`). Surfen, Steam-Downloads, Discord und Updates gehen nur nach außen und laufen weiter. Was von außen erreichbar sein soll, gibt man selbst frei, im Terminal oder in den Systemeinstellungen unter „Firewall“ (`plasma-firewall`):

- Steam Remote Play und Spiele-Übertragung im Heimnetz: `sudo ufw allow 27036` und `sudo ufw allow 27031:27036/udp`, für die Übertragung zusätzlich `sudo ufw allow 27040/tcp`.
- KDE Connect (falls installiert): `sudo ufw allow 1714:1764/tcp` und `sudo ufw allow 1714:1764/udp`.
- Anzeigen: `sudo ufw status verbose`. Ausschalten: `sudo ufw disable`.

### Debloat

`debloat` arbeitet in vier Schritten; die Listen stehen oben in `steps/03-debloat.sh`:

1. Was bleiben soll, wird als ausdrücklich installiert markiert (`pacman -D --asexplicit`): alle Bestandteile von `plasma-meta` außer dem Bloat, dazu `openssh`, `python-psutil` und `noto-fonts-emoji`.
2. `plasma-meta` wird entfernt, nur das Meta-Paket selbst. Es hält sonst alle Plasma-Pakete fest, auch die überflüssigen.
3. Entfernt wird mit `pacman -Rns`, nur was installiert ist und an dem kein anderes Paket hängt: `discover`, `oxygen`, `oxygen-sounds`, `plasma-welcome`, `flatpak-kcm`, `print-manager`, `krdp`, `plasma-vault`, `kup`, `plasma-thunderbolt`, `plasma-browser-integration`, die Treiberreste `xf86-video-amdgpu`, `xf86-video-ati`, `xf86-video-nouveau`, `vulkan-radeon`, `vulkan-nouveau`, `libva-intel-driver`, dazu `network-manager-applet`, `paru-bin-debug` und `extra-cmake-modules`. Nicht mehr gebrauchte Abhängigkeiten gehen mit; die vollständige Liste steht vor dem Entfernen in der Ausgabe.
4. Verwaiste Pakete werden nur gemeldet, nicht gelöscht.

Zurückholen: `sudo pacman -S <paket>`, das Meta-Paket mit allem: `sudo pacman -S plasma-meta`.

## Scintilla Orbit und Scintilla Doctor: Zentrale, Gesundheitscheck und Updates

Der Bereich `apps` installiert die Befehle `scintilla-doctor`, `scintilla-updates`, `scintilla-install` und `scintilla-power` (Vorlagen in `bin/`) nach `/usr/local/bin`. Die Zentrale dafür ist die App „Scintilla Orbit“ (Ordner `orbit/`, eigene Doku in `orbit/README.md`): `apps` installiert `pyside6` und `python-psutil` und führt `orbit/install.sh` aus (App-Menü, `~/.local/bin/scintilla-orbit`). `/usr/local/bin/scintilla-orbit` startet sie auch im Terminal. Orbit ruft die Befehle auf; im Terminal gehen sie weiter direkt. Die früheren App-Einträge „Scintilla Doctor“, „Scintilla Install“ und „Scintilla Snapshot“ entfernt `apps`, sofern Scintilla sie angelegt hat.

`scintilla-doctor` prüft nur lesend, ohne sudo. Jede Zeile hat den Status `[OK]`, `[NOTE]` (Hinweis, zählt nicht), `[WARN]`, `[FAIL]` oder `[SKIP]` (Werkzeug fehlt oder nicht eingerichtet); bei einem FAIL endet er mit Exit-Code 1.

- **Nvidia**: Modul geladen, Treiberversion, `prime-run` vorhanden. **Nvidia DKMS**: Modul für jeden installierten Kernel gebaut. **Display**: an welcher Grafikkarte das interne Display hängt (an der Nvidia-Karte kostet das Akkulaufzeit).
- **Secure Boot**: an und Nvidia-Modul nicht geladen heißt, das unsignierte DKMS-Modul wird blockiert.
- **Kernel**: läuft der Zen-Kernel. **Reboot**: Neustart nötig, wenn der laufende Kernel oder der geladene Nvidia-Treiber nicht mehr der installierte ist. **Bootloader**: GRUB vorhanden, `grub.cfg` nicht älter als `/etc/default/grub`.
- **Storage**: freier Platz auf `/` und `/home`. **Btrfs**: Gerätefehler (`btrfs device stats`) und fehlende `compress`-Option. **Swap**: zram oder Swap aktiv.
- **Scheduler**: sched_ext-Scheduler (`scx_lavd`) aktiv. **Services**, **User units**: fehlgeschlagene Units des Systems und des Benutzers. **Firewall**: `ufw` eingeschaltet (ohne `ufw` „not set up“).
- **Snapshots**: Anzahl und Alter aus `snapper list` (WARN, wenn der neueste älter als 7 Tage ist, `grub-btrfsd` nicht läuft oder der initramfs-Hook `grub-btrfs-overlayfs` fehlt); ohne Snapper „not set up“.
- **Updates**: offene Updates aus `checkupdates` (fragt die Server ohne sudo; ohne `pacman-contrib` oder Netz der Stand des letzten `pacman -Sy`) und `paru -Qua` (AUR). **Mirrors**: Mirrorliste älter als 14 Tage. **Pacnew**: `.pacnew`- und `.pacsave`-Dateien in `/etc`. **WiFi**: `wireless-regdb` installiert.
- **Journal**: Fehlerzeilen seit dem Start (WARN ab 20); die harmlosen „ACPI BIOS Error“-Zeilen der Gigabyte-Firmware zählen nicht mit.

Danach zeigt „Clean“, was sich aufräumen ließe (ab 500 MB, sonst „nothing to clean up“): alte Dateien im Paket-Cache (`paccache`, die neuesten 2 Versionen bleiben), verwaiste Pakete (`pacman -Qdtq`), Journal-Einträge älter als 2 Wochen und die Ordner `paru/clone`, `yay` und `thumbnails` unter `~/.cache` (ab 50 MB, werden neu angelegt). `scintilla-doctor --claude` gibt das Ergebnis an Claude Code, das die Probleme erklärt.

`scintilla-doctor --app` zeigt nach den Prüfungen die Update-Übersicht von `scintilla-updates`: `[Scintilla]` (neue Commits auf GitHub), `[Important]` (Kernel, Nvidia, Firmware: Neustart; Plasma: ab- und anmelden; systemd, glibc, mesa: Neustart empfohlen), `[AUR]`, `[Firmware]` (aus `fwupdmgr`, falls installiert; nur angezeigt) und `[Packages]` (der Rest, eingeklappt). `Install updates now? [a/y/N/l]`: `y` installiert die Pakete (`sudo pacman -Syu`, `paru -Sua`), `a` zusätzlich eine neue Scintilla-Version (`git pull --ff-only`, bei Erfolg `bash install.sh`), `l` zeigt erst die übrigen Paketnamen. Danach fragt sie `Clean up now? [y/N]` und räumt mit `y` auf (`sudo paccache -rk2`, `sudo pacman -Rns <verwaiste>` mit pacmans eigener Rückfrage, `sudo journalctl --vacuum-time=2weeks`, Löschen der genannten Cache-Ordner). Wurde etwas installiert, prüft sie Nvidia, DKMS und Neustart noch einmal. Bei Warnungen oder Fehlern bietet sie an, Claude zu fragen.

`scintilla-install` startet `bash install.sh` aus dem Repo-Ordner. Gibt es auf GitHub neue Commits, fragt sie vorher, ob sie geholt werden sollen (`git pull --ff-only`; verworfen wird nie etwas). Bereiche gehen als Argumente: `scintilla-install apps`.

`scintilla-power` schaltet den Leistungsmodus um und startet einmalig Windows. Scintilla Orbit ruft ihn über `pkexec` auf; die polkit-Aktion `org.scintilla.power` (`/usr/share/polkit-1/actions/org.scintilla.power.policy`) erlaubt das dem angemeldeten lokalen Benutzer ohne Passwort. Er nimmt nur diese Unterbefehle an:

- `status` (ohne root): `key=value`-Zeilen mit Modus, Profil von power-profiles-daemon, EPP, Scheduler samt Flags und Stromspar-Zustand der Nvidia-Karte.
- `set power-saver|balanced|performance`: setzt das Profil (`powerprofilesctl set`) und die passende EPP (`power`, `balance_performance`, `performance`) und nimmt einen aktiven Gaming-Modus zurück.
- `set gaming`: Profil `performance` (gehalten von der Laufzeit-Unit `scintilla-power-gaming.service`, gemerkt bleibt `balanced`), EPP `performance`, `scx_lavd --performance` (Laufzeit-Drop-in unter `/run/systemd/system/scx.service.d`), `kernel.split_lock_mitigate=0`, `vm.max_map_count=2147483642`, `vm.swappiness=10`, THP `madvise` und die Nvidia-Karte dauerhaft wach (`power/control=on`). Die alten Werte liegen in `/run/scintilla-power` und kommen beim nächsten Moduswechsel zurück. In `/etc` steht nichts: Nach einem Neustart ist alles weg und der Laptop wieder auf `balanced`.
- `reboot-windows`: sucht in `efibootmgr` den Eintrag „Windows Boot Manager“, setzt ihn nur für den nächsten Start (`--bootnext`) und startet neu. GRUB und die Boot-Reihenfolge bleiben unverändert; ohne den Eintrag gibt es eine Fehlermeldung und keinen Neustart.

Wieder entfernen: `sudo rm /usr/local/bin/scintilla-power /usr/share/polkit-1/actions/org.scintilla.power.policy`, `sudo rm /usr/local/bin/scintilla-{doctor,updates,install,orbit}`, dann `rm -r ~/.local/share/scintilla-orbit ~/.local/bin/scintilla-orbit ~/.local/share/applications/scintilla-orbit.desktop ~/.local/share/icons/hicolor/scalable/apps/scintilla-orbit.svg`

## Schnappschüsse

`bash install.sh snapshots` richtet Snapper für `/` ein (nicht für `/home`): Pakete `snapper`, `snap-pac`, `grub-btrfs` und `inotify-tools`. Die Einstellungen stehen oben in `steps/08-snapshots.sh`.

- **Ablage**: eigenes Subvolume `@snapshots` auf der obersten Ebene, eingehängt unter `/.snapshots` (eigene Zeile in `/etc/fstab`). Liegt unter `/.snapshots` schon etwas anderes, ändert das Skript nichts und meldet das.
- **Wann**: vor und nach jedem pacman-Lauf (`snap-pac`), einmal täglich (drei Tage bleiben), vor jedem Lauf von `install.sh` (höchstens einer pro Stunde) und von Hand (Scintilla Orbit oder `scintilla-snapshot create`). Von den pacman- und `install.sh`-Schnappschüssen bleiben die 10 neuesten, von den wichtigen (Kernel-Updates, von Hand) die 5 neuesten. „Scintilla baseline“ vom ersten Lauf bleibt, bis man ihn löscht (`sudo snapper -c root delete <Nummer>`).
- **Starten**: `grub-btrfsd` hält das GRUB-Untermenü „Arch Linux snapshots“ aktuell. Ein so gestarteter Schnappschuss ist nur lesbar, Änderungen landen im Arbeitsspeicher (initramfs-Hook `grub-btrfs-overlayfs`) und sind nach dem Neustart weg.
- **Befehl** `scintilla-snapshot`: ohne Argument die Liste, `create [Beschreibung]` legt einen an, `restore <Nummer>` spielt einen zurück.

`scintilla-snapshot restore <Nummer>` zeigt zuerst, was passiert, und fragt nach. Dann benennt es das Subvolume `@` in `@old-<Datum>` um und legt eine beschreibbare Kopie des Schnappschusses als neues `@` an; nach dem Neustart läuft das System in diesem Stand. Das geht auch aus einem im GRUB-Menü gestarteten Schnappschuss. Gelöscht wird nichts: `@old-<Datum>` bleibt, bis man es mit dem angezeigten Befehl selbst entfernt. `snapper rollback` passt hier nicht, weil GRUB fest `rootflags=subvol=@` startet.

Wieder entfernen: siehe oben in `steps/08-snapshots.sh`, dann `sudo rm /usr/local/bin/scintilla-snapshot`

## Theme: der Scintilla-Look

`bash install.sh theme` richtet den Look für KDE Plasma ein. Die Palette steht oben in `steps/07-theme.sh`.

- **Farben**: Farbschema „Scintilla“ in `~/.local/share/color-schemes`, ausgewählt mit `plasma-apply-colorscheme`; Auswahl, Hover und Fokus im vollen Orange. Die Akzentfarbe wird ausdrücklich auf das Orange gesetzt, die Breeze-Icons bleiben, ihre Ordner werden damit orange.
- **Schriften**: Nunito für die Oberfläche, JetBrains Mono als Festbreitenschrift (`ttf-nunito`, `ttf-jetbrains-mono`).
- **Mauszeiger**: Zeiger-Theme „Scintilla“ (dunkel mit orangem Rand, gezeichnet von `tools/make-cursors.py`) in `~/.icons/Scintilla` (Plasma unter Wayland sucht Mauszeiger nicht in `~/.local/share/icons`).
- **Konsole**: Farbschema und Profil „Scintilla“ in `~/.local/share/konsole`. Standardprofil wird es nur, wenn noch kein anderes gewählt ist.
- **App-Icons**: eigene Icons für Dolphin, Konsole, Systemeinstellungen und Systemmonitor (`assets/icons/apps/`). Dafür liegt je eine Kopie des Starters mit `Icon=scintilla-…` in `~/.local/share/applications`.
- **Leiste**: Der Startknopf bekommt den Scintilla-Funken; Claude, Konsole, Steam und Discord werden angeheftet, falls sie fehlen. Die Leiste wird nie neu aufgebaut, vorhandene Pins bleiben, wo sie sind.
- **Terminal**: oranger Prompt als markierter Block in `~/.bashrc`; `fastfetch` begrüßt in jedem neuen Terminal mit Logo und Systemdaten (`~/.config/fastfetch`).

- **Anmeldebildschirm** (Plasma Login Manager): Farbschema und Mauszeiger werden zusätzlich nach `/usr/share/color-schemes` und `/usr/share/icons` kopiert (mit sudo), denn nur von dort übernimmt der Anmeldebildschirm sie. Übernehmen muss man sie selbst: Systemeinstellungen → Anmeldebildschirm → „Plasma-Einstellungen anwenden …“ (Farben, Mauszeiger, Schriften).

Farbschema, Mauszeiger und Leiste brauchen eine laufende Plasma-Sitzung, sonst überspringt das Skript sie. Fenster-Effekte fasst es nicht an.

`bash install.sh reset-theme` stellt Breeze Dunkel, den Breeze-Mauszeiger und Plasmas Standardschriften wieder her und entfernt die Starter-Kopien, den Prompt-Block, die fastfetch-Dateien und die globalen Kopien von Farbschema und Mauszeiger, jeweils nur, wenn sie von Scintilla OS stammen. Pakete, Pins und die abgelegten Theme-Dateien bleiben; den Desktop-Hintergrund fasst Scintilla nie an. Den Anmeldebildschirm setzt man unter Systemeinstellungen → Anmeldebildschirm → „Auf Standardeinstellungen zurücksetzen“ zurück.

## Proton-GE

`scintilla-proton` (Vorlage in `bin/`, installiert vom Bereich `gaming` nach `/usr/local/bin`) holt Proton-GE von GloriousEggroll aus GitHub, ohne sudo:

- `status`: `key=value`-Zeilen: `installed=` (GE-Proton-Ordner in `compatibilitytools.d` des Steam-Ordners, meist `~/.local/share/Steam`), `latest=` (neueste Version laut GitHub, ohne Netz leer) und `steam_running=yes|no`.
- `install`: lädt die neueste Version samt `.sha512sum`, prüft die Prüfsumme (bei Abweichung wird der Download gelöscht und nichts installiert) und entpackt sie nach `compatibilitytools.d`, nur wenn sie fehlt. Von den GE-Proton-Ordnern bleiben die neuesten zwei, ältere werden gelöscht; andere Werkzeuge dort bleiben unangetastet.

Danach Steam neu starten und im Spiel unter Eigenschaften → Kompatibilität „GE-Proton…“ wählen. Neue Versionen: `scintilla-proton install` erneut ausführen.

Wieder entfernen: `sudo rm /usr/local/bin/scintilla-proton`, dann `rm -r ~/.local/share/Steam/compatibilitytools.d/GE-Proton*`

## Stand des Umbaus

Bekannte Fehler:

- Die Tastenkürzel Super+C (Claude) und Super+Shift+C (Claude Code) funktionieren noch nicht.
- Der Dolphin-Eintrag „Claude Code im Terminal“ funktioniert noch nicht.

## Aufbau

`install.sh` steuert den Ablauf, `lib/common.sh` enthält gemeinsame Hilfsfunktionen, `steps/` die einzelnen Bereiche, `bin/` die Scintilla-Befehle, `orbit/` die App Scintilla Orbit (PySide6 und QML). `assets/` und `tools/` enthalten Logo, Icons, Mauszeiger, die fastfetch-Vorlage und die Werkzeuge, mit denen Icons und Mauszeiger erzeugt wurden.

Tests: `bash tests/run.sh` prüft ohne Systemänderung die Ausgabe-Helfer, die Paketinstallation (mit Attrappen für `pacman` und `sudo`), das Lesen und Entfernen markierter Blöcke, die Claude-Notizen und den Abmelde-Hinweis des Bereichs `claude`, die Helfer des Bereichs `system` (Konfigurationswerte, Hardware-Erkennung, `pacman.conf`, fstab, Firewall, zram und Spiegelserver mit Attrappen für `ufw`, `systemctl` und `findmnt`), den Bereich `debloat` (mit einer `pacman`-Attrappe), die Nvidia-Starter des Bereichs `gaming`, den Bereich `theme` samt globalen Dateien für den Anmeldebildschirm (mit Attrappen für `kreadconfig6`, `kwriteconfig6`, `plasma-apply-*`, `qdbus6` und `fc-list`), `scintilla-proton` und dessen Schritt im Bereich `gaming` (mit Attrappen für `curl`, `sha512sum`, `tar` und `pgrep`, ohne Netz), den Bereich `snapshots` und `scintilla-snapshot` (mit Attrappen für `snapper`, `btrfs`, `mount`, `findmnt`, `mkinitcpio` und `systemctl`), `scintilla-power` (mit Attrappen für `powerprofilesctl`, `efibootmgr`, `systemctl` und `systemd-run` und einem eigenen Ordner für `/sys`, `/proc` und `/run`) sowie `scintilla-updates`, `scintilla-doctor` und `scintilla-install` (mit Attrappen für alle Systemwerkzeuge, Daten aus `tests/fixtures/`) und Scintilla Orbit im Bereich `apps` (alte App-Einträge entfernen, `orbit/install.sh` ausführen). Orbit selbst: `cd orbit && python3 -m unittest discover tests`.
