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

# Globale Notiz für Claude Code: gilt in jedem Ordner. Unser Teil steht zwischen den Markierungen,
# eigene Zeilen außerhalb bleiben erhalten. Rückgängig: Block zwischen den Markierungen löschen.
readonly CLAUDE_NOTES="$HOME/.claude/CLAUDE.md"
readonly NOTES_BEGIN='<!-- >>> scintilla-os >>> -->'
readonly NOTES_END='<!-- <<< scintilla-os <<< -->'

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

# Gibt den Notiz-Block für Claude Code aus. Die Hardware wird beim Lauf erkannt, nicht fest eingetragen.
claude_notes() {
  local cpu ram gpus driver prime
  # LC_ALL=C: englische Ausgabe, damit die Suchmuster unabhängig von der Systemsprache passen.
  cpu=$(LC_ALL=C lscpu | sed -n 's/^Model name: *//p' | head -n 1)
  ram=$(LC_ALL=C free -h --si | awk '/^Mem:/ {print $2}')
  # Aus "0000:01:00.0 VGA compatible controller: NVIDIA ... (rev a1)" wird "NVIDIA ...".
  gpus=$(LC_ALL=C lspci | grep -E 'VGA|3D|Display' | sed -E 's/^[^ ]+ [^:]+: //; s/ \(rev [0-9a-f]+\)$//; s/^/  - /')
  driver=$(nvidia_driver_version)
  prime=$(prime-select query 2>/dev/null || true)
  # shellcheck source=/dev/null
  . /etc/os-release
  cat <<NOTES
$NOTES_BEGIN
# Scintilla OS

Dieses System ist Scintilla OS: ${PRETTY_NAME}, eingerichtet mit \`install.sh\` aus \`$SCRIPT_DIR\`.
Antworte kurz und verständlich, auf Deutsch.

## System (erkannt am $(date +%F))
- Desktop: $(gnome-shell --version 2>/dev/null || echo GNOME), ${XDG_SESSION_TYPE:-wayland}
- CPU: ${cpu:-unknown}
- RAM: ${ram:-unknown}
- Grafik:
${gpus:-  - unknown}
- Nvidia-Treiber: ${driver:-nicht installiert}${prime:+, PRIME-Modus: $prime}

## Einrichtung
- Pakete über apt (main, universe, multiverse), Discord und VS Code als Snap, GNOME-Erweiterungen von extensions.gnome.org nur für den Benutzer.
- Dauerhafte Änderungen gehören in \`$SCRIPT_DIR/steps/\`, nicht nur von Hand ins System. Bereiche einzeln: \`bash install.sh <bereich>\`.
- Spiele auf der Nvidia-Karte: Steam-Startoption \`prime-run gamemoderun mangohud %command%\`.

## Regeln
- Befehle mit \`sudo\` und alles an Treibern, Partitionen oder Bootloader: erst sagen, was passiert, und fragen.
$NOTES_END
NOTES
}

# Schreibt den Notiz-Block nach ~/.claude/CLAUDE.md und ersetzt dabei einen alten Block.
apply_claude_notes() {
  mkdir -p "${CLAUDE_NOTES%/*}"
  touch "$CLAUDE_NOTES"
  # Alten Block entfernen, damit er nie doppelt dasteht.
  sed -i "/^$NOTES_BEGIN\$/,/^$NOTES_END\$/d" "$CLAUDE_NOTES"
  # Leerzeile vor dem Block nur, wenn die Datei mit eigenem Text endet.
  if [[ -n "$(tail -n 1 "$CLAUDE_NOTES")" ]]; then printf '\n' >>"$CLAUDE_NOTES"; fi
  claude_notes >>"$CLAUDE_NOTES"
  applied "Claude Code system notes (~/.claude/CLAUDE.md)"
}

# Alles aus Schritt 5.1 zusammen.
integrate_claude() {
  apply_claude_shortcuts
  pin_apps
  apply_nautilus_script
  apply_claude_notes
}
