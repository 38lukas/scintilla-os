# Scintilla OS, Schritt 9: Theme anwenden (Bereich "theme").
# Look: warmes Fast-Schwarz mit Claude-Orange. Palette unten anpassen und `bash install.sh theme` erneut starten.
# Desktop, Dock und Terminal ändern sich sofort, GTK4-Apps (Dateien, Einstellungen) nach dem Neuöffnen,
# neue Erweiterungen (Taskleiste, Glas-Effekt) nach dem Ab- und wieder Anmelden. `bash install.sh reset-theme` stellt Ubuntus Standard wieder her.
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh theme" >&2; exit 1; }

# ── Pakete ───────────────────────────────────────────────────────────────────

# Pakete für den Look: Papirus-Icons (Variante siehe ICON_THEME) und die Schriften (siehe UI_FONT, MONO_FONT).
# Rückgängig: sudo apt remove papirus-icon-theme fonts-nunito fonts-jetbrains-mono
# fastfetch zeigt beim Öffnen des Terminals das Scintilla-Logo und die Systemdaten.
readonly THEME_PACKAGES=(papirus-icon-theme fonts-nunito fonts-jetbrains-mono fastfetch)

# ── Palette ──────────────────────────────────────────────────────────────────
# Dieselben Farben wie die Claude-Orange-Themes für VS Code und Windows Terminal.
# Kopien der Farben, bei Änderungen mitziehen: lib/common.sh (Konsolenfarben), bin/scintilla-updates, bin/scintilla-doctor,
# FOLDER_RECOLOR in steps/09-icons.sh, tools/make-icons.py, tools/make-cursors.py, tools/unify-app-icons.py.

readonly BASE='#121110'          # tiefste Ebene: Desktop, Dock, Kopfleisten, Seitenleisten
readonly BG='#171615'            # Fenster und Terminal
readonly SURFACE='#1E1C1B'       # Karten, Popover, Menüs, Eingabefelder
readonly OVERLAY='#33302D'       # Rahmen; Terminal-Schwarz
readonly FG='#E6E1D8'            # Text
readonly FG_MUTED='#B5ADA3'      # Nebentext; Terminal-Weiß
readonly FG_DIM='#6B6560'        # Kommentare, Hinweise; helles Terminal-Schwarz
readonly ORANGE='#D97757'        # Akzent (Claude-Orange)
readonly ORANGE_BRIGHT='#E58A6C' # Akzent als Text, Hover
# Terminalfarben, normal und hell.
readonly RED='#E06C75' GREEN='#A9BC85' YELLOW='#E8B86D' BLUE='#7FA3C8' MAGENTA='#C3A6E8' CYAN='#7FB8B0'
readonly RED_BRIGHT='#EB8C93' GREEN_BRIGHT='#BFD19C' YELLOW_BRIGHT='#F0CC8E' BLUE_BRIGHT='#9DBBD6'
readonly MAGENTA_BRIGHT='#D4BDF0' CYAN_BRIGHT='#9DCFC8' WHITE_BRIGHT='#F0EBE3'
# Die GNOME Shell (obere Leiste, Schnelleinstellungen) kennt nur feste Akzente:
# blue teal green yellow orange red pink purple slate
readonly SHELL_ACCENT=orange

# ── Layout ───────────────────────────────────────────────────────────────────

readonly DOCK_POSITION=BOTTOM # BOTTOM LEFT RIGHT
readonly DOCK_ICON_SIZE=32    # Pixel, 16-64 (Ubuntu-Standard 48)
readonly DOCK_FULL_WIDTH=false # true: Leiste über die ganze Kante; false: schwebend und mittig

# ── Icons, Schriften und Erweiterungen ───────────────────────────────────────

