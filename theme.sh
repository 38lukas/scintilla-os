#!/usr/bin/env bash
# Scintilla OS theme prototype: clean, black and orange.
# Edit the values below and run `bash theme.sh` again. Desktop and dock change instantly,
# GTK4 apps (Files, Settings) pick up the CSS when you reopen them.
# `bash theme.sh reset` restores Ubuntu's defaults.
set -euo pipefail

readonly ACCENT=orange        # GNOME preset accent for the shell: blue teal green yellow orange red pink purple slate
readonly ACCENT_HEX='#FF6A00' # exact orange for GTK4 apps
readonly BLACK='#000000'      # windows, dock and desktop background
readonly SURFACE='#141414'    # sidebars, cards, popovers: one step above black so they stay readable

readonly IFACE=org.gnome.desktop.interface
readonly BG=org.gnome.desktop.background
readonly DOCK=org.gnome.shell.extensions.dash-to-dock
readonly GTK4_CSS="$HOME/.config/gtk-4.0/gtk.css"
readonly CSS_MARKER='/* managed by scintilla-os theme.sh */'

log() { printf '\033[1;35m[scin]\033[0m %s\n' "$*"; }
has_schema() { gsettings list-schemas | grep -qx "$1"; }
css_is_ours() { [[ -f "$GTK4_CSS" && "$(head -n 1 "$GTK4_CSS")" == "$CSS_MARKER" ]]; }

reset_theme() {
  local key
  for key in color-scheme accent-color gtk-theme; do gsettings reset "$IFACE" "$key"; done
  for key in picture-options color-shading-type primary-color; do gsettings reset "$BG" "$key"; done
  if has_schema "$DOCK"; then
    for key in custom-background-color background-color transparency-mode background-opacity; do gsettings reset "$DOCK" "$key"; done
  fi
  if css_is_ours; then rm "$GTK4_CSS"; fi
  log "Theme reset to Ubuntu defaults. Reopen apps to drop the CSS."
}

apply_settings() {
  gsettings set "$IFACE" color-scheme prefer-dark
  gsettings set "$IFACE" accent-color "$ACCENT"
  # Older GTK3 apps ignore color-scheme and only turn dark with the dark Yaru theme.
  if [[ -d /usr/share/themes/Yaru-dark ]]; then
    gsettings set "$IFACE" gtk-theme Yaru-dark
  fi
  gsettings set "$BG" picture-options none
  gsettings set "$BG" color-shading-type solid
  gsettings set "$BG" primary-color "$BLACK"
  # Ubuntu's dock is a built-in dash-to-dock; skip it on systems without one.
  if has_schema "$DOCK"; then
    gsettings set "$DOCK" custom-background-color true
    gsettings set "$DOCK" background-color "$BLACK"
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
  --accent-bg-color: $ACCENT_HEX;
  --accent-color: $ACCENT_HEX;
  --accent-fg-color: #000000;
  --window-bg-color: $BLACK;
  --view-bg-color: $BLACK;
  --headerbar-bg-color: $BLACK;
  --sidebar-bg-color: $SURFACE;
  --secondary-sidebar-bg-color: $SURFACE;
  --card-bg-color: $SURFACE;
  --dialog-bg-color: $SURFACE;
  --popover-bg-color: $SURFACE;
}
EOF
}

if [[ "${1:-}" == reset ]]; then
  reset_theme
  exit 0
fi

apply_settings
write_gtk4_css
log "Theme applied: black $BLACK, orange $ACCENT_HEX. Reopen apps to see the CSS."
