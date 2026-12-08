#!/usr/bin/env bash
# Scintilla OS Installer: macht aus einem frischen Ubuntu 26.04 Scintilla OS.
# Darf mehrfach laufen: jeder Schritt prüft zuerst und überspringt, was schon erledigt ist.

# Abbrechen bei Fehlern (-e), unbekannten Variablen (-u) und Fehlern in Pipes (pipefail).
set -euo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

# Pakete, die spätere Schritte brauchen.
readonly BASE_PACKAGES=(curl git gnupg)
# Ordner, in dem dieses Skript liegt (dort liegt auch theme.sh).
readonly SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Erwarteter Fingerabdruck des Signaturschlüssels von Anthropic (für Desktop-App und Claude Code gleich).
readonly CLAUDE_KEY_FPR=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE

# Claude-Desktop-App, Quelle: https://code.claude.com/docs/en/desktop-linux
readonly CLAUDE_KEY_URL=https://downloads.claude.ai/claude-desktop/key.asc
# Ablageort des Schlüssels und der Paketquelle im System.
readonly CLAUDE_KEYRING=/usr/share/keyrings/claude-desktop-archive-keyring.asc
readonly CLAUDE_LIST=/etc/apt/sources.list.d/claude-desktop.list

# Claude Code (Befehl `claude` im Terminal), Quelle: https://code.claude.com/docs/en/setup
readonly CODE_KEY_URL=https://downloads.claude.ai/keys/claude-code.asc
readonly CODE_KEYRING=/etc/apt/keyrings/claude-code.asc
readonly CODE_LIST=/etc/apt/sources.list.d/claude-code.list

# Pakete, die Scintilla OS entfernt. Rückgängig: sudo apt install <paket>
readonly BLOAT_PACKAGES=(
  ubuntu-report apport apport-gtk whoopsie kdump-tools # Telemetrie und Fehlerberichte
  ubuntu-pro-client                                    # Werbung für Ubuntu Pro
  yelp gnome-clocks gnome-characters gnome-font-viewer # kleine Apps
  cloud-init sysstat                                   # Dienste ohne Nutzen auf dem Desktop
)
# Dienste, die nur abgeschaltet werden, weil ihr Paket an anderem hängt.
# Rückgängig: sudo systemctl enable --now <dienst>
readonly BLOAT_SERVICES=(cups-browsed sssd openvpn ModemManager)

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Statusmeldung in Magenta.
log() { printf '\033[1;35m[scin]\033[0m %s\n' "$*"; }
# Fehlermeldung in Rot, danach Abbruch.
die() { printf '\033[1;31m[scin] error:\033[0m %s\n' "$*" >&2; exit 1; }
# Wahr, wenn das Paket vollständig installiert ist.
is_installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'; }

# Trägt eine apt-Paketquelle von Anthropic ein.
# Argumente: Schlüssel-URL, Ablageort des Schlüssels, Listendatei, Quelle ("<url> <suite> <component>").
add_anthropic_repo() {
  local key_url=$1 keyring=$2 list=$3 source=$4 key fpr

  # Schlüssel in eine temporäre Datei laden.
  key=$(mktemp)
  curl -fsSL "$key_url" -o "$key"

  # Vertrauensgrenze: Der Schlüssel wird nur installiert, wenn er genau einen
  # Hauptschlüssel mit dem veröffentlichten Fingerabdruck von Anthropic enthält.
  fpr=$(gpg --show-keys --with-colons "$key" | awk -F: '$1 == "pub" {p = 1; next} p && $1 == "fpr" {print $10; p = 0}')
  [[ "$fpr" == "$CLAUDE_KEY_FPR" ]] || { rm -f "$key"; die "Anthropic signing key has the wrong fingerprint: ${fpr:-none}"; }

  # Schlüssel ins System kopieren, temporäre Datei löschen.
  sudo install -d -m 755 "${keyring%/*}"
  sudo install -m 644 "$key" "$keyring"
  rm -f "$key"

  # Paketquelle eintragen; apt akzeptiert daraus nur Pakete mit diesem Schlüssel.
  echo "deb [arch=amd64,arm64 signed-by=$keyring] $source" | sudo tee "$list" >/dev/null
}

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

# ── Schritt 3: Entschlacken ──────────────────────────────────────────────────

remove_bloat() {
  local pkg metas removable=()
  for pkg in "${BLOAT_PACKAGES[@]}"; do
    is_installed "$pkg" || continue
    # Trockentest: Würde apt dabei ein Ubuntu-Metapaket mitnehmen, bleibt das Paket.
    # Ohne Metapaket würden spätere Aufräumläufe (autoremove) große Teile des Desktops löschen.
    metas=$(apt-get -s purge "$pkg" 2>/dev/null \
      | awk '$1 == "Purg" || $1 == "Remv" {print $2}' \
      | grep -E '^ubuntu-(desktop|minimal|standard)' || true)
    if [[ -n "$metas" ]]; then
      log "Keeping $pkg: removing it would also remove ${metas//$'\n'/ }"
    else
      removable+=("$pkg")
    fi
  done

  if ((${#removable[@]} == 0)); then
    log "No bloat packages to remove"
  else
    log "Removing bloat packages: ${removable[*]}"
    sudo apt-get purge -y "${removable[@]}"
  fi
  # Verwaiste Abhängigkeiten der entfernten Pakete löschen. Sicher, weil die Metapakete oben geschützt bleiben.
  sudo apt-get autoremove --purge -y

  # Dienste abschalten, falls sie noch aktiv sind.
  local svc
  for svc in "${BLOAT_SERVICES[@]}"; do
    if systemctl is-enabled --quiet "$svc" 2>/dev/null; then
      log "Disabling service: $svc"
      sudo systemctl disable --now "$svc"
    fi
  done
}

# ── Schritt 4: Claude-Desktop-App installieren ───────────────────────────────

install_claude_desktop() {
  # Schon installiert: Schritt überspringen.
  if is_installed claude-desktop; then
    log "Claude desktop app already installed"
    return
  fi
  log "Adding Anthropic's apt repository for the Claude desktop app"
  add_anthropic_repo "$CLAUDE_KEY_URL" "$CLAUDE_KEYRING" "$CLAUDE_LIST" \
    "https://downloads.claude.ai/claude-desktop/apt/stable stable main"

  log "Installing the Claude desktop app"
  sudo apt-get update
  sudo apt-get install -y claude-desktop
}

# ── Schritt 5: Claude Code installieren ──────────────────────────────────────

# Claude Code ist ein eigenes Paket; die Desktop-App bringt den Befehl `claude` nicht mit.
# Über apt statt über den Installer von claude.ai: Updates kommen dann mit `apt upgrade`.
install_claude_code() {
  if is_installed claude-code; then
    log "Claude Code already installed"
    return
  fi
  log "Adding Anthropic's apt repository for Claude Code"
  add_anthropic_repo "$CODE_KEY_URL" "$CODE_KEYRING" "$CODE_LIST" \
    "https://downloads.claude.ai/claude-code/apt/stable stable main"

  log "Installing Claude Code"
  sudo apt-get update
  sudo apt-get install -y claude-code
}

# ── Schritt 6: Theme anwenden ────────────────────────────────────────────────

apply_theme() {
  log "Applying the Scintilla look"
  bash "$SCRIPT_DIR/theme.sh"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

main() {
  check_system
  install_base_packages
  remove_bloat
  install_claude_desktop
  install_claude_code
  apply_theme
  log "Done. Close and reopen the terminal and apps to see the new look. Then run 'claude' to sign in."
}

main "$@"