# Icon-Theme aus dem Paket papirus-icon-theme (installiert install.sh, Bereich "theme").
readonly ICON_THEME=Papirus-Dark
# Schriften: Nunito (rund und weich) für Oberfläche und Dokumente, JetBrains Mono für Terminal und Code.
# Form: "Name Größe", so wie GNOME sie speichert.
readonly UI_FONT='Nunito 11'
readonly MONO_FONT='JetBrains Mono 11'
# Mauszeiger: dunkel mit orangem Rand. Die fertigen Dateien liegen im Repo (gezeichnet von tools/make-cursors.py)
# und werden in den Icon-Ordner des Benutzers kopiert. Der Ordnername ist zugleich der Name des Themes.
readonly CURSOR_THEME=Scintilla
readonly CURSOR_SRC="$SCRIPT_DIR/assets/cursors/$CURSOR_THEME"
readonly CURSOR_DIR="$HOME/.local/share/icons/$CURSOR_THEME"
# GNOME-Erweiterungen von extensions.gnome.org, nur für diesen Benutzer:
#   Simple Taskbar ersetzt Ubuntus Dock: https://extensions.gnome.org/extension/10448/simple-taskbar/
#   Blur My Shell macht Leiste, Übersicht und Taskleiste milchglasartig: https://extensions.gnome.org/extension/3193/blur-my-shell/
#   Rounded Window Corners Reborn rundet die Fensterecken: https://extensions.gnome.org/extension/7048/rounded-window-corners-reborn/
readonly EXTENSIONS=(
  simple-taskbar@sultech blur-my-shell@aunetx rounded-window-corners@fxgn
)
# fastfetch: Vorlagen aus dem Repo und ihr Ziel. Die erste Zeile der config.jsonc markiert sie als unsere.
readonly FASTFETCH_SRC="$SCRIPT_DIR/assets/fastfetch"
readonly FASTFETCH_DIR="$HOME/.config/fastfetch"
readonly FASTFETCH_MARKER='// managed by scintilla-os'
readonly UBUNTU_DOCK_EXT=ubuntu-dock@ubuntu.com

# ── Interne Namen und Pfade ──────────────────────────────────────────────────
# Die Markierungen enthalten noch den alten Namen theme.sh. Nicht ändern: daran erkennt das Skript
# die gtk.css und den Prompt-Block, die frühere Läufe schon angelegt haben.

# gsettings-Schemas: die "Schubladen", in denen GNOME seine Einstellungen ablegt.
readonly IFACE=org.gnome.desktop.interface
readonly DOCK=org.gnome.shell.extensions.dash-to-dock
readonly DESKTOP_ICONS=org.gnome.shell.extensions.ding
# Hier merkt sich GNOME, welche Erweiterungen an- und abgeschaltet sind.
readonly SHELL_SCHEMA=org.gnome.shell
# Ordner für Erweiterungen, die nur für diesen Benutzer installiert sind.
readonly USER_EXT_DIR="$HOME/.local/share/gnome-shell/extensions"
# CSS-Datei für GTK4-Apps; die erste Zeile markiert sie als unsere.
readonly GTK4_CSS="$HOME/.config/gtk-4.0/gtk.css"
readonly CSS_MARKER='/* managed by scintilla-os theme.sh */'
# Ptyxis, Ubuntus Terminal: eigene Paletten liegen unter <data dir>/org.gnome.Ptyxis/palettes/<id>.palette
readonly PTYXIS=org.gnome.Ptyxis
readonly PALETTE_FILE="$HOME/.local/share/org.gnome.Ptyxis/palettes/scintilla.palette"
# Der Prompt steht in .bashrc zwischen diesen zwei Markierungen.
readonly BASHRC="$HOME/.bashrc"
readonly PROMPT_BEGIN='# >>> scintilla-os theme.sh prompt >>>'
readonly PROMPT_END='# <<< scintilla-os theme.sh prompt <<<'

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Wahr, wenn es das gsettings-Schema auf diesem System gibt.
# grep ohne -q: Mit -q hört grep beim ersten Treffer auf zu lesen, gsettings bekommt dann einen
# Schreibfehler, und wegen pipefail gilt die ganze Prüfung als fehlgeschlagen.
has_schema() { gsettings list-schemas | grep -x "$1" >/dev/null; }
# Wahr, wenn die Schriftfamilie installiert ist (fc-list kennt alle Schriften des Systems
# und gibt bei einem Namen als Muster nur passende Schriften aus).
font_exists() { [[ -n $(fc-list "$1" family) ]]; }
# Wahr, wenn die fastfetch-Konfiguration von diesem Skript stammt.
fastfetch_is_ours() { [[ -f "$FASTFETCH_DIR/config.jsonc" && "$(head -n 1 "$FASTFETCH_DIR/config.jsonc")" == "$FASTFETCH_MARKER" ]]; }
# Wahr, wenn die gtk.css von diesem Skript stammt.
css_is_ours() { [[ -f "$GTK4_CSS" && "$(head -n 1 "$GTK4_CSS")" == "$CSS_MARKER" ]]; }

