#!/usr/bin/env bash
# Scintilla OS Installer: macht aus einem frischen Ubuntu 26.04 Scintilla OS.
# Darf mehrfach laufen: jeder Schritt prüft zuerst und überspringt, was schon erledigt ist.
#
# Aufruf: bash install.sh            alles einrichten
#         bash install.sh <bereich>… nur diese Bereiche: base, snapshots, debloat, claude, gaming, apps, theme, icons, entertainment
#         bash install.sh reset-theme  Look zurück auf Ubuntus Standard
# Die Schritte selbst stehen in steps/, gemeinsame Hilfsfunktionen in lib/common.sh.

# Abbrechen bei Fehlern (-e), unbekannten Variablen (-u) und Fehlern in Pipes (pipefail).
set -euo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

# Ordner, in dem dieses Skript liegt (dort liegen auch lib/ und steps/).
readonly SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Alle Bereiche in der Reihenfolge, in der sie laufen.
readonly AREAS=(base snapshots debloat claude gaming apps theme icons entertainment)
# Überschriften der Bereiche in der Ausgabe.
declare -rA AREA_TITLES=(
  [base]="Base packages" [snapshots]=Snapshots [debloat]=Debloat [claude]=Claude [gaming]=Gaming [apps]=Apps [theme]=Theme [icons]=Icons [entertainment]=Entertainment
)
# Bereiche, die dieser Lauf ausführt (setzt main aus den Argumenten).
SELECTED_AREAS=()

# ── Dateien einbinden ────────────────────────────────────────────────────────

# shellcheck source=lib/common.sh
. "$SCRIPT_DIR/lib/common.sh"
# shellcheck source=steps/01-system.sh
. "$SCRIPT_DIR/steps/01-system.sh"
# shellcheck source=steps/02-debloat.sh
. "$SCRIPT_DIR/steps/02-debloat.sh"
# shellcheck source=steps/03-claude.sh
. "$SCRIPT_DIR/steps/03-claude.sh"
# shellcheck source=steps/04-gaming.sh
. "$SCRIPT_DIR/steps/04-gaming.sh"
# shellcheck source=steps/05-apps.sh
. "$SCRIPT_DIR/steps/05-apps.sh"
# shellcheck source=steps/06-theme.sh
. "$SCRIPT_DIR/steps/06-theme.sh"
# shellcheck source=steps/07-entertainment.sh
. "$SCRIPT_DIR/steps/07-entertainment.sh"
# shellcheck source=steps/08-snapshots.sh
. "$SCRIPT_DIR/steps/08-snapshots.sh"
# shellcheck source=steps/09-icons.sh
. "$SCRIPT_DIR/steps/09-icons.sh"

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
    base) install_base_packages ;;
    snapshots)
      install_timeshift
      configure_timeshift
      install_snapshot_helper
      install_apt_snapshot_hook
      install_snapshot_launcher
      ;;
    debloat) remove_bloat ;;
    claude)
      install_claude_desktop
      install_claude_code
      integrate_claude
      ;;
    gaming)
      enable_i386
      install_nvidia_driver
      install_steam
      install_heroic
      install_prime_run
      install_gaming_snaps
      ;;
    apps)
      install_app_packages
      install_app_snaps
      apply_app_shortcuts
      set_app_folders
      install_updates_helper
      install_install_launcher
      ;;
    theme) apply_theme ;;
    icons)
      apply_app_icons
      apply_start_icon
      apply_folder_color
      ;;
    entertainment) install_web_apps ;;
  esac
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

main() {
  local area
  # Nur den Look zurücksetzen und beenden.
  if [[ "${1:-}" == reset-theme ]]; then
    section System
    check_system
    section "Reset theme"
    reset_theme
    return
  fi
  # Ohne Argumente alle Bereiche, sonst nur die genannten. Unbekannte Namen brechen ab, bevor etwas passiert.
  if (($# == 0)); then
    SELECTED_AREAS=("${AREAS[@]}")
  else
    SELECTED_AREAS=("$@")
  fi
  for area in "${SELECTED_AREAS[@]}"; do
    contains "$area" "${AREAS[@]}" || die "Unknown area: '$area'. Valid areas: ${AREAS[*]}"
  done

  # Das System wird immer geprüft. Danach laufen die gewählten Bereiche in fester Reihenfolge.
  section System
  check_system
  # Vor jeder Änderung ein Schnappschuss, sobald der Bereich snapshots eingerichtet ist. Fehler brechen nicht ab.
  if [[ -x "$SNAPSHOT_HELPER" ]]; then
    sudo "$SNAPSHOT_HELPER" "before install.sh" || log "Snapshot failed, continuing without it"
  fi
  for area in "${AREAS[@]}"; do
    if selected "$area"; then
      section "${AREA_TITLES[$area]}"
      run_area "$area"
    fi
  done

  # Schlussmeldungen nur für die Bereiche, die gelaufen sind.
  section Done
  local msg=Done.
  if selected theme; then
    msg+=" Close and reopen the terminal and apps to see the new look. Log out and back in for new GNOME extensions."
  fi
  if selected claude; then
    msg+=" Then run 'claude' to sign in."
  fi
  log "$msg"
  if [[ "$NVIDIA_DRIVER_NEW" == true ]]; then
    log "Reboot to load the Nvidia driver."
  fi
  if selected gaming; then
    log "Then start Steam and enable Steam Play (Proton) for all titles under Settings > Compatibility."
    log "Tip: set a game's Steam launch options to 'prime-run gamemoderun mangohud %command%' for Nvidia GPU, GameMode and FPS overlay."
  fi
}

main "$@"
