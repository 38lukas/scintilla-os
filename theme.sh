#!/usr/bin/env bash
# Scintilla OS Theme-Prototyp: warmes Fast-Schwarz mit Claude-Orange.
# Palette unten anpassen und `bash theme.sh` erneut starten. Desktop, Dock und Terminal ändern sich sofort,
# GTK4-Apps (Dateien, Einstellungen) übernehmen das CSS nach dem Neuöffnen.
# `bash theme.sh reset` stellt Ubuntus Standard wieder her.

# Abbrechen bei Fehlern (-e), unbekannten Variablen (-u) und Fehlern in Pipes (pipefail).
set -euo pipefail

# ── Palette ──────────────────────────────────────────────────────────────────
# Dieselben Farben wie die Claude-Orange-Themes für VS Code und Windows Terminal.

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

# ── Interne Namen und Pfade ──────────────────────────────────────────────────

# gsettings-Schemas: die "Schubladen", in denen GNOME seine Einstellungen ablegt.
readonly IFACE=org.gnome.desktop.interface
readonly DESKTOP_BG=org.gnome.desktop.background
readonly DOCK=org.gnome.shell.extensions.dash-to-dock
readonly DESKTOP_ICONS=org.gnome.shell.extensions.ding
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

# Statusmeldung in Magenta.
log() { printf '\033[1;35m[scin]\033[0m %s\n' "$*"; }
# Wahr, wenn es das gsettings-Schema auf diesem System gibt.
has_schema() { gsettings list-schemas | grep -qx "$1"; }
# Wahr, wenn die gtk.css von diesem Skript stammt.
css_is_ours() { [[ -f "$GTK4_CSS" && "$(head -n 1 "$GTK4_CSS")" == "$CSS_MARKER" ]]; }

# Gibt den Einstellungspfad von Ptyxis' Standardprofil aus; nichts, wenn Ptyxis oder das Profil fehlt.
ptyxis_profile() {
  local uuid
  has_schema "$PTYXIS" || return 0
  uuid=$(gsettings get "$PTYXIS" default-profile-uuid | tr -d "'")
  if [[ -n "$uuid" ]]; then printf '%s' "$PTYXIS.Profile:/org/gnome/Ptyxis/Profiles/$uuid/"; fi
}

# ── Zurücksetzen (`bash theme.sh reset`) ─────────────────────────────────────

reset_theme() {
  # Jede geänderte Einstellung zurück auf Ubuntus Standardwert.
  local key
  for key in color-scheme accent-color gtk-theme clock-show-weekday show-battery-percentage; do gsettings reset "$IFACE" "$key"; done
  for key in picture-options color-shading-type primary-color; do gsettings reset "$DESKTOP_BG" "$key"; done
  if has_schema "$DOCK"; then
    for key in custom-background-color background-color transparency-mode background-opacity \
      dock-position dash-max-icon-size extend-height show-trash show-mounts; do
      gsettings reset "$DOCK" "$key"
    done
  fi
  if has_schema "$DESKTOP_ICONS"; then gsettings reset "$DESKTOP_ICONS" show-home; fi
  # Die gtk.css nur löschen, wenn sie von uns stammt.
  if css_is_ours; then rm "$GTK4_CSS"; fi
  # Terminal-Palette abwählen und Datei löschen.
  local profile
  profile=$(ptyxis_profile)
  if [[ -n "$profile" ]]; then gsettings reset "$profile" palette; fi
  rm -f "$PALETTE_FILE"
  # Prompt-Block aus .bashrc entfernen.
  if [[ -f "$BASHRC" ]]; then remove_prompt_block; fi
  log "Theme reset to Ubuntu defaults. Reopen apps and terminals to see it."
}

# ── Schritt 1: Farben für Desktop und Dock ───────────────────────────────────

apply_settings() {
  # Dunkles Design und oranger Akzent.
  gsettings set "$IFACE" color-scheme prefer-dark
  gsettings set "$IFACE" accent-color "$SHELL_ACCENT"
  # Ältere GTK3-Apps ignorieren color-scheme und werden nur mit dem dunklen Yaru-Theme dunkel.
  if [[ -d /usr/share/themes/Yaru-dark ]]; then
    gsettings set "$IFACE" gtk-theme Yaru-dark
  fi
  # Kein Hintergrundbild, stattdessen eine einfarbige Fläche.
  gsettings set "$DESKTOP_BG" picture-options none
  gsettings set "$DESKTOP_BG" color-shading-type solid
  gsettings set "$DESKTOP_BG" primary-color "$BASE"
  # Ubuntus Dock ist ein eingebautes dash-to-dock; auf Systemen ohne Dock überspringen.
  if has_schema "$DOCK"; then
    gsettings set "$DOCK" custom-background-color true
    gsettings set "$DOCK" background-color "$BASE"
    gsettings set "$DOCK" transparency-mode FIXED
    gsettings set "$DOCK" background-opacity 1.0
  fi
}

# ── Schritt 2: Layout von Leiste, Dock und Desktop ───────────────────────────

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

# ── Schritt 3: Farben für GTK4-Apps ──────────────────────────────────────────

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

# ── Schritt 4: Terminal-Palette ──────────────────────────────────────────────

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
    log "Terminal skipped: open Ptyxis (Terminal) once, then run theme.sh again"
    return
  fi
  # Palettendatei schreiben (hell und dunkel mit denselben Farben) und im Profil auswählen.
  mkdir -p "${PALETTE_FILE%/*}"
  { printf '[Palette]\nName=Scintilla\n\n[Light]\n'; palette_colors; printf '\n[Dark]\n'; palette_colors; } >"$PALETTE_FILE"
  gsettings set "$profile" palette scintilla
}

# ── Schritt 5: Prompt ────────────────────────────────────────────────────────

# Wandelt eine Hex-Farbe in RGB-Zahlen um: '#D97757' -> '217;119;87'
rgb() { printf '%d;%d;%d' "0x${1:1:2}" "0x${1:3:2}" "0x${1:5:2}"; }
# Löscht unseren Block (zwischen den Markierungen) aus .bashrc.
remove_prompt_block() { sed -i "/^$PROMPT_BEGIN\$/,/^$PROMPT_END\$/d" "$BASHRC"; }

# Oranger user@host, blauer Pfad. Echtfarben-Codes, damit der Prompt in jeder Terminal-Palette gleich aussieht.
apply_prompt() {
  touch "$BASHRC"
  # Alten Block zuerst entfernen, damit er nie doppelt in .bashrc steht.
  remove_prompt_block
  local line
  line='PS1='"'"'\[\e]0;\u@\h: \w\a\]\[\e[1;38;2;'"$(rgb "$ORANGE")"'m\]\u@\h\[\e[0m\]:\[\e[38;2;'"$(rgb "$BLUE")"'m\]\w\[\e[0m\]\$ '"'"
  printf '%s\n%s\n%s\n' "$PROMPT_BEGIN" "$line" "$PROMPT_END" >>"$BASHRC"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

# Mit `reset` nur zurücksetzen und beenden.
if [[ "${1:-}" == reset ]]; then
  reset_theme
  exit 0
fi

apply_settings
apply_layout
write_gtk4_css
apply_terminal_palette
apply_prompt
log "Theme applied: background $BG, accent $ORANGE. Reopen apps and terminals to see everything."