# Gibt den Einstellungspfad von Ptyxis' Standardprofil aus; nichts, wenn Ptyxis oder das Profil fehlt.
ptyxis_profile() {
  local uuid
  has_schema "$PTYXIS" || return 0
  uuid=$(gsettings get "$PTYXIS" default-profile-uuid | tr -d "'")
  if [[ -n "$uuid" ]]; then printf '%s' "$PTYXIS.Profile:/org/gnome/Ptyxis/Profiles/$uuid/"; fi
}

# ── Zurücksetzen (`bash install.sh reset-theme`) ─────────────────────────────

reset_theme() {
  # Jede geänderte Einstellung zurück auf Ubuntus Standardwert.
  local key
  for key in color-scheme accent-color gtk-theme icon-theme cursor-theme font-name document-font-name monospace-font-name clock-show-weekday show-battery-percentage; do gsettings reset "$IFACE" "$key"; done
  rm -rf "${CURSOR_DIR:?}"
  if has_schema "$DOCK"; then
    for key in custom-background-color background-color transparency-mode background-opacity \
      dock-position dash-max-icon-size extend-height show-trash show-mounts; do
      gsettings reset "$DOCK" "$key"
    done
  fi
  if has_schema "$DESKTOP_ICONS"; then gsettings reset "$DESKTOP_ICONS" show-home; fi
  # Unsere Erweiterungen abschalten und löschen, Ubuntus Dock wieder einschalten.
  local ext
  for ext in "${EXTENSIONS[@]}"; do
    list_remove "$SHELL_SCHEMA" enabled-extensions "$ext"
    rm -rf "${USER_EXT_DIR:?}/$ext"
  done
  list_remove "$SHELL_SCHEMA" disabled-extensions "$UBUNTU_DOCK_EXT"
  # Die gtk.css nur löschen, wenn sie von uns stammt.
  if css_is_ours; then rm "$GTK4_CSS"; fi
  # Terminal-Palette abwählen und Datei löschen.
  local profile
  profile=$(ptyxis_profile)
  if [[ -n "$profile" ]]; then gsettings reset "$profile" palette; fi
  rm -f "$PALETTE_FILE"
  # Prompt-Block aus .bashrc entfernen.
  if [[ -f "$BASHRC" ]]; then remove_prompt_block || true; fi
  # Unsere fastfetch-Dateien löschen, fremde bleiben.
  if fastfetch_is_ours; then rm -f "$FASTFETCH_DIR/config.jsonc" "$FASTFETCH_DIR/scintilla-logo.txt"; fi
  log "Theme reset to Ubuntu defaults. Reopen apps and terminals to see it."
}

# ── Schritt 9.0: Pakete installieren ─────────────────────────────────────────

# Installiert die fehlenden Theme-Pakete über apt.
install_theme_packages() { install_packages "${THEME_PACKAGES[@]}"; }

# ── Schritt 9.1: Farben für Desktop und Dock ─────────────────────────────────

