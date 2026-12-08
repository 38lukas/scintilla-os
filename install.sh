#!/usr/bin/env bash
# Scintilla OS installer: turns a fresh Ubuntu 26.04 into Scintilla OS.
# Safe to run more than once: every step checks first and skips what is already done.
set -euo pipefail

readonly BASE_PACKAGES=(curl git gnupg)
readonly SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Claude desktop app, from https://code.claude.com/docs/en/desktop-linux
readonly CLAUDE_KEY_URL=https://downloads.claude.ai/claude-desktop/key.asc
readonly CLAUDE_KEY_FPR=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE
readonly CLAUDE_KEYRING=/usr/share/keyrings/claude-desktop-archive-keyring.asc
readonly CLAUDE_LIST=/etc/apt/sources.list.d/claude-desktop.list

log() { printf '\033[1;35m[scin]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[scin] error:\033[0m %s\n' "$*" >&2; exit 1; }
is_installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'; }

check_system() {
  # Later steps change per-user settings (gsettings), so the script runs as the user and uses sudo only where needed.
  [[ $EUID -ne 0 ]] || die "Run as your normal user, not with sudo. The script asks for your password when it needs it."
  [[ -r /etc/os-release ]] || die "Cannot read /etc/os-release, unknown system."
  # shellcheck source=/dev/null
  . /etc/os-release
  [[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" == 26.04 ]] \
    || die "Scintilla OS needs Ubuntu 26.04, found: ${PRETTY_NAME:-unknown}."
  log "System: ${PRETTY_NAME}"
}

install_base_packages() {
  local pkg missing=()
  for pkg in "${BASE_PACKAGES[@]}"; do
    is_installed "$pkg" || missing+=("$pkg")
  done
  if ((${#missing[@]} == 0)); then
    log "Base packages already installed: ${BASE_PACKAGES[*]}"
    return
  fi
  log "Installing base packages: ${missing[*]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
}

install_claude_desktop() {
  if is_installed claude-desktop; then
    log "Claude desktop app already installed"
    return
  fi
  log "Adding Anthropic's apt repository for the Claude desktop app"
  local key fpr
  key=$(mktemp)
  curl -fsSL "$CLAUDE_KEY_URL" -o "$key"
  # Trust boundary: install the key only if it holds exactly one primary key with Anthropic's published fingerprint.
  fpr=$(gpg --show-keys --with-colons "$key" | awk -F: '$1 == "pub" {p = 1; next} p && $1 == "fpr" {print $10; p = 0}')
  [[ "$fpr" == "$CLAUDE_KEY_FPR" ]] || { rm -f "$key"; die "Claude signing key has the wrong fingerprint: ${fpr:-none}"; }
  sudo install -m 644 "$key" "$CLAUDE_KEYRING"
  rm -f "$key"
  echo "deb [arch=amd64,arm64 signed-by=$CLAUDE_KEYRING] https://downloads.claude.ai/claude-desktop/apt/stable stable main" \
    | sudo tee "$CLAUDE_LIST" >/dev/null
  log "Installing the Claude desktop app"
  sudo apt-get update
  sudo apt-get install -y claude-desktop
}

apply_theme() {
  log "Applying the Scintilla look"
  bash "$SCRIPT_DIR/theme.sh"
}

main() {
  check_system
  install_base_packages
  install_claude_desktop
  apply_theme
  log "Done. Close and reopen the terminal and apps to see the new look."
}

main "$@"
