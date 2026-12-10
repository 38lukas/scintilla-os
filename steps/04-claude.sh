# Scintilla OS, Schritt 5 und 6: Claude-Desktop-App und Claude Code installieren und ins System einbinden (Bereich "claude").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Claude-Desktop-App aus dem AUR: verpackt Anthropics offizielle .deb neu (Prüfsumme fest im PKGBUILD).
# Rückgängig: sudo pacman -Rns claude-desktop
readonly CLAUDE_DESKTOP_PACKAGE=claude-desktop
# Optionale Abhängigkeiten der App unter KDE: Passwortspeicher für die Anmeldung und Dateidialoge.
readonly CLAUDE_DESKTOP_EXTRAS=(kwallet xdg-desktop-portal-kde)
# Name des Starters der App; daran hängt KDE das Tastenkürzel.
readonly CLAUDE_DESKTOP_ID=com.anthropic.Claude.desktop

# Claude Code (Befehl `claude` im Terminal): offizieller Installer von Anthropic, Quelle: https://code.claude.com/docs/en/setup
# Er legt claude nach ~/.local/bin. Rückgängig: rm ~/.local/bin/claude und rm -r ~/.local/share/claude
readonly CODE_INSTALLER_URL=https://claude.ai/install.sh
readonly CODE_BIN="$HOME/.local/bin/claude"
# Arch nimmt ~/.local/bin nicht von selbst in den PATH. Diese Datei liest die Sitzung beim Anmelden
# (systemd environment.d), danach findet jedes Terminal `claude`. Rückgängig: rm die Datei.
readonly CODE_PATH_CONF="$HOME/.config/environment.d/10-scintilla-local-bin.conf"

# Starter "Claude Code" im App-Menü; KDE-Tastenkürzel können nur Starter öffnen, keine freien Befehle.
# Rückgängig: rm ~/.local/share/applications/scintilla-claude-code.desktop
readonly CODE_LAUNCHER_ID=scintilla-claude-code.desktop
readonly CODE_LAUNCHER="$HOME/.local/share/applications/$CODE_LAUNCHER_ID"

# Tastenkürzel, Form: "Starter|Tasten|Name". Meta ist die Super-/Windows-Taste.
# Rückgängig: Systemeinstellungen → Tastatur → Kurzbefehle, Eintrag zurücksetzen.
readonly CLAUDE_SHORTCUTS=(
  "$CLAUDE_DESKTOP_ID|Meta+C|Claude"
  "$CODE_LAUNCHER_ID|Meta+Shift+C|Claude Code"
)

# Eintrag im Dateimanager Dolphin (Rechtsklick auf einen Ordner).
# Rückgängig: rm ~/.local/share/kio/servicemenus/scintilla-claude-code.desktop
readonly SERVICE_MENU="$HOME/.local/share/kio/servicemenus/scintilla-claude-code.desktop"
readonly SERVICE_MENU_MARKER='# managed by scintilla-os'

# Globale Notiz für Claude Code: gilt in jedem Ordner. Unser Teil steht zwischen den Markierungen,
# eigene Zeilen außerhalb bleiben erhalten. Rückgängig: Block zwischen den Markierungen löschen.
readonly CLAUDE_NOTES="$HOME/.claude/CLAUDE.md"
readonly NOTES_BEGIN='<!-- >>> scintilla-os >>> -->'
readonly NOTES_END='<!-- <<< scintilla-os <<< -->'

# ── Schritt 5: Claude-Desktop-App installieren ───────────────────────────────

install_claude_desktop() {
  install_aur_packages "$CLAUDE_DESKTOP_PACKAGE"
  install_packages "${CLAUDE_DESKTOP_EXTRAS[@]}"
}

# ── Schritt 6: Claude Code installieren ──────────────────────────────────────

# Claude Code ist ein eigenes Programm; die Desktop-App bringt den Befehl `claude` nicht mit.
# Nur wenn es fehlt: Claude Code aktualisiert sich danach selbst, der Installer muss nie wieder laufen.
install_claude_code() {
  if command -v claude >/dev/null || [[ -x "$CODE_BIN" ]]; then
    installed claude-code
    return
  fi
  installing claude-code
  curl -fsSL "$CODE_INSTALLER_URL" | bash
}