apply_settings() {
  # Dunkles Design und oranger Akzent.
  gsettings set "$IFACE" color-scheme prefer-dark
  gsettings set "$IFACE" accent-color "$SHELL_ACCENT"
  # Ältere GTK3-Apps ignorieren color-scheme und werden nur mit dem dunklen Yaru-Theme dunkel.
  if [[ -d /usr/share/themes/Yaru-dark ]]; then
    gsettings set "$IFACE" gtk-theme Yaru-dark
  fi
  # Papirus-Icons, falls das Paket installiert ist (sonst bleiben Ubuntus Yaru-Icons).
  if [[ -d "/usr/share/icons/$ICON_THEME" ]]; then
    gsettings set "$IFACE" icon-theme "$ICON_THEME"
  else
    log "Icon theme $ICON_THEME not installed, run 'bash install.sh theme' first"
  fi
  # Schriften nur setzen, wenn sie installiert sind; sonst würde GNOME auf eine Ersatzschrift ausweichen.
  # Das Terminal (Ptyxis) nimmt standardmäßig die Monospace-Schrift des Systems.
  if font_exists "${UI_FONT% *}"; then
    gsettings set "$IFACE" font-name "$UI_FONT"
    gsettings set "$IFACE" document-font-name "$UI_FONT"
  else
    log "Font ${UI_FONT% *} not installed, keeping the current UI font"
  fi
  if font_exists "${MONO_FONT% *}"; then
    gsettings set "$IFACE" monospace-font-name "$MONO_FONT"
  else
    log "Font ${MONO_FONT% *} not installed, keeping the current monospace font"
  fi
  # Das Hintergrundbild fasst das Theme nicht an: Das wählt jeder selbst in den Einstellungen.
  # Ubuntus Dock ist ein eingebautes dash-to-dock; auf Systemen ohne Dock überspringen.
  if has_schema "$DOCK"; then
    gsettings set "$DOCK" custom-background-color true
    gsettings set "$DOCK" background-color "$BASE"
    gsettings set "$DOCK" transparency-mode FIXED
    gsettings set "$DOCK" background-opacity 1.0
  fi
}

# ── Schritt 9.2: Layout von Leiste, Dock und Desktop ─────────────────────────

apply_layout() {
  # Wochentag und Akkustand in der oberen Leiste zeigen.
  gsettings set "$IFACE" clock-show-weekday true
  gsettings set "$IFACE" show-battery-percentage true
  # Dock: Position und Größe setzen, Papierkorb und Laufwerke ausblenden.
  if has_schema "$DOCK"; then
    gsettings set "$DOCK" dock-position "$DOCK_POSITION"
    gsettings set "$DOCK" dash-max-icon-size "$DOCK_ICON_SIZE"
    gsettings set "$DOCK" extend-height "$DOCK_FULL_WIDTH"
    gsettings set "$DOCK" show-trash false
    gsettings set "$DOCK" show-mounts false
  fi
  # Ubuntus Desktop-Icons-Erweiterung legt einen Home-Ordner auf den Desktop; der Desktop bleibt leer.
  if has_schema "$DESKTOP_ICONS"; then
    gsettings set "$DESKTOP_ICONS" show-home false
  else
    log "Desktop icons extension not found, skipping the Home icon"
  fi
}

# ── Schritt 9.3: Farben für GTK4-Apps ────────────────────────────────────────

