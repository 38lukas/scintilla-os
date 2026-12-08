# Scintilla OS, Schritt 7: Apps installieren (Bereich "apps").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh apps" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Apps als Snap. Form: name oder name:classic.
# "classic" heißt: Der Snap läuft ohne Sandbox, weil er wie VS Code auf alle Dateien und Programme zugreifen muss.
#   code: Visual Studio Code, veröffentlicht von Microsoft selbst. Aktualisiert sich von allein.
# Rückgängig: sudo snap remove <name>
readonly APP_SNAPS=(code:classic)

# Apps als apt-Paket aus Ubuntus eigenen Quellen.
#   gnome-sushi: Vorschau im Dateimanager. Datei markieren und Leertaste drücken.
# Rückgängig: sudo apt remove <name>
readonly APP_PACKAGES=(gnome-sushi)

# ── Schritt 7: Apps installieren ─────────────────────────────────────────────

# Installiert die App-Pakete, die noch fehlen.
install_app_packages() {
  local pkg missing=()
  for pkg in "${APP_PACKAGES[@]}"; do
    if is_installed "$pkg"; then installed "$pkg"; else missing+=("$pkg"); fi
  done
  if ((${#missing[@]} == 0)); then
    return
  fi
  installing "${missing[@]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
}

# Installiert die App-Snaps, die noch fehlen.
install_app_snaps() {
  local entry name
  for entry in "${APP_SNAPS[@]}"; do
    name=${entry%%:*}
    if snap list "$name" &>/dev/null; then
      installed "$name" snap
      continue
    fi
    installing "$name"
    if [[ "$entry" == *:classic ]]; then
      sudo snap install "$name" --classic
    else
      sudo snap install "$name"
    fi
  done
}