# ── Schritt 6.1: Claude überall erreichbar ───────────────────────────────────

# Legt den Starter "Claude Code" an: öffnet Claude Code in einem neuen Konsole-Fenster.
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

# Legt die Tastenkürzel an (Meta+C: Claude-App, Meta+Shift+C: Claude Code im Terminal). KDE speichert sie in
# ~/.config/kglobalshortcutsrc unter [services][<starter>]; geschrieben wird nur, wenn der Wert abweicht.
# Sie gelten erst nach dem nächsten Anmelden, weil KDE die Datei nur beim Start der Sitzung liest.
apply_claude_shortcuts() {
  local entry id keys name
  for entry in "${CLAUDE_SHORTCUTS[@]}"; do
    IFS='|' read -r id keys name <<<"$entry"
    if [[ "$(kreadconfig6 --file kglobalshortcutsrc --group services --group "$id" --key _launch)" == "$keys" ]]; then
      installed "Shortcut $keys: $name"
      continue
    fi
    kwriteconfig6 --file kglobalshortcutsrc --group services --group "$id" --key _launch "$keys"
    applied "Shortcut $keys: $name"
  done
}

# Legt den Eintrag "Claude Code im Terminal" im Rechtsklick-Menü von Dolphin an (nur auf Ordnern).
# Eine fremde Datei gleichen Namens bleibt.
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

# Gibt den Notiz-Block für Claude Code aus. Die Hardware wird beim Lauf erkannt, nicht fest eingetragen.
claude_notes() {
  local cpu ram gpus driver
  # LC_ALL=C: englische Ausgabe, damit die Suchmuster unabhängig von der Systemsprache passen.
  cpu=$(LC_ALL=C lscpu | sed -n 's/^Model name: *//p' | head -n 1)
  ram=$(LC_ALL=C free -h --si | awk '/^Mem:/ {print $2}')
  # Aus "0000:01:00.0 VGA compatible controller: NVIDIA ... (rev a1)" wird "NVIDIA ...".
  gpus=$(LC_ALL=C lspci | grep -E 'VGA|3D|Display' | sed -E 's/^[^ ]+ [^:]+: //; s/ \(rev [0-9a-f]+\)$//; s/^/  - /')
  # Version des Pakets nvidia-utils (z. B. 620.12-1); leer, wenn kein Nvidia-Treiber installiert ist.
  driver=$(pacman -Q nvidia-utils 2>/dev/null | awk '{print $2}' || true)
  # shellcheck source=/dev/null
  . /etc/os-release
  cat <<NOTES
$NOTES_BEGIN
# Scintilla OS

Dieses System ist Scintilla OS: ${PRETTY_NAME}, eingerichtet mit \`install.sh\` aus \`$SCRIPT_DIR\`.
Antworte kurz und verständlich, auf Deutsch.

## System (erkannt am $(date +%F))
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
  mkdir -p "${CLAUDE_NOTES%/*}"
  touch "$CLAUDE_NOTES"
  # Alten Block entfernen, damit er nie doppelt dasteht. Ist er beschädigt, lieber nichts schreiben.
  remove_marked_block "$CLAUDE_NOTES" "$NOTES_BEGIN" "$NOTES_END" || return 0
  # Leerzeile vor dem Block nur, wenn die Datei mit eigenem Text endet.
  if [[ -n "$(tail -n 1 "$CLAUDE_NOTES")" ]]; then printf '\n' >>"$CLAUDE_NOTES"; fi
  claude_notes >>"$CLAUDE_NOTES"
  applied "Claude Code system notes (~/.claude/CLAUDE.md)"
}

# Nimmt ~/.local/bin in den PATH der Sitzung auf (gilt nach dem nächsten Anmelden).
apply_local_bin_path() {
  write_if_changed "$CODE_PATH_CONF" "PATH with ~/.local/bin" <<'EOF_PATH'
PATH=$HOME/.local/bin:${PATH}
EOF_PATH
}

# Alles aus Schritt 6.1 zusammen.
integrate_claude() {
  apply_local_bin_path
  apply_claude_code_launcher
  apply_claude_shortcuts
  apply_service_menu
  apply_claude_notes
}