write_gtk4_css() {
  mkdir -p "${GTK4_CSS%/*}"
  # Eine fremde gtk.css nie überschreiben: als Sicherung behalten.
  if [[ -f "$GTK4_CSS" ]] && ! css_is_ours; then
    mv "$GTK4_CSS" "$GTK4_CSS.bak"
    log "Kept your previous gtk.css as $GTK4_CSS.bak"
  fi
  # Farbvariablen von libadwaita (1.6+), siehe https://gnome.pages.gitlab.gnome.org/libadwaita/doc/main/css-variables.html
  cat >"$GTK4_CSS" <<EOF
$CSS_MARKER
:root {
  --accent-bg-color: $ORANGE;
  --accent-fg-color: $BASE;
  --accent-color: $ORANGE_BRIGHT;
  --destructive-bg-color: $RED;
  --destructive-fg-color: $BASE;
  --destructive-color: $RED_BRIGHT;
  --success-bg-color: $GREEN;
  --success-fg-color: $BASE;
  --success-color: $GREEN;
  --warning-bg-color: $YELLOW;
  --warning-fg-color: $BASE;
  --warning-color: $YELLOW;
  --error-bg-color: $RED;
  --error-fg-color: $BASE;
  --error-color: $RED_BRIGHT;
  --window-bg-color: $BG;
  --window-fg-color: $FG;
  --view-bg-color: $BG;
  --view-fg-color: $FG;
  --headerbar-bg-color: $BASE;
  --headerbar-fg-color: $FG;
  --sidebar-bg-color: $BASE;
  --sidebar-fg-color: $FG;
  --secondary-sidebar-bg-color: $BASE;
  --card-bg-color: $SURFACE;
  --card-fg-color: $FG;
  --dialog-bg-color: $SURFACE;
  --dialog-fg-color: $FG;
  --popover-bg-color: $SURFACE;
  --popover-fg-color: $FG;
}
EOF
}

# ── Schritt 9.4: Terminal-Palette ────────────────────────────────────────────

# Die 16 Terminalfarben. ANSI-Farben behalten ihre übliche Bedeutung
# (Rot = Fehler, Grün = hinzugefügt); Orange markiert sudo-Sitzungen.
palette_colors() {
  cat <<EOF
Foreground=$FG
Background=$BG
Color0=$OVERLAY
Color1=$RED
Color2=$GREEN
Color3=$YELLOW
Color4=$BLUE
Color5=$MAGENTA
Color6=$CYAN
Color7=$FG_MUTED
Color8=$FG_DIM
Color9=$RED_BRIGHT
Color10=$GREEN_BRIGHT
Color11=$YELLOW_BRIGHT
Color12=$BLUE_BRIGHT
Color13=$MAGENTA_BRIGHT
Color14=$CYAN_BRIGHT
Color15=$WHITE_BRIGHT
CursorBackground=$ORANGE
CursorForeground=$BASE
BellForeground=$BASE
BellBackground=$YELLOW
RemoteForeground=$BASE
RemoteBackground=$CYAN
SuperuserForeground=$BASE
SuperuserBackground=$ORANGE
EOF
}

apply_terminal_palette() {
  # Ohne Profil gibt es nichts einzustellen (Ptyxis wurde noch nie geöffnet).
  local profile
  profile=$(ptyxis_profile)
  if [[ -z "$profile" ]]; then
    log "Terminal skipped: open Ptyxis (Terminal) once, then run 'bash install.sh theme' again"
    return
  fi
  # Palettendatei schreiben (hell und dunkel mit denselben Farben) und im Profil auswählen.
  mkdir -p "${PALETTE_FILE%/*}"
  { printf '[Palette]\nName=Scintilla\n\n[Light]\n'; palette_colors; printf '\n[Dark]\n'; palette_colors; } >"$PALETTE_FILE"
  gsettings set "$profile" palette scintilla
}

# ── Schritt 9.5: Prompt ──────────────────────────────────────────────────────

# Wandelt eine Hex-Farbe in RGB-Zahlen um: '#D97757' -> '217;119;87'
rgb() { printf '%d;%d;%d' "0x${1:1:2}" "0x${1:3:2}" "0x${1:5:2}"; }
# Löscht unseren Block (zwischen den Markierungen) aus .bashrc.
remove_prompt_block() { remove_marked_block "$BASHRC" "$PROMPT_BEGIN" "$PROMPT_END"; }

