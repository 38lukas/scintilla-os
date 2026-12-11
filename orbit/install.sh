#!/usr/bin/env bash
# Scintilla Orbit: installiert das Dashboard für den aktuellen Benutzer, ohne sudo.
# Aufruf: bash install.sh
# Entfernen: rm -r ~/.local/share/scintilla-orbit ~/.local/bin/scintilla-orbit \
#   ~/.local/share/applications/scintilla-orbit.desktop ~/.local/share/icons/hicolor/scalable/apps/scintilla-orbit.svg
set -euo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
readonly SCRIPT_DIR
readonly DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
readonly APP_DIR="$DATA_HOME/scintilla-orbit"
readonly BIN_FILE="$HOME/.local/bin/scintilla-orbit"
readonly DESKTOP_FILE="$DATA_HOME/applications/scintilla-orbit.desktop"
readonly ICON_FILE="$DATA_HOME/icons/hicolor/scalable/apps/scintilla-orbit.svg"
# Was nach APP_DIR kopiert wird.
readonly APP_PARTS=(scintilla_orbit data)

if [[ -t 1 ]]; then
  readonly C_ACCENT=$'\033[1;38;2;226;121;78m' C_GREEN=$'\033[1;38;2;169;188;133m'
  readonly C_RED=$'\033[1;38;2;224;108;117m' C_DIM=$'\033[38;2;107;101;96m' C_RESET=$'\033[0m'
else
  readonly C_ACCENT='' C_GREEN='' C_RED='' C_DIM='' C_RESET=''
fi

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Statuszeile: [Wort] Text (Farbe, Wort, Text).
status() { printf '%s%-13s%s%s\n' "$1" "[$2]" "$C_RESET" "$3"; }

# Gibt eine Fehlermeldung aus und bricht ab.
fail() { status "$C_RED" Error "$*" >&2; exit 1; }

# Schreibt stdin in eine Datei, nur wenn sich der Inhalt ändert (Ziel, Rechte, Name).
write_if_changed() {
  local target=$1 mode=$2 name=$3 tmp
  tmp=$(mktemp)
  cat >"$tmp"
  if [[ -f "$target" ]] && cmp -s "$tmp" "$target"; then
    rm -f "$tmp"
    status "$C_DIM" Unchanged "$name"
    return
  fi
  mkdir -p "$(dirname "$target")"
  install -m "$mode" "$tmp" "$target"
  rm -f "$tmp"
  status "$C_GREEN" Installed "$name"
}

# ── Schritt 1: Voraussetzungen ───────────────────────────────────────────────

# Bricht ab, wenn Python 3 oder PySide6 fehlt; psutil ist optional.
check_requirements() {
  [[ $EUID -ne 0 ]] || fail "Run as your normal user, not with sudo."
  command -v python3 >/dev/null 2>&1 || fail "python3 not found. Install it with: sudo pacman -S python"
  python3 -c 'import PySide6.QtQuick' 2>/dev/null || fail "PySide6 is missing. Install it with: sudo pacman -S pyside6"
  python3 -c 'import psutil' 2>/dev/null \
    || status "$C_DIM" Info "python-psutil is missing, system values stay limited (sudo pacman -S python-psutil)"
  command -v konsole >/dev/null 2>&1 || status "$C_DIM" Info "Konsole not found, \"Ask Claude\" cannot open a terminal"
}

# ── Schritt 2: Programm kopieren ─────────────────────────────────────────────

# Kopiert das Paket nach ~/.local/share/scintilla-orbit, nur wenn sich etwas geändert hat.
install_app() {
  local part changed=false tmp
  mkdir -p "$DATA_HOME"
  for part in "${APP_PARTS[@]}"; do
    if ! diff -rq -x __pycache__ "$SCRIPT_DIR/$part" "$APP_DIR/$part" >/dev/null 2>&1; then changed=true; fi
  done
  if ! $changed; then
    status "$C_DIM" Unchanged "Program files ($APP_DIR)"
    return
  fi
  # Erst daneben aufbauen, dann tauschen: Ein Abbruch lässt nie eine halbe Fassung zurück.
  tmp=$(mktemp -d "$DATA_HOME/.scintilla-orbit.XXXXXX")
  for part in "${APP_PARTS[@]}"; do cp -r "$SCRIPT_DIR/$part" "$tmp/"; done
  find "$tmp" -name __pycache__ -type d -prune -exec rm -r {} +
  rm -rf "$APP_DIR"
  mv "$tmp" "$APP_DIR"
  status "$C_GREEN" Installed "Program files ($APP_DIR)"
}

# ── Schritt 3: Starter, Menüeintrag und Symbol ───────────────────────────────

# Legt Starter, .desktop-Datei (mit vollem Pfad) und Symbol an.
install_launcher() {
  write_if_changed "$BIN_FILE" 755 "Launcher ($BIN_FILE)" <"$SCRIPT_DIR/bin/scintilla-orbit"
  sed -e "s|^Exec=scintilla-orbit|Exec=$BIN_FILE|" -e "s|^TryExec=.*|TryExec=$BIN_FILE|" "$SCRIPT_DIR/data/scintilla-orbit.desktop" \
    | write_if_changed "$DESKTOP_FILE" 644 "App menu entry"
  write_if_changed "$ICON_FILE" 644 "Icon" <"$SCRIPT_DIR/data/scintilla-orbit.svg"
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q "$(dirname "$DESKTOP_FILE")" 2>/dev/null || true
  fi
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

printf '%s── Scintilla Orbit ──%s\n' "$C_ACCENT" "$C_RESET"
check_requirements
install_app
install_launcher
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) status "$C_DIM" Info "$HOME/.local/bin is not in PATH; the app menu entry works anyway" ;;
esac
status "$C_GREEN" Done "Start Scintilla Orbit from the app menu or with: scintilla-orbit"
