# Scintilla OS, Schritt 3: Kernel, Treiber, Bootloader und Systemdienste für den Gaming-Laptop (Bereich "system").
# Nur offizielle Arch-Pakete (core, extra, multilib), nichts aus dem AUR.
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# pacman: farbige Ausgabe und so viele Downloads gleichzeitig.
# Rückgängig: in /etc/pacman.conf "Color" auskommentieren und "ParallelDownloads = 5" setzen.
# multilib (32-Bit-Pakete für Steam und lib32-*) rückgängig: die Zeilen "[multilib]" und "Include" darunter auskommentieren.
readonly PACMAN_CONF=/etc/pacman.conf
readonly PARALLEL_DOWNLOADS=10

# Zen-Kernel (auf Reaktionszeit abgestimmt) samt Headern. Die Header beider Kernel braucht DKMS, um das
# Nvidia-Modul zu bauen. Der Standard-Kernel "linux" bleibt als Ausweichlösung im GRUB-Menü.
# Rückgängig: sudo pacman -Rns linux-zen linux-zen-headers linux-headers
readonly KERNEL_PACKAGES=(linux-zen linux-zen-headers linux-headers)

# GRUB: Zen-Kernel als oberster Eintrag (GRUB_TOP_LEVEL, ab GRUB 2.12) und Windows im Menü (os-prober).
# Rückgängig: die Zeilen GRUB_TOP_LEVEL und GRUB_DISABLE_OS_PROBER in /etc/default/grub löschen,
# dann sudo grub-mkconfig -o /boot/grub/grub.cfg
readonly GRUB_DEFAULTS=/etc/default/grub
readonly GRUB_CFG=/boot/grub/grub.cfg
readonly GRUB_TOP_KERNEL='"/boot/vmlinuz-linux-zen"'

# Microcode für die Intel-CPU, Geräte-Firmware und sof-firmware (Lautsprecher und Mikrofon des Laptops).
readonly FIRMWARE_PACKAGES=(intel-ucode linux-firmware sof-firmware)

# Intel-Grafik: Mesa und Vulkan (auch 32 Bit für Spiele) und Video-Beschleunigung (VA-API).
readonly INTEL_GPU_PACKAGES=(mesa lib32-mesa vulkan-intel lib32-vulkan-intel intel-media-driver)

# Nvidia: Die RTX 5060 (Blackwell) läuft nur mit dem offenen Kernel-Modul. Die DKMS-Variante baut es für
# linux-zen und linux. nvidia-prime bringt prime-run mit (Spiel auf der Nvidia-Karte starten).
# Rückgängig: sudo pacman -Rns nvidia-open-dkms nvidia-utils lib32-nvidia-utils nvidia-settings nvidia-prime,
# "kms" wieder in HOOKS in /etc/mkinitcpio.conf eintragen, dann sudo mkinitcpio -P
readonly NVIDIA_PACKAGES=(nvidia-open-dkms nvidia-utils lib32-nvidia-utils nvidia-settings nvidia-prime)
# Die ersten drei sichern den Grafikspeicher über Standby und Ruhezustand, nvidia-powerd regelt Dynamic Boost.
# Rückgängig: sudo systemctl disable <dienst>
readonly NVIDIA_UNITS=(nvidia-suspend.service nvidia-hibernate.service nvidia-resume.service nvidia-powerd.service)

# CPU-Scheduler scx_lavd (sched_ext, für Spiele gebaut). Das Paket scx-scheds bringt scx.service mit,
# der den Scheduler aus /etc/default/scx startet. Rückgängig: sudo systemctl disable --now scx.service
readonly SCX_SCHEDULER=scx_lavd

# Spiegelserver: reflector wählt wöchentlich (reflector.timer) die schnellsten deutschen Server aus.
# Rückgängig: sudo systemctl disable --now reflector.timer
readonly REFLECTOR_CONF=/etc/xdg/reflector/reflector.conf
readonly REFLECTOR_OPTIONS='--country Germany
--protocol https
--latest 10
--sort rate
--save /etc/pacman.d/mirrorlist'

