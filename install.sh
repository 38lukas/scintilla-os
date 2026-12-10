#!/usr/bin/env bash
# Scintilla OS Installer: macht aus einem frischen Arch Linux mit KDE Plasma Scintilla OS.
# Darf mehrfach laufen: jeder Schritt prüft zuerst und überspringt, was schon erledigt ist.
#
# Aufruf: bash install.sh            alles einrichten
#         bash install.sh <bereich>… nur diese Bereiche: base, debloat, claude, entertainment
# Die Schritte selbst stehen in steps/, gemeinsame Hilfsfunktionen in lib/common.sh.

# Abbrechen bei Fehlern (-e), unbekannten Variablen (-u) und Fehlern in Pipes (pipefail).
set -euo pipefail
# Der letzte Befehl einer Pipe läuft in dieser Shell (z. B. "sed … | install_if_changed"), damit die Zähler für "Result" stimmen.
shopt -s lastpipe

# ── Einstellungen ────────────────────────────────────────────────────────────

# Ordner, in dem dieses Skript liegt (dort liegen auch lib/ und steps/).
readonly SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Alle Bereiche in der Reihenfolge, in der sie laufen.
# Portierung auf Arch: snapshots, gaming, apps, theme, desktop und icons folgen in späteren Schritten.
# Ihre Dateien in steps/ werden unten noch eingebunden (das definiert nur Funktionen), laufen aber nicht.
readonly AREAS=(base debloat claude entertainment)
# Überschriften der Bereiche in der Ausgabe.
declare -rA AREA_TITLES=(
  [base]="Base packages" [debloat]=Debloat [claude]=Claude [entertainment]=Entertainment
)
# Bereiche, die dieser Lauf ausführt (setzt main aus den Argumenten).
SELECTED_AREAS=()

# ── Dateien einbinden ────────────────────────────────────────────────────────

# shellcheck source=lib/common.sh
. "$SCRIPT_DIR/lib/common.sh"
# Alle Schritte; der Glob sortiert 01 … 10 in der richtigen Reihenfolge.
for step in "$SCRIPT_DIR"/steps/*.sh; do
  # shellcheck source=/dev/null
  . "$step"
done

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Wahr, wenn das erste Argument unter den übrigen vorkommt.
contains() {
  local needle=$1 item
  shift
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

# Wahr, wenn der Bereich in diesem Lauf ausgeführt wird.
selected() { contains "$1" "${SELECTED_AREAS[@]}"; }

# Führt die Schritte eines Bereichs aus.
run_area() {
  case $1 in
    base)
      install_base_packages
      install_paru
      ;;
    debloat) remove_bloat ;;
    claude)
      install_claude_desktop
      install_claude_code
      integrate_claude
      ;;
    entertainment)
      install_chrome
      install_web_apps
      ;;
  esac
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

main() {
  local area os='' areas
  # Kopfzeile: Systemname (falls lesbar) und was dieser Lauf macht.
  if [[ -r /etc/os-release ]]; then os=$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-}"); fi
  if (($# == 0)); then
    areas="all areas"
  else
    printf -v areas '%s, ' "$@"
    areas=${areas%, }
  fi
  rule "Scintilla Install" "${os:+$os · }$areas"

  # Ohne Argumente alle Bereiche, sonst nur die genannten. Unbekannte Namen brechen ab, bevor etwas passiert.
  if (($# == 0)); then
    SELECTED_AREAS=("${AREAS[@]}")
  else
    SELECTED_AREAS=("$@")
  fi
  for area in "${SELECTED_AREAS[@]}"; do
    contains "$area" "${AREAS[@]}" || die "Unknown area: '$area'. Valid areas: ${AREAS[*]}"
  done

  # Das System wird immer geprüft (der Name steht schon in der Kopfzeile). Danach laufen die gewählten Bereiche in fester Reihenfolge.
  check_system
  for area in "${AREAS[@]}"; do
    if selected "$area"; then
      section "${AREA_TITLES[$area]}"
      run_area "$area"
    fi
  done

  # Ergebnis und nächste Schritte, nur für die Bereiche, die gelaufen sind.
  section Result
  result_line
  if selected claude; then
    next_step "Log out and back in: this activates the shortcuts Meta+C (Claude) and Meta+Shift+C (Claude Code) and puts 'claude' on the PATH."
    next_step "Then run 'claude' to sign in."
  fi
}

main "$@"
