# Scintilla OS, Schritt 7: Theme anwenden (Bereich "theme").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Schritt 7: Theme anwenden ────────────────────────────────────────────────

# Der Look selbst steht in theme.sh im Hauptordner (SCRIPT_DIR setzt install.sh).
apply_theme() {
  log "Applying the Scintilla look"
  bash "$SCRIPT_DIR/theme.sh"
}
