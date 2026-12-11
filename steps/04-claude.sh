# Scintilla OS, Schritt 5 und 6: Claude-Desktop-App und Claude Code installieren und einbinden (Bereich "claude").
# Entfernen: sudo pacman -Rns claude-desktop, dann rm -r ~/.local/bin/claude ~/.local/share/claude
# ~/.local/share/applications/scintilla-claude-code.desktop ~/.local/share/kio/servicemenus/scintilla-claude-code.desktop
# ~/.config/environment.d/10-scintilla-local-bin.conf und den markierten Block aus ~/.claude/CLAUDE.md löschen.

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh claude" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly CLAUDE_DESKTOP_PACKAGE=claude-desktop
readonly CLAUDE_DESKTOP_EXTRAS=(kwallet xdg-desktop-portal-kde)
readonly CLAUDE_DESKTOP_ID=com.anthropic.Claude.desktop

readonly CODE_INSTALLER_URL=https://claude.ai/install.sh
readonly CODE_BIN="$HOME/.local/bin/claude"
readonly CODE_PATH_CONF="$HOME/.config/environment.d/10-scintilla-local-bin.conf"

readonly CODE_LAUNCHER_ID=scintilla-claude-code.desktop
readonly CODE_LAUNCHER="$HOME/.local/share/applications/$CODE_LAUNCHER_ID"

readonly CLAUDE_SHORTCUTS=(
  "$CLAUDE_DESKTOP_ID|Meta+C|Claude"
  "$CODE_LAUNCHER_ID|Meta+Shift+C|Claude Code"
)

readonly SERVICE_MENU="$HOME/.local/share/kio/servicemenus/scintilla-claude-code.desktop"
readonly SERVICE_MENU_MARKER='# managed by scintilla-os'

readonly CLAUDE_NOTES="$HOME/.claude/CLAUDE.md"
readonly NOTES_BEGIN='<!-- >>> scintilla-os >>> -->'
readonly NOTES_END='<!-- <<< scintilla-os <<< -->'
readonly NOTES_DATE_PREFIX='## System (erkannt am '

CLAUDE_RELOGIN_NEEDED=0
CLAUDE_SIGN_IN_NEEDED=0

# ── Schritt 5: Claude-Desktop-App installieren ───────────────────────────────

# Installiert die Claude-Desktop-App samt Passwortspeicher und Dateidialogen.
install_claude_desktop() {
  install_aur_packages "$CLAUDE_DESKTOP_PACKAGE"
  install_packages "${CLAUDE_DESKTOP_EXTRAS[@]}"
}

# ── Schritt 6: Claude Code installieren ──────────────────────────────────────

# Installiert Claude Code mit dem offiziellen Installer, wenn es fehlt.
install_claude_code() {
  if command -v claude >/dev/null || [[ -x "$CODE_BIN" ]]; then
    installed claude-code
    return
  fi
  installing claude-code
  curl -fsSL "$CODE_INSTALLER_URL" | bash
  CLAUDE_SIGN_IN_NEEDED=1
}

# ── Schritt 6.1: Claude überall erreichbar ───────────────────────────────────

# Legt den Starter "Claude Code" an; absoluter Pfad, weil ~/.local/bin erst nach dem Anmelden im PATH ist.
apply_claude_code_launcher() {
  write_if_changed "$CODE_LAUNCHER" "Claude Code launcher" <<EOF_LAUNCHER
[Desktop Entry]
Type=Application
Name=Claude Code
Comment=Claude Code im Terminal
Exec=konsole -e $CODE_BIN
Icon=utilities-terminal
Terminal=false
Categories=Development;
EOF_LAUNCHER
}

# Legt die Tastenkürzel für Claude und Claude Code an (gelten nach dem nächsten Anmelden).
apply_claude_shortcuts() {
  local entry id keys name
  for entry in "${CLAUDE_SHORTCUTS[@]}"; do
    IFS='|' read -r id keys name <<<"$entry"
    if [[ "$(kreadconfig6 --file kglobalshortcutsrc --group services --group "$id" --key _launch)" == "$keys" ]]; then
      installed "Shortcut $keys: $name"
      continue
    fi
    kwriteconfig6 --file kglobalshortcutsrc --group services --group "$id" --key _launch "$keys"
    CLAUDE_RELOGIN_NEEDED=1
    applied "Shortcut $keys: $name"
  done
}

