#!/usr/bin/env bash
# Scintilla OS theme prototype: warm near-black with Claude orange.
# Edit the palette below and run `bash theme.sh` again. Desktop, dock and terminal change instantly,
# GTK4 apps (Files, Settings) pick up the CSS when you reopen them.
# `bash theme.sh reset` restores Ubuntu's defaults.
set -euo pipefail

# --- Palette: the same colours as the Claude Orange themes for VS Code and Windows Terminal ---
readonly BASE='#121110'          # deepest layer: desktop, dock, header bars, sidebars
readonly BG='#171615'            # windows and terminal
readonly SURFACE='#1E1C1B'       # cards, popovers, menus, inputs
readonly OVERLAY='#33302D'       # borders; terminal black
readonly FG='#E6E1D8'            # text
readonly FG_MUTED='#B5ADA3'      # secondary text; terminal white
readonly FG_DIM='#6B6560'        # comments, hints; terminal bright black
readonly ORANGE='#D97757'        # accent (Claude orange)
readonly ORANGE_BRIGHT='#E58A6C' # accent as text, hover
readonly RED='#E06C75' GREEN='#A9BC85' YELLOW='#E8B86D' BLUE='#7FA3C8' MAGENTA='#C3A6E8' CYAN='#7FB8B0'
readonly RED_BRIGHT='#EB8C93' GREEN_BRIGHT='#BFD19C' YELLOW_BRIGHT='#F0CC8E' BLUE_BRIGHT='#9DBBD6'
readonly MAGENTA_BRIGHT='#D4BDF0' CYAN_BRIGHT='#9DCFC8' WHITE_BRIGHT='#F0EBE3'
# GNOME Shell (top bar, quick settings) only takes a preset: blue teal green yellow orange red pink purple slate
readonly SHELL_ACCENT=orange

readonly IFACE=org.gnome.desktop.interface
readonly DESKTOP_BG=org.gnome.desktop.background
readonly DOCK=org.gnome.shell.extensions.dash-to-dock
readonly GTK4_CSS="$HOME/.config/gtk-4.0/gtk.css"
readonly CSS_MARKER='/* managed by scintilla-os theme.sh */'
# Ptyxis, Ubuntu's terminal: user palettes are <data dir>/org.gnome.Ptyxis/palettes/<id>.palette
readonly PTYXIS=org.gnome.Ptyxis
readonly PALETTE_FILE="$HOME/.local/share/org.gnome.Ptyxis/palettes/scintilla.palette"
readonly BASHRC="$HOME/.bashrc"
readonly PROMPT_BEGIN='# >>> scintilla-os theme.sh prompt >>>'
readonly PROMPT_END='# <<< scintilla-os theme.sh prompt <<<'

log() { printf '\033[1;35m[scin]\033[0m %s\n' "$*"; }
has_schema() { gsettings list-schemas | grep -qx "$1"; }
css_is_ours() { [[ -f "$GTK4_CSS" && "$(head -n 1 "$GTK4_CSS")" == "$CSS_MARKER" ]]; }

# Prints the settings path of Ptyxis' default profile, nothing if Ptyxis or the profile is missing.
ptyxis_profile() {
  local uuid
  has_schema "$PTYXIS" || return 0
  uuid=$(gsettings get "$PTYXIS" default-profile-uuid | tr -d "'")
  if [[ -n "$uuid" ]]; then printf '%s' "$PTYXIS.Profile:/org/gnome/Ptyxis/Profiles/$uuid/"; fi
}

reset_theme() {
  local key
  for key in color-scheme accent-color gtk-theme; do gsettings reset "$IFACE" "$key"; done
  for key in picture-options color-shading-type primary-color; do gsettings reset "$DESKTOP_BG" "$key"; done
  if has_schema "$DOCK"; then
    for key in custom-background-color background-color transparency-mode background-opacity; do gsettings reset "$DOCK" "$key"; done
  fi
  if css_is_ours; then rm "$GTK4_CSS"; fi
  local profile
  profile=$(ptyxis_profile)
  if [[ -n "$profile" ]]; then gsettings reset "$profile" palette; fi
  rm -f "$PALETTE_FILE"
  if [[ -f "$BASHRC" ]]; then remove_prompt_block; fi
  log "Theme reset to Ubuntu defaults. Reopen apps and terminals to see it."
}

apply_settings() {
  gsettings set "$IFACE" color-scheme prefer-dark
  gsettings set "$IFACE" accent-color "$SHELL_ACCENT"
  # Older GTK3 apps ignore color-scheme and only turn dark with the dark Yaru theme.
  if [[ -d /usr/share/themes/Yaru-dark ]]; then
    gsettings set "$IFACE" gtk-theme Yaru-dark
  fi
  gsettings set "$DESKTOP_BG" picture-options none
  gsettings set "$DESKTOP_BG" color-shading-type solid
  gsettings set "$DESKTOP_BG" primary-color "$BASE"
  # Ubuntu's dock is a built-in dash-to-dock; skip it on systems without one.
  if has_schema "$DOCK"; then
    gsettings set "$DOCK" custom-background-color true
    gsettings set "$DOCK" background-color "$BASE"
    gsettings set "$DOCK" transparency-mode FIXED
    gsettings set "$DOCK" background-opacity 1.0
  fi
}

write_gtk4_css() {
  mkdir -p "${GTK4_CSS%/*}"
  # Never overwrite a gtk.css we did not write: keep it as a backup.
  if [[ -f "$GTK4_CSS" ]] && ! css_is_ours; then
    mv "$GTK4_CSS" "$GTK4_CSS.bak"
    log "Kept your previous gtk.css as $GTK4_CSS.bak"
  fi
  # libadwaita (1.6+) colour variables, see https://gnome.pages.gitlab.gnome.org/libadwaita/doc/main/css-variables.html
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

# ANSI colours keep their usual meaning (red = error, green = added); orange marks sudo sessions.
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
  local profile
  profile=$(ptyxis_profile)
  if [[ -z "$profile" ]]; then
    log "Terminal skipped: open Ptyxis (Terminal) once, then run theme.sh again"
    return
  fi
  mkdir -p "${PALETTE_FILE%/*}"
  { printf '[Palette]\nName=Scintilla\n\n[Light]\n'; palette_colors; printf '\n[Dark]\n'; palette_colors; } >"$PALETTE_FILE"
  gsettings set "$profile" palette scintilla
}

rgb() { printf '%d;%d;%d' "0x${1:1:2}" "0x${1:3:2}" "0x${1:5:2}"; } # '#D97757' -> '217;119;87'
remove_prompt_block() { sed -i "/^$PROMPT_BEGIN\$/,/^$PROMPT_END\$/d" "$BASHRC"; }

# Orange user@host, blue path. True-colour escapes, so the prompt looks the same in any terminal palette.
apply_prompt() {
  touch "$BASHRC"
  remove_prompt_block
  local line
  line='PS1='"'"'\[\e]0;\u@\h: \w\a\]\[\e[1;38;2;'"$(rgb "$ORANGE")"'m\]\u@\h\[\e[0m\]:\[\e[38;2;'"$(rgb "$BLUE")"'m\]\w\[\e[0m\]\$ '"'"
  printf '%s\n%s\n%s\n' "$PROMPT_BEGIN" "$line" "$PROMPT_END" >>"$BASHRC"
}

if [[ "${1:-}" == reset ]]; then
  reset_theme
  exit 0
fi

apply_settings
write_gtk4_css
apply_terminal_palette
apply_prompt
log "Theme applied: background $BG, accent $ORANGE. Reopen apps and terminals to see everything."
