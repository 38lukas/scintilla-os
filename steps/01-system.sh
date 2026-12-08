# Scintilla OS, Schritt 1 und 2: System prüfen und Basispakete installieren (Bereich "base").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Pakete, die spätere Schritte brauchen.
readonly BASE_PACKAGES=(curl git gnupg)

# ── Schritt 1: System prüfen ─────────────────────────────────────────────────

check_system() {
  # Nicht als root: spätere Schritte ändern Benutzereinstellungen (gsettings).
  # sudo wird nur dort benutzt, wo es nötig ist.
  [[ $EUID -ne 0 ]] || die "Run as your normal user, not with sudo. The script asks for your password when it needs it."
  [[ -r /etc/os-release ]] || die "Cannot read /etc/os-release, unknown system."
  # Lädt ID, VERSION_ID und PRETTY_NAME des Systems als Variablen.
  # shellcheck source=/dev/null
  . /etc/os-release
  # Nur Ubuntu 26.04 ist erlaubt.
  [[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" == 26.04 ]] \
    || die "Scintilla OS needs Ubuntu 26.04, found: ${PRETTY_NAME:-unknown}."
  log "System: ${PRETTY_NAME}"
}

# ── Schritt 2: Basispakete installieren ──────────────────────────────────────

install_base_packages() {
  # Sammelt nur die Pakete, die noch fehlen.
  local pkg missing=()
  for pkg in "${BASE_PACKAGES[@]}"; do
    is_installed "$pkg" || missing+=("$pkg")
  done
  # Nichts fehlt: Schritt überspringen.
  if ((${#missing[@]} == 0)); then
    log "Base packages already installed: ${BASE_PACKAGES[*]}"
    return
  fi
  log "Installing base packages: ${missing[*]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
}
