# Scintilla OS, Schritt 3: Kernel, Treiber, Bootloader und Systemdienste (Bereich "system").

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh system" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly PACMAN_CONF=/etc/pacman.conf
readonly PARALLEL_DOWNLOADS=10

readonly KERNEL_PACKAGES=(linux-zen linux-zen-headers linux-headers)

readonly GRUB_DEFAULTS=/etc/default/grub
readonly GRUB_CFG=/boot/grub/grub.cfg
readonly GRUB_TOP_KERNEL='"/boot/vmlinuz-linux-zen"'

readonly FIRMWARE_PACKAGES=(intel-ucode linux-firmware sof-firmware wireless-regdb)

readonly INTEL_GPU_PACKAGES=(mesa lib32-mesa vulkan-intel lib32-vulkan-intel intel-media-driver)

readonly NVIDIA_PACKAGES=(nvidia-open-dkms nvidia-utils lib32-nvidia-utils nvidia-settings nvidia-prime)
readonly NVIDIA_UNITS=(nvidia-suspend.service nvidia-hibernate.service nvidia-resume.service nvidia-powerd.service)

readonly SCX_SCHEDULER=scx_lavd

readonly REFLECTOR_CONF=/etc/xdg/reflector/reflector.conf
readonly REFLECTOR_OPTIONS='--country Germany
--protocol https
--latest 10
--sort rate
--save /etc/pacman.d/mirrorlist'
readonly MIRRORLIST=/etc/pacman.d/mirrorlist

readonly DESKTOP_SERVICE_PACKAGES=(bluez bluez-utils power-profiles-daemon python-gobject)
readonly DESKTOP_UNITS=(bluetooth.service power-profiles-daemon.service)

readonly FONT_PACKAGES=(noto-fonts noto-fonts-emoji noto-fonts-cjk)

readonly ZRAM_CONF=/etc/systemd/zram-generator.conf
readonly ZRAM_OPTIONS='[zram0]
zram-size = ram / 2
compression-algorithm = zstd'
# Hohe swappiness und page-cluster=0 sind die üblichen Werte für Swap im Arbeitsspeicher.
readonly ZRAM_SYSCTL_CONF=/etc/sysctl.d/99-scintilla-zram.conf
readonly ZRAM_SYSCTL='vm.swappiness = 180
vm.page-cluster = 0'

# Natürliches Scrollen auf dem Touchpad (Inhalt folgt den Fingern, wie unter Windows).
readonly TOUCHPAD_NATURAL_SCROLL=true
readonly INPUT_DEVICES=/proc/bus/input/devices

GRUB_CHANGED=0
SYSTEM_REBOOT_NEEDED=0

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Wahr, wenn eine Grafikkarte dieses Herstellers steckt (Hersteller-ID, Ordner nur für Tests).
has_gpu() {
  local dev
  for dev in "${2:-/sys/bus/pci/devices}"/*; do
    [[ -r "$dev/vendor" && -r "$dev/class" ]] || continue
    [[ "$(<"$dev/vendor")" == "0x$1" && "$(<"$dev/class")" == 0x03* ]] && return 0
  done
  return 1
}

# Wahr, wenn eine Nvidia-Grafikkarte steckt.
has_nvidia() { has_gpu 10de "$@"; }

# Wahr, wenn eine Intel-Grafikkarte steckt.
has_intel_gpu() { has_gpu 8086 "$@"; }

# Wahr, wenn GRUB der Bootloader ist.
has_grub() { [[ -f "$GRUB_CFG" ]]; }

# Wahr, wenn Secure Boot eingeschaltet ist.
secure_boot_enabled() {
  [[ $(od -An -t u1 /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c 2>/dev/null | awk '{print $NF}') == 1 ]]
}

# Wahr, wenn alle genannten Pakete installiert sind.
all_installed() {
  local pkg
  for pkg in "$@"; do is_installed "$pkg" || return 1; done
}

# Setzt einen Wert in /etc/default/grub und merkt vor, dass grub.cfg neu erzeugt wird.
set_grub_value() {
  set_conf_value "$GRUB_DEFAULTS" "$1" "$2"
  if ((CONF_CHANGED)); then GRUB_CHANGED=1; fi
}

# ── Schritt 3.1: multilib einschalten ────────────────────────────────────────

# Schaltet die Paketquelle multilib (32-Bit-Pakete) in pacman.conf ein.
enable_multilib() {
  local conf=${1:-$PACMAN_CONF}
  if grep -qx '\[multilib\]' "$conf"; then
    installed "multilib repository"
    return
  fi
  sudo sed -i '/^#\[multilib\]$/,/^#Include/ s/^#//' "$conf"
  grep -qx '\[multilib\]' "$conf" || die "Could not enable [multilib] in $conf. Enable it by hand."
  applied "multilib repository enabled"
  # -Syu statt -Sy: Arch unterstützt keine Teil-Updates.
  sudo pacman -Syu --noconfirm
}

# ── Schritt 3.2: pacman einstellen ───────────────────────────────────────────

# Schaltet in pacman.conf Farbe und parallele Downloads ein.
tune_pacman() {
  # shortcut: ändert nur vorhandene (auch auskommentierte) Zeilen, wie sie in der pacman.conf von Arch stehen; fehlt eine Zeile ganz, bleibt sie aus und die Meldung "Applied" kommt bei jedem Lauf.
  local conf=${1:-$PACMAN_CONF} downloads="ParallelDownloads = $PARALLEL_DOWNLOADS"
  if grep -qx 'Color' "$conf"; then
    installed "pacman: Color"
  else
    sudo sed -i 's/^#Color$/Color/' "$conf"
    applied "pacman: Color"
  fi
  if grep -qxF "$downloads" "$conf"; then
    installed "pacman: $downloads"
  else
    sudo sed -i -E "s/^#?ParallelDownloads.*/$downloads/" "$conf"
    applied "pacman: $downloads"
  fi
}