# Bluetooth und Energieprofile (der Schalter in KDE braucht power-profiles-daemon).
# Rückgängig: sudo systemctl disable --now bluetooth.service power-profiles-daemon.service
readonly DESKTOP_SERVICE_PACKAGES=(bluez bluez-utils power-profiles-daemon)
readonly DESKTOP_UNITS=(bluetooth.service power-profiles-daemon.service)

# Schriften: Noto deckt fast alle Sprachen ab, dazu Emoji und Chinesisch/Japanisch/Koreanisch.
readonly FONT_PACKAGES=(noto-fonts noto-fonts-emoji noto-fonts-cjk)

# 1, wenn dieser Lauf /etc/default/grub geändert oder einen Kernel installiert hat: dann wird grub.cfg neu erzeugt.
GRUB_CHANGED=0
# 1, wenn dieser Lauf Kernel, Treiber, initramfs oder GRUB geändert hat: install.sh rät am Ende zum Neustart.
SYSTEM_REBOOT_NEEDED=0

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Wahr, wenn eine Grafikkarte (PCI-Klasse 0300 VGA oder 0302 3D) dieses Herstellers steckt.
# Liest /sys statt lspci, weil pciutils auf einem frischen Arch fehlen kann. Argumente: Hersteller-ID, Ordner (nur für Tests).
has_gpu() {
  local dev
  for dev in "${2:-/sys/bus/pci/devices}"/*; do
    [[ -r "$dev/vendor" && -r "$dev/class" ]] || continue
    [[ "$(<"$dev/vendor")" == "0x$1" && "$(<"$dev/class")" == 0x030[02]* ]] && return 0
  done
  return 1
}
has_nvidia() { has_gpu 10de "$@"; }
has_intel_gpu() { has_gpu 8086 "$@"; }

# Wahr, wenn GRUB der Bootloader ist. Sonst (z. B. systemd-boot) bleiben alle GRUB-Schritte aus.
has_grub() { [[ -f "$GRUB_CFG" ]]; }

# Wahr, wenn Secure Boot eingeschaltet ist (letztes Byte der EFI-Variable ist 1).
secure_boot_enabled() {
  [[ $(od -An -t u1 /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c 2>/dev/null | awk '{print $NF}') == 1 ]]
}

# Wahr, wenn alle genannten Pakete installiert sind.
all_installed() {
  local pkg
  for pkg in "$@"; do is_installed "$pkg" || return 1; done
}

# Setzt einen Wert in /etc/default/grub und merkt sich, dass grub.cfg neu erzeugt werden muss.
set_grub_value() {
  set_conf_value "$GRUB_DEFAULTS" "$1" "$2"
  if ((CONF_CHANGED)); then GRUB_CHANGED=1; fi
}

# ── Schritt 3.1: multilib einschalten ────────────────────────────────────────

# multilib ist die Paketquelle für 32-Bit-Pakete (lib32-*, später Steam). In der pacman.conf von Arch steht
# sie auskommentiert. Argument: Datei (nur für Tests).
enable_multilib() {
  local conf=${1:-$PACMAN_CONF}
  if grep -qx '\[multilib\]' "$conf"; then
    installed "multilib repository"
    return
  fi
  # Nur den Block "#[multilib]" bis zu seiner Include-Zeile einkommentieren ("#[multilib-testing]" passt nicht).
  sudo sed -i '/^#\[multilib\]$/,/^#Include/ s/^#//' "$conf"
  grep -qx '\[multilib\]' "$conf" || die "Could not enable [multilib] in $conf. Enable it by hand."
  applied "multilib repository enabled"
  # Paketlisten neu laden. Mit -u, weil Arch keine Teil-Updates unterstützt.
  sudo pacman -Syu --noconfirm
}

# ── Schritt 3.2: pacman einstellen ───────────────────────────────────────────

# shortcut: ändert nur vorhandene (auch auskommentierte) Zeilen, wie sie in der pacman.conf von Arch stehen;
# fehlt eine Zeile ganz, bleibt sie aus und die Meldung "Applied" kommt bei jedem Lauf.
tune_pacman() {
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

install_kernel() {
  # Ein neuer Kernel braucht einen neuen GRUB-Eintrag und einen Neustart.
  if ! all_installed "${KERNEL_PACKAGES[@]}"; then GRUB_CHANGED=1 SYSTEM_REBOOT_NEEDED=1; fi
  install_packages "${KERNEL_PACKAGES[@]}"
  if has_grub; then set_grub_value GRUB_TOP_LEVEL "$GRUB_TOP_KERNEL"; fi
}

# ── Schritt 3.4: Microcode und Firmware installieren ─────────────────────────

install_firmware() {
  # grub-mkconfig trägt das Microcode-Abbild in die Boot-Einträge ein, falls es nicht im initramfs steckt.
  if ! is_installed intel-ucode; then GRUB_CHANGED=1 SYSTEM_REBOOT_NEEDED=1; fi
  install_packages "${FIRMWARE_PACKAGES[@]}"
}

# ── Schritt 3.5: Intel-Grafik einrichten ─────────────────────────────────────

# Nur wenn die Karte existiert, damit der Bereich auch in der Test-VM sauber läuft.
install_intel_graphics() {
  if ! has_intel_gpu; then
    log "No Intel GPU found, skipping Intel graphics packages"
    return
  fi
  install_packages "${INTEL_GPU_PACKAGES[@]}"
}

# ── Schritt 3.6: Nvidia-Treiber einrichten ───────────────────────────────────

# Nimmt "kms" aus den HOOKS von mkinitcpio und baut das initramfs neu. Sonst lädt der freie Treiber nouveau
# schon beim Booten und blockiert den Nvidia-Treiber (Arch-Wiki: NVIDIA). Argument: Datei (nur für Tests).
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
  # Keine Kernel-Parameter nvidia_drm.modeset/fbdev: Beide sind in aktuellen Treibern von Haus aus an.
}

# ── Schritt 3.7: Scheduler scx_lavd einrichten ───────────────────────────────

# Der Scheduler startet mit dem nächsten Boot. Prüfen: cat /sys/kernel/sched_ext/root/ops
install_scheduler() {
  install_packages scx-scheds
  set_conf_value /etc/default/scx SCX_SCHEDULER "$SCX_SCHEDULER"
  if ((CONF_CHANGED)); then SYSTEM_REBOOT_NEEDED=1; fi
  enable_unit scx.service
}

# ── Schritt 3.8: Spiegelserver einrichten ────────────────────────────────────

setup_mirrors() {
  install_packages reflector
  if [[ -f "$REFLECTOR_CONF" && "$(<"$REFLECTOR_CONF")" == "$REFLECTOR_OPTIONS" ]]; then
    installed "Mirror settings (reflector.conf)"
  else
    printf '%s\n' "$REFLECTOR_OPTIONS" | sudo tee "$REFLECTOR_CONF" >/dev/null
    applied "Mirror settings (reflector.conf)"
  fi
  enable_unit reflector.timer --now
}

# ── Schritt 3.9: Windows ins GRUB-Menü holen ─────────────────────────────────

# os-prober findet Windows auf der Platte; GRUB fragt es nur, wenn GRUB_DISABLE_OS_PROBER=false gesetzt ist.
setup_os_prober() {
  has_grub || return 0
  if ! is_installed os-prober; then GRUB_CHANGED=1; fi
  install_packages os-prober
  set_grub_value GRUB_DISABLE_OS_PROBER false
}

# ── Schritt 3.10: Bluetooth und Energieprofile ───────────────────────────────

install_desktop_services() {
  local unit
  install_packages "${DESKTOP_SERVICE_PACKAGES[@]}"
  for unit in "${DESKTOP_UNITS[@]}"; do enable_unit "$unit" --now; done
}

# ── Schritt 3.11: Schriften installieren ─────────────────────────────────────

install_fonts() { install_packages "${FONT_PACKAGES[@]}"; }

# ── Schritt 3.12: GRUB-Menü neu erzeugen ─────────────────────────────────────

# Läuft als letzter Schritt des Bereichs, einmal für alle Änderungen. Auch wenn /etc/default/grub neuer ist
# als grub.cfg: So holt ein zweiter Lauf das nach, falls der erste vorher abgebrochen ist.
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