# Legt den Eintrag "Claude Code im Terminal" im Rechtsklick-Menü von Dolphin an.
apply_service_menu() {
  if [[ -f "$SERVICE_MENU" ]] && ! grep -qxF "$SERVICE_MENU_MARKER" "$SERVICE_MENU"; then
    log "Keeping existing Dolphin service menu: it was not created by Scintilla OS"
    return
  fi
  write_if_changed "$SERVICE_MENU" "Dolphin menu: Claude Code im Terminal" <<EOF_MENU
$SERVICE_MENU_MARKER
[Desktop Entry]
Type=Service
MimeType=inode/directory;
X-KDE-ServiceTypes=KonqPopupMenu/Plugin
Actions=claudeCode

[Desktop Action claudeCode]
Name=Claude Code im Terminal
Icon=utilities-terminal
Exec=konsole --workdir %f -e $CODE_BIN
EOF_MENU
  # Plasma 6 zeigt Einträge nur an, wenn die Datei ausführbar ist.
  chmod 755 "$SERVICE_MENU"
}

# Gibt den Notiz-Block für Claude Code mit der erkannten Hardware aus.
claude_notes() {
  local cpu ram gpus driver
  cpu=$(LC_ALL=C lscpu | sed -n 's/^Model name: *//p' | head -n 1)
  ram=$(LC_ALL=C free -h --si | awk '/^Mem:/ {print $2}')
  gpus=$(LC_ALL=C lspci | grep -E 'VGA|3D|Display' | sed -E 's/^[^ ]+ [^:]+: //; s/ \(rev [0-9a-f]+\)$//; s/^/  - /')
  driver=$(pacman -Q nvidia-utils 2>/dev/null | awk '{print $2}' || true)
  # shellcheck source=/dev/null
  . /etc/os-release
  cat <<NOTES
$NOTES_BEGIN
# Scintilla OS

Dieses System ist Scintilla OS: ${PRETTY_NAME}, eingerichtet mit \`install.sh\` aus \`$SCRIPT_DIR\`.
Antworte kurz und verständlich, auf Deutsch.

$NOTES_DATE_PREFIX$(date +%F))
- Desktop: KDE Plasma ($(plasmashell --version 2>/dev/null || echo unknown version)), ${XDG_SESSION_TYPE:-wayland}
- CPU: ${cpu:-unknown}
- RAM: ${ram:-unknown}
- Grafik:
${gpus:-  - unknown}
- Nvidia-Treiber: ${driver:-nicht installiert}

## Einrichtung
- Pakete über pacman (offizielle Arch-Quellen) und paru (AUR). Terminal: Konsole, Dateimanager: Dolphin.
- Dauerhafte Änderungen gehören in \`$SCRIPT_DIR/steps/\`, nicht nur von Hand ins System. Bereiche einzeln: \`bash install.sh <bereich>\`.
- Spiele auf der Nvidia-Karte: Steam-Startoption \`prime-run gamemoderun mangohud %command%\`.

## Regeln
- Befehle mit \`sudo\` und alles an Treibern, Partitionen oder Bootloader: erst sagen, was passiert, und fragen.
$NOTES_END
NOTES
}

# Schreibt den Notiz-Block nach ~/.claude/CLAUDE.md und ersetzt dabei einen alten Block.
apply_claude_notes() {
  local block
  block=$(claude_notes)
  mkdir -p "${CLAUDE_NOTES%/*}"
  touch "$CLAUDE_NOTES"
  # Ohne die Datumszeile vergleichen, sonst gälte der Block jeden Tag als geändert.
  if [[ "$(marked_block "$CLAUDE_NOTES" "$NOTES_BEGIN" "$NOTES_END" | grep -vF -- "$NOTES_DATE_PREFIX")" == "$(grep -vF -- "$NOTES_DATE_PREFIX" <<<"$block")" ]]; then
    installed "Claude Code system notes (~/.claude/CLAUDE.md)"
    return
  fi
  remove_marked_block "$CLAUDE_NOTES" "$NOTES_BEGIN" "$NOTES_END" || return 0
  if [[ -n "$(tail -n 1 "$CLAUDE_NOTES")" ]]; then printf '\n' >>"$CLAUDE_NOTES"; fi
  printf '%s\n' "$block" >>"$CLAUDE_NOTES"
  applied "Claude Code system notes (~/.claude/CLAUDE.md)"
}

# Nimmt ~/.local/bin in den PATH der Sitzung auf (gilt nach dem nächsten Anmelden).
apply_local_bin_path() {
  local before=$COUNT_INSTALLING
  write_if_changed "$CODE_PATH_CONF" "PATH with ~/.local/bin" <<'EOF_PATH'
PATH=$HOME/.local/bin:${PATH}
EOF_PATH
  if ((COUNT_INSTALLING != before)); then CLAUDE_RELOGIN_NEEDED=1; fi
}

# Bindet Claude ins System ein: PATH, Starter, Tastenkürzel, Dolphin-Menü, Notizen.
integrate_claude() {
  apply_local_bin_path
  apply_claude_code_launcher
  apply_claude_shortcuts
  apply_service_menu
  apply_claude_notes
}
