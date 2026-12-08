# Scintilla OS, Schritt 4 und 5: Claude-Desktop-App und Claude Code installieren (Bereich "claude").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Claude-Desktop-App, Quelle: https://code.claude.com/docs/en/desktop-linux
readonly CLAUDE_KEY_URL=https://downloads.claude.ai/claude-desktop/key.asc
# Ablageort des Schlüssels und der Paketquelle im System.
readonly CLAUDE_KEYRING=/usr/share/keyrings/claude-desktop-archive-keyring.asc
readonly CLAUDE_LIST=/etc/apt/sources.list.d/claude-desktop.list

# Claude Code (Befehl `claude` im Terminal), Quelle: https://code.claude.com/docs/en/setup
readonly CODE_KEY_URL=https://downloads.claude.ai/keys/claude-code.asc
readonly CODE_KEYRING=/etc/apt/keyrings/claude-code.asc
readonly CODE_LIST=/etc/apt/sources.list.d/claude-code.list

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