# ── Schritt 3.3: Zen-Kernel installieren ─────────────────────────────────────

# Installiert den Zen-Kernel und macht ihn zum obersten GRUB-Eintrag.
install_kernel() {
  if ! all_installed "${KERNEL_PACKAGES[@]}"; then GRUB_CHANGED=1 SYSTEM_REBOOT_NEEDED=1; fi
  install_packages "${KERNEL_PACKAGES[@]}"
  if has_grub; then set_grub_value GRUB_TOP_LEVEL "$GRUB_TOP_KERNEL"; fi
}

# ── Schritt 3.4: Microcode und Firmware installieren ─────────────────────────

# Installiert Microcode und Firmware.
install_firmware() {
  if ! is_installed intel-ucode; then GRUB_CHANGED=1 SYSTEM_REBOOT_NEEDED=1; fi
  install_packages "${FIRMWARE_PACKAGES[@]}"
}

# ── Schritt 3.5: Intel-Grafik einrichten ─────────────────────────────────────

# Installiert die Intel-Grafikpakete, wenn eine Intel-Karte steckt.
install_intel_graphics() {
  if ! has_intel_gpu; then
    log "No Intel GPU found, skipping Intel graphics packages"
    return
  fi
  install_packages "${INTEL_GPU_PACKAGES[@]}"
}

# ── Schritt 3.6: Nvidia-Treiber einrichten ───────────────────────────────────

# Nimmt kms aus den HOOKS und baut das initramfs neu, weil sonst nouveau den Nvidia-Treiber blockiert.
remove_kms_hook() {
  local conf=${1:-/etc/mkinitcpio.conf}
  if ! grep -qE '^HOOKS=.*\bkms\b' "$conf"; then
    installed "mkinitcpio: no kms hook"
    return
  fi
  sudo sed -i -E '/^HOOKS=/ s/ ?\bkms\b//' "$conf"
  sudo mkinitcpio -P
  SYSTEM_REBOOT_NEEDED=1
  applied "mkinitcpio: kms hook removed, initramfs rebuilt"
}

# Installiert den Nvidia-Treiber und aktiviert seine Dienste, wenn eine Nvidia-Karte steckt.
install_nvidia() {
  local unit
  if ! has_nvidia; then
    log "No Nvidia GPU found, skipping driver"
    return
  fi
  if ! all_installed "${NVIDIA_PACKAGES[@]}"; then SYSTEM_REBOOT_NEEDED=1; fi
  install_packages "${NVIDIA_PACKAGES[@]}"
  remove_kms_hook
  # Ohne --now: Die Dienste brauchen den geladenen Treiber, also erst nach dem Neustart.
  for unit in "${NVIDIA_UNITS[@]}"; do enable_unit "$unit"; done
}

# ── Schritt 3.7: Scheduler scx_lavd einrichten ───────────────────────────────

# Installiert scx-scheds und stellt scx_lavd als Scheduler ein.
install_scheduler() {
  install_packages scx-scheds
  set_conf_value /etc/default/scx SCX_SCHEDULER "$SCX_SCHEDULER"
  if ((CONF_CHANGED)); then SYSTEM_REBOOT_NEEDED=1; fi
  enable_unit scx.service
}

# ── Schritt 3.8: Spiegelserver einrichten ────────────────────────────────────

