#!/usr/bin/env bash
# Scintilla OS Installer: macht aus einem frischen Arch Linux mit KDE Plasma Scintilla OS.

set -euo pipefail
# lastpipe: "… | write_if_changed" läuft in dieser Shell, sonst stimmen die Zähler für "Result" nicht.
shopt -s lastpipe

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

readonly AREAS=(base system snapshots debloat claude apps gaming theme)
declare -rA AREA_TITLES=(
  [base]="Base packages" [system]=System [snapshots]=Snapshots [debloat]=Debloat [claude]=Claude [apps]=Apps [gaming]=Gaming [theme]=Theme
)
SELECTED_AREAS=()

# ── Dateien einbinden ────────────────────────────────────────────────────────

# shellcheck source=lib/common.sh
. "$SCRIPT_DIR/lib/common.sh"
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
    system)
      enable_multilib
      tune_pacman
      install_kernel
      install_firmware
      install_intel_graphics
      install_nvidia
      install_scheduler
      setup_mirrors
      setup_os_prober
      install_desktop_services
      setup_firewall
      install_fonts
      setup_zram
      enable_btrfs_compression
      enable_btrfs_noatime
      setup_touchpad
      # Läuft auch "snapshots", erzeugt erst dieser Bereich grub.cfg neu, damit es nur einmal passiert.
      selected snapshots || update_grub
      ;;
    snapshots)
      setup_snapshots
      install_snapshot_command
      update_grub
      ;;
    debloat)
      keep_packages
      remove_plasma_meta
      remove_bloat
      report_orphans
      ;;
    claude)
      install_claude_desktop
      install_claude_code
      integrate_claude
      ;;
    apps)
      install_aur_apps
      install_app_packages
      install_web_apps
      install_scintilla_apps
      ;;
    gaming)
      install_gaming_packages
      install_heroic
      join_gamemode_group
      setup_nvidia_launchers
      install_proton_ge
      ;;
    theme)
      install_theme_packages
      apply_theme
      install_login_theme_files
      ;;
  esac
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

# Prüft die Argumente und führt die gewählten Bereiche aus.
main() {
  local area os='' areas
  if [[ -r /etc/os-release ]]; then os=$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-}"); fi
  if [[ "${1:-}" == reset-theme ]]; then
    areas="reset theme"
  elif (($# == 0)); then
    areas="all areas"
  else
    printf -v areas '%s, ' "$@"
    areas=${areas%, }
  fi
  rule "Scintilla Install" "${os:+$os · }$areas"

  if [[ "${1:-}" == reset-theme ]]; then
    check_system
    section "Reset theme"
    reset_theme
    remove_login_theme_files
    section Result
    result_line
    if ((COUNT_APPLIED > 0)); then
      next_step "Log out and back in: fonts and app icons return to the Plasma defaults everywhere after that."
      next_step "Login screen: System Settings > Login Screen > Reset to Default Settings."
    fi
    return
  fi
  if (($# == 0)); then
    SELECTED_AREAS=("${AREAS[@]}")
  else
    SELECTED_AREAS=("$@")
  fi
  for area in "${SELECTED_AREAS[@]}"; do
    contains "$area" "${AREAS[@]}" || die "Unknown area: '$area'. Valid areas: ${AREAS[*]}"
  done

  check_system
  snapshot_before_install
  for area in "${AREAS[@]}"; do
    if selected "$area"; then
      section "${AREA_TITLES[$area]}"
      run_area "$area"
    fi
  done

  section Result
  result_line
  if ((SYSTEM_REBOOT_NEEDED)); then next_step "Reboot to load the new kernel, drivers and boot settings."; fi
  if selected system; then
    if has_nvidia && secure_boot_enabled; then
      next_step "Disable Secure Boot in the BIOS: the DKMS-built Nvidia module is unsigned and will not load with it."
    fi
  fi
  if ((CLAUDE_RELOGIN_NEEDED)); then
    next_step "Log out and back in: this activates the shortcuts Meta+C (Claude) and Meta+Shift+C (Claude Code) and puts 'claude' on the PATH."
  fi
  if ((CLAUDE_SIGN_IN_NEEDED)); then next_step "Run 'claude' in a terminal to sign in."; fi
  if selected gaming; then
    if ((GAMING_RELOGIN_NEEDED)); then
      next_step "Log out and back in: this activates your membership in the gamemode group."
    fi
    next_step "Start Steam and enable Steam Play (Proton) for all titles under Settings > Compatibility."
    next_step "Tip: set a game's Steam launch options to 'gamemoderun mangohud %command%' for GameMode and the FPS overlay."
  fi
  if ((THEME_RELOGIN_NEEDED)); then
    next_step "Log out and back in: fonts, cursor and app icons apply everywhere after that."
  fi
  if ((THEME_RELOGIN_NEEDED || LOGIN_THEME_CHANGED)); then
    next_step "Login screen: System Settings > Login Screen > Apply Plasma Settings… (colors, cursor, fonts)."
  fi
}

main "$@"
