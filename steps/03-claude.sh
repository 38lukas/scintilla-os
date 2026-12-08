# Scintilla OS, Schritt 4 und 5: Claude-Desktop-App und Claude Code installieren und ins System einbinden (Bereich "claude").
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

# Tastenkürzel, Form: "Kennung|Tasten|Name|Befehl".
# Rückgängig: Einstellungen → Tastatur → Tastenkürzel → Eigene Tastenkürzel, Eintrag löschen.
readonly CLAUDE_SHORTCUTS=(
  "scintilla-claude|<Super>c|Claude|claude-desktop"
  "scintilla-claude-code|<Shift><Super>c|Claude Code|ptyxis --new-window -- claude"
)
# Hier legt GNOME eigene Tastenkürzel ab: eine Liste von Pfaden, darunter je Name, Tasten und Befehl.
readonly MEDIA_KEYS=org.gnome.settings-daemon.plugins.media-keys
readonly SHORTCUT_SCHEMA=org.gnome.settings-daemon.plugins.media-keys.custom-keybinding
readonly SHORTCUT_DIR=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings

# Apps, die in der Taskleiste angeheftet werden (Namen der .desktop-Dateien). Fehlt eine App noch,
# blendet GNOME sie aus, bis sie installiert ist. Vorhandene Pins bleiben, neue kommen hinten dazu.
# Rückgängig: in der Taskleiste Rechtsklick → Lösen.
readonly PINNED_APPS=(com.anthropic.Claude.desktop org.gnome.Ptyxis.desktop steam.desktop discord_discord.desktop)

# Eintrag im Dateimanager (Rechtsklick → Skripte). Der Dateiname ist der Menütext.
# Rückgängig: rm ~/.local/share/nautilus/scripts/'Claude Code im Terminal'
readonly NAUTILUS_SCRIPT="$HOME/.local/share/nautilus/scripts/Claude Code im Terminal"
readonly NAUTILUS_MARKER='# managed by scintilla-os'

# ── Schritt 4: Claude-Desktop-App installieren ───────────────────────────────

install_claude_desktop() {
  # Schon installiert: Schritt überspringen.
  if is_installed claude-desktop; then
    installed claude-desktop
    return
  fi
  log "Adding Anthropic's apt repository for the Claude desktop app"
  add_anthropic_repo "$CLAUDE_KEY_URL" "$CLAUDE_KEYRING" "$CLAUDE_LIST" \
    "https://downloads.claude.ai/claude-desktop/apt/stable stable main"

  installing claude-desktop
  sudo apt-get update
  sudo apt-get install -y claude-desktop
}

# ── Schritt 5: Claude Code installieren ──────────────────────────────────────

# Claude Code ist ein eigenes Paket; die Desktop-App bringt den Befehl `claude` nicht mit.
# Über apt statt über den Installer von claude.ai: Updates kommen dann mit `apt upgrade`.
install_claude_code() {
  if is_installed claude-code; then
    installed claude-code
    return
  fi
  log "Adding Anthropic's apt repository for Claude Code"
  add_anthropic_repo "$CODE_KEY_URL" "$CODE_KEYRING" "$CODE_LIST" \
    "https://downloads.claude.ai/claude-code/apt/stable stable main"

  installing claude-code
  sudo apt-get update
  sudo apt-get install -y claude-code
}

# ── Schritt 5.1: Claude überall erreichbar ───────────────────────────────────

# Legt die eigenen Tastenkürzel an (Super+C: Claude-App, Super+Shift+C: Claude Code im Terminal).
apply_claude_shortcuts() {
  local entry id keys name command path
  for entry in "${CLAUDE_SHORTCUTS[@]}"; do
    IFS='|' read -r id keys name command <<<"$entry"
    path="$SHORTCUT_DIR/$id/"
    gsettings set "$SHORTCUT_SCHEMA:$path" name "$name"
    gsettings set "$SHORTCUT_SCHEMA:$path" binding "$keys"
    gsettings set "$SHORTCUT_SCHEMA:$path" command "$command"
    # Erst durch den Eintrag in der Liste kennt GNOME das Kürzel.
    list_add "$MEDIA_KEYS" custom-keybindings "$path"
    applied "Shortcut $keys: $name"
  done
}

# Heftet die Apps an die Taskleiste (Simple Taskbar und Ubuntus Dock nutzen dieselbe Favoritenliste).
pin_apps() {
  local app
  for app in "${PINNED_APPS[@]}"; do
    list_add org.gnome.shell favorite-apps "$app"
  done
  applied "Pinned apps: Claude, Terminal, Steam, Discord"
}

# Inhalt des Dateimanager-Skripts. Nautilus startet Skripte im geöffneten Ordner und übergibt
# markierte Dateien in NAUTILUS_SCRIPT_SELECTED_FILE_PATHS (eine pro Zeile).
nautilus_script() {
  cat <<SCRIPT
#!/bin/sh
$NAUTILUS_MARKER
# Startet Claude Code im Terminal: im markierten Ordner, sonst im gerade geöffneten Ordner.
dir="\$PWD"
first=\$(printf '%s\n' "\$NAUTILUS_SCRIPT_SELECTED_FILE_PATHS" | head -n 1)
[ -n "\$first" ] && [ -d "\$first" ] && dir="\$first"
exec ptyxis --new-window -d "\$dir" -- claude
SCRIPT
}

# Legt den Eintrag "Claude Code im Terminal" im Dateimanager an. Eine fremde Datei gleichen Namens bleibt.
apply_nautilus_script() {
  if [[ -f "$NAUTILUS_SCRIPT" ]] && ! grep -qxF "$NAUTILUS_MARKER" "$NAUTILUS_SCRIPT"; then
    log "Keeping existing Nautilus script: it was not created by Scintilla OS"
    return
  fi
  mkdir -p "${NAUTILUS_SCRIPT%/*}"
  nautilus_script >"$NAUTILUS_SCRIPT"
  chmod 755 "$NAUTILUS_SCRIPT"
  applied "Files menu: Claude Code im Terminal"
}

# Alles aus Schritt 5.1 zusammen.
integrate_claude() {
  apply_claude_shortcuts
  pin_apps
  apply_nautilus_script
}
