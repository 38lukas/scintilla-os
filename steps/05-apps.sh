# Scintilla OS, Schritt 7: Apps und Web-Apps installieren (Bereich "apps").

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh apps" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly WEB_APPS=(
  "crunchyroll|Crunchyroll|https://www.crunchyroll.com"
  "netflix|Netflix|https://www.netflix.com"
)

readonly APP_BROWSERS=(google-chrome\|chrome google-chrome-stable\|chrome chromium\|chromium brave-browser\|brave microsoft-edge\|msedge)

readonly AUR_APP_PACKAGES=(google-chrome visual-studio-code-bin)

readonly APP_PACKAGES=(discord)

readonly WEB_APP_DIR="$HOME/.local/share/applications"

# ── Schritt 7: Apps installieren ─────────────────────────────────────────────

# Installiert die Apps aus den offiziellen Quellen.
install_app_packages() { install_packages "${APP_PACKAGES[@]}"; }

# Installiert die Apps aus dem AUR.
install_aur_apps() { install_aur_packages "${AUR_APP_PACKAGES[@]}"; }

# ── Schritt 7.1: Web-Apps anlegen ────────────────────────────────────────────

# Gibt den ersten installierten Browser aus der Liste aus (Befehl|Kürzel).
web_app_browser() {
  local entry
  for entry in "${APP_BROWSERS[@]}"; do
    if command -v "${entry%%|*}" &>/dev/null; then
      printf '%s' "$entry"
      return
    fi
  done
}

# Legt die Web-Apps im App-Menü an.
install_web_apps() {
  local entry name title url file content browser host exec_line class_line
  mkdir -p "$WEB_APP_DIR"
  browser=$(web_app_browser)
  for entry in "${WEB_APPS[@]}"; do
    IFS='|' read -r name title url <<<"$entry"
    file="$WEB_APP_DIR/scintilla-$name.desktop"
    if [[ -n "$browser" ]]; then
      exec_line="${browser%%|*} --app=$url"
      host=${url#*://}
      host=${host%%/*}
      class_line="
StartupWMClass=${browser#*|}-${host}__-Default"
    else
      exec_line="xdg-open $url"
      class_line=''
    fi
    content="[Desktop Entry]
Type=Application
Name=$title
Comment=$title (web app)
Exec=$exec_line
Icon=$name
Terminal=false
Categories=AudioVideo;Video;Player;$class_line"
    if [[ -f "$file" && "$(<"$file")" == "$content" ]]; then
      installed "$title" "web app"
      continue
    fi
    installing "$title"
    printf '%s\n' "$content" >"$file"
  done
}