# Richtet reflector für die schnellsten deutschen Spiegelserver ein (Wurzelordner nur für Tests).
setup_mirrors() {
  local conf=${1:-}$REFLECTOR_CONF list=${1:-}$MIRRORLIST refresh=0
  install_packages reflector
  if [[ -f "$conf" && "$(<"$conf")" == "$REFLECTOR_OPTIONS" ]]; then
    installed "Mirror settings (reflector.conf)"
  else
    printf '%s\n' "$REFLECTOR_OPTIONS" | sudo tee "$conf" >/dev/null
    applied "Mirror settings (reflector.conf)"
    refresh=1
  fi
  enable_unit reflector.timer --now
  # Der Timer läuft nur wöchentlich: Bis dahin bliebe die Liste aus der Installation stehen.
  grep -q 'generated by Reflector' "$list" 2>/dev/null || refresh=1
  ((refresh)) || return 0
  log "Refreshing the mirror list with reflector, this can take a minute"
  if sudo systemctl start reflector.service; then
    applied "Mirror list refreshed (reflector)"
  else
    log "Could not refresh the mirror list (no network?). Try later: sudo systemctl start reflector.service"
  fi
}

# ── Schritt 3.9: Windows ins GRUB-Menü holen ─────────────────────────────────

# Installiert efibootmgr (für "scintilla-power reboot-windows") und os-prober, damit Windows im GRUB-Menü erscheint.
setup_os_prober() {
  install_packages efibootmgr
  has_grub || return 0
  if ! is_installed os-prober; then GRUB_CHANGED=1; fi
  install_packages os-prober
  set_grub_value GRUB_DISABLE_OS_PROBER false
}

# ── Schritt 3.10: Bluetooth und Energieprofile ───────────────────────────────

# Installiert und startet Bluetooth und Energieprofile.
install_desktop_services() {
  local unit
  install_packages "${DESKTOP_SERVICE_PACKAGES[@]}"
  for unit in "${DESKTOP_UNITS[@]}"; do enable_unit "$unit" --now; done
}

# ── Schritt 3.11: Firewall einschalten ───────────────────────────────────────

# Installiert ufw und sperrt eingehende Verbindungen, ausgehende bleiben frei (Wurzelordner nur für Tests).
setup_firewall() {
  local defaults=${1:-}/etc/default/ufw conf=${1:-}/etc/ufw/ufw.conf
  install_packages ufw
  if grep -qx 'DEFAULT_INPUT_POLICY="DROP"' "$defaults" 2>/dev/null && grep -qx 'DEFAULT_OUTPUT_POLICY="ACCEPT"' "$defaults" 2>/dev/null; then
    installed "Firewall defaults (deny incoming, allow outgoing)"
  else
    sudo ufw default deny incoming >/dev/null
    sudo ufw default allow outgoing >/dev/null
    applied "Firewall defaults (deny incoming, allow outgoing)"
  fi
  if grep -qx 'ENABLED=yes' "$conf" 2>/dev/null; then
    installed "Firewall (ufw)" enabled
  else
    # --force: ohne Rückfrage, das Skript läuft nicht über SSH.
    sudo ufw --force enable >/dev/null
    applied "Firewall enabled (ufw)"
  fi
  enable_unit ufw.service --now
}

# ── Schritt 3.12: Schriften installieren ─────────────────────────────────────

# Installiert die Schriften.
install_fonts() { install_packages "${FONT_PACKAGES[@]}"; }

# ── Schritt 3.13: zram einrichten ────────────────────────────────────────────

# Richtet Swap im komprimierten Arbeitsspeicher ein: halber RAM, zstd, passende sysctl-Werte (Wurzelordner nur für Tests).
setup_zram() {
  local root=${1:-} before=$COUNT_INSTALLING
  install_packages zram-generator
  printf '%s\n' "$ZRAM_OPTIONS" | install_if_changed "$root$ZRAM_CONF" 644 "zram settings (zram-generator.conf)"
  printf '%s\n' "$ZRAM_SYSCTL" | install_if_changed "$root$ZRAM_SYSCTL_CONF" 644 "zram sysctl values (99-scintilla-zram.conf)"
  if ((COUNT_INSTALLING != before)); then
    SYSTEM_REBOOT_NEEDED=1
    log "zram: the new settings are active after a reboot"
  fi
}

# ── Schritt 3.14: btrfs-Kompression einschalten ──────────────────────────────