# Oranger user@host, blauer Pfad. Echtfarben-Codes, damit der Prompt in jeder Terminal-Palette gleich aussieht.
apply_prompt() {
  touch "$BASHRC"
  # Alten Block zuerst entfernen, damit er nie doppelt in .bashrc steht. Ist er beschädigt, nichts schreiben.
  remove_prompt_block || return 0
  local line
  line='PS1='"'"'\[\e]0;\u@\h: \w\a\]\[\e[1;38;2;'"$(rgb "$ORANGE")"'m\]\u@\h\[\e[0m\]:\[\e[38;2;'"$(rgb "$BLUE")"'m\]\w\[\e[0m\]\$ '"'"
  # Begrüßung mit fastfetch, nur in der ersten Shell eines Terminals (nicht in jeder Unter-Shell).
  local greet='if [[ $SHLVL -eq 1 ]] && command -v fastfetch >/dev/null; then fastfetch; fi'
  printf '%s\n%s\n%s\n%s\n' "$PROMPT_BEGIN" "$line" "$greet" "$PROMPT_END" >>"$BASHRC"
}

# Kopiert Logo und Konfiguration für fastfetch. Eine fremde config.jsonc bleibt unangetastet.
apply_fastfetch() {
  if [[ -f "$FASTFETCH_DIR/config.jsonc" ]] && ! fastfetch_is_ours; then
    log "Keeping your fastfetch config: it was not created by Scintilla OS"
    return
  fi
  mkdir -p "$FASTFETCH_DIR"
  cp "$FASTFETCH_SRC/config.jsonc" "$FASTFETCH_DIR/config.jsonc"
  cp "$FASTFETCH_SRC/logo.txt" "$FASTFETCH_DIR/scintilla-logo.txt"
}

# ── Schritt 9.6: Erweiterungen ───────────────────────────────────────────────

# Lädt eine Erweiterung von extensions.gnome.org und installiert sie für diesen Benutzer (ohne sudo).
# Die Seite liefert die Version, die zur installierten GNOME-Version passt (z. B. 50).
install_extension() {
  local uuid=$1 shell_version zip
  shell_version=$(gnome-shell --version | awk '{print int($3)}')
  zip=$(mktemp --suffix=.zip)
  installing "$uuid"
  log "Downloading from extensions.gnome.org for GNOME $shell_version"
  curl -fsSL -o "$zip" \
    "https://extensions.gnome.org/download-extension/$uuid.shell-extension.zip?shell_version=$shell_version"
  gnome-extensions install --force "$zip"
  rm -f "$zip"
}

# Installiert und schaltet die Erweiterungen an. Ubuntus Dock wird abgeschaltet,
# damit es neben Simple Taskbar nicht zwei Leisten gibt.
apply_extensions() {
  local ext
  for ext in "${EXTENSIONS[@]}"; do
    if [[ -d "$USER_EXT_DIR/$ext" ]]; then
      installed "$ext" extension
      continue
    fi
    command -v curl >/dev/null || { log "Extensions skipped: curl is missing, run 'bash install.sh base' first"; return; }
    install_extension "$ext"
  done
  # Über die Listen statt `gnome-extensions enable`: Eine frisch installierte Erweiterung
  # kennt die laufende GNOME Shell erst nach dem nächsten Anmelden.
  gsettings set "$SHELL_SCHEMA" disable-user-extensions false
  for ext in "${EXTENSIONS[@]}"; do
    list_add "$SHELL_SCHEMA" enabled-extensions "$ext"
  done
  list_add "$SHELL_SCHEMA" disabled-extensions "$UBUNTU_DOCK_EXT"
}

# ── Schritt 9.7: Mauszeiger ──────────────────────────────────────────────────

# Kopiert das Zeiger-Theme frisch in den Benutzerordner und wählt es aus.
# -a erhält die Verknüpfungen (viele Zeiger haben mehrere Namen, die auf dieselbe Datei zeigen).
apply_cursor() {
  rm -rf "${CURSOR_DIR:?}"
  mkdir -p "${CURSOR_DIR%/*}"
  cp -a "$CURSOR_SRC" "$CURSOR_DIR"
  gsettings set "$IFACE" cursor-theme "$CURSOR_THEME"
}

# ── Ablauf des Bereichs ──────────────────────────────────────────────────────

apply_theme() {
  install_theme_packages
  apply_settings
  apply_layout
  write_gtk4_css
  apply_terminal_palette
  apply_prompt
  apply_fastfetch
  apply_cursor
  apply_extensions
  applied "Scintilla Theme"
}
