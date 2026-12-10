# Scintilla OS, Schritt 12: Unterhaltung einrichten (Bereich "entertainment").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh entertainment" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Streaming-Dienste als Web-App. Form: name|Anzeigename|Adresse.
# Eine Web-App ist ein Eintrag im App-Menü, der die Seite in einem eigenen Browserfenster ohne Tabs
# und Adressleiste öffnet. Es läuft kein fremder Code, nur die normale Webseite im installierten Browser.
# Das Symbol (gleicher Name) kommt aus den Papirus-Icons, die später mit dem Theme folgen; bis dahin zeigt KDE ein Standardsymbol.
#   crunchyroll: Anime-Streaming. Eine offizielle Linux-App gibt es nicht.
#   netflix: Filme und Serien. Eine offizielle Linux-App gibt es nicht.
# Rückgängig: rm ~/.local/share/applications/scintilla-<name>.desktop
readonly WEB_APPS=(
  "crunchyroll|Crunchyroll|https://www.crunchyroll.com"
  "netflix|Netflix|https://www.netflix.com"
)

# Browser, die eigene App-Fenster können (--app), in dieser Reihenfolge gesucht. Form: Befehl|Kürzel.
# Das Kürzel steht vorn in der Fensterkennung, die der Browser seinen App-Fenstern gibt (siehe unten).
# Ohne einen davon öffnet die Web-App die Seite als normalen Tab im Standardbrowser.
readonly APP_BROWSERS=(google-chrome\|chrome google-chrome-stable\|chrome chromium\|chromium brave-browser\|brave microsoft-edge\|msedge)

# Google Chrome aus dem AUR: verpackt Googles offizielles Paket von dl.google.com neu (Prüfsumme fest im PKGBUILD).
# Hauptbrowser und zugleich der Browser für die Web-Apps oben, deshalb wird er vor ihnen installiert.
# Rückgängig: sudo pacman -Rns google-chrome
readonly CHROME_PACKAGE=google-chrome

# Ordner für eigene App-Menü-Einträge des Benutzers.
readonly WEB_APP_DIR="$HOME/.local/share/applications"

# ── Schritt 12: Unterhaltung einrichten ──────────────────────────────────────

# Installiert Google Chrome, wenn es fehlt.
install_chrome() { install_aur_packages "$CHROME_PACKAGE"; }

# Gibt den ersten installierten Browser aus der Liste aus (Befehl|Kürzel), sonst nichts.
web_app_browser() {
  local entry
  for entry in "${APP_BROWSERS[@]}"; do
    if command -v "${entry%%|*}" &>/dev/null; then
      printf '%s' "$entry"
      return
    fi
  done
}

# Legt die Web-Apps im App-Menü an. Unveränderte Einträge bleiben, wie sie sind.
install_web_apps() {
  local entry name title url file content browser host exec_line class_line
  mkdir -p "$WEB_APP_DIR"
  browser=$(web_app_browser)
  for entry in "${WEB_APPS[@]}"; do
    IFS='|' read -r name title url <<<"$entry"
    file="$WEB_APP_DIR/scintilla-$name.desktop"
    if [[ -n "$browser" ]]; then
      exec_line="${browser%%|*} --app=$url"
      # Chromium-Browser nennen App-Fenster unter Wayland "<kürzel>-<host>__-Default". Ohne passende
      # StartupWMClass kann der Desktop das Fenster keinem Eintrag zuordnen und zeigt in der Taskleiste
      # ein fremdes Symbol statt des Crunchyroll- bzw. Netflix-Symbols.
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