# Hängt compress=zstd:1 an alle btrfs-Einträge der fstab an, die noch keine Kompression haben.
enable_btrfs_compression() {
  local fstab=${1:-/etc/fstab}
  if ! awk '$1 !~ /^#/ && $3 == "btrfs" {f=1} END {exit !f}' "$fstab"; then
    log "No btrfs entries in $fstab, skipping compression"
    return
  fi
  if ! awk '$1 !~ /^#/ && $3 == "btrfs" && $4 !~ /compress/ {f=1} END {exit !f}' "$fstab"; then
    installed "btrfs compression"
    return
  fi
  sudo sed -i -E '/^[^#[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+btrfs[[:space:]]/ { /compress/! s/([[:space:]]btrfs[[:space:]]+)([^[:space:]]+)/\1\2,compress=zstd:1/ }' "$fstab"
  SYSTEM_REBOOT_NEEDED=1
  applied "btrfs compression (zstd:1, new files only)"
}

# ── Schritt 3.15: btrfs ohne Zugriffszeiten ──────────────────────────────────

# Setzt noatime in allen btrfs-Einträgen der fstab (statt relatime); die alte Datei bleibt als .scintilla.bak daneben.
enable_btrfs_noatime() {
  local fstab=${1:-/etc/fstab} backup
  backup=$fstab.scintilla.bak
  if ! awk '$1 !~ /^#/ && $3 == "btrfs" && ($4 ~ /(^|,)relatime(,|$)/ || $4 !~ /atime/) {f=1} END {exit !f}' "$fstab"; then
    installed "btrfs noatime"
    return
  fi
  sudo cp -p "$fstab" "$backup"
  sudo sed -i -E '/^[^#[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+btrfs[[:space:]]/ {
    s/([[:space:]]btrfs[[:space:]]+([^[:space:]]*,)?)relatime(,|[[:space:]])/\1noatime\3/
    /atime/! s/([[:space:]]btrfs[[:space:]]+)([^[:space:]]+)/\1\2,noatime/
  }' "$fstab"
  if ! findmnt --verify --tab-file "$fstab" >/dev/null 2>&1; then
    sudo cp -p "$backup" "$fstab"
    log "Not changing $fstab: findmnt --verify reports errors with noatime. Check with: findmnt --verify"
    return
  fi
  SYSTEM_REBOOT_NEEDED=1
  applied "btrfs noatime (active after a reboot, backup: $backup)"
}

# ── Schritt 3.16: Touchpad einstellen ────────────────────────────────────────

# Gibt die Touchpads als "Vendor|Product|Name" aus (Kennungen hexadezimal, wie im Kernel).
list_touchpads() {
  awk 'BEGIN { RS = "" } /N: Name="[^"]*[Tt]ouch[Pp]ad/ {
    match($0, /Vendor=[0-9a-fA-F]+/); v = substr($0, RSTART + 7, RLENGTH - 7)
    match($0, /Product=[0-9a-fA-F]+/); p = substr($0, RSTART + 8, RLENGTH - 8)
    match($0, /N: Name="[^"]*"/); n = substr($0, RSTART + 9, RLENGTH - 10)
    print v "|" p "|" n
  }' "$1"
}

# Schaltet natürliches Scrollen für alle Touchpads in den KDE-Eingabeeinstellungen ein.
setup_touchpad() {
  local devices=${1:-$INPUT_DEVICES} vendor product name found=0
  local -a group
  while IFS='|' read -r vendor product name; do
    found=1
    # KWin führt Geräte unter Vendor und Product als Dezimalzahl.
    group=(--file kcminputrc --group Libinput --group "$((16#$vendor))" --group "$((16#$product))" --group "$name")
    if [[ "$(kreadconfig6 "${group[@]}" --key NaturalScroll)" == "$TOUCHPAD_NATURAL_SCROLL" ]]; then
      installed "Touchpad natural scrolling ($name)"
      continue
    fi
    kwriteconfig6 "${group[@]}" --key NaturalScroll "$TOUCHPAD_NATURAL_SCROLL"
    applied "Touchpad natural scrolling ($name, after the next login)"
  done < <(list_touchpads "$devices")
  ((found)) || log "No touchpad found, skipping natural scrolling"
}

# ── Schritt 3.17: GRUB-Menü neu erzeugen ─────────────────────────────────────

# Erzeugt grub.cfg neu, wenn sich etwas geändert hat.
update_grub() {
  if ! has_grub; then
    log "GRUB is not the bootloader (no $GRUB_CFG), skipping GRUB settings"
    return
  fi
  if ((GRUB_CHANGED)) || [[ "$GRUB_DEFAULTS" -nt "$GRUB_CFG" ]]; then
    sudo grub-mkconfig -o "$GRUB_CFG"
    SYSTEM_REBOOT_NEEDED=1
    applied "GRUB menu regenerated"
  else
    installed "GRUB menu"
  fi
}
