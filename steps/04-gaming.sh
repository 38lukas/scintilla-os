# Scintilla OS, Schritt 6: Gaming einrichten (Bereich "gaming").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Gaming-Pakete: Steam (aus multiverse), 32-Bit-Vulkan für ältere Spiele unter Proton, gamemode.
readonly GAMING_PACKAGES=(steam-installer mesa-vulkan-drivers:i386 gamemode)
# Gaming-Snaps: Discord gibt es nicht in Ubuntus Paketquellen. Der Snap aktualisiert sich selbst.
# Rückgängig: sudo snap remove discord
readonly GAMING_SNAPS=(discord)
# Wird true, wenn dieser Lauf den Nvidia-Treiber neu installiert hat (dann ist ein Neustart nötig).
NVIDIA_DRIVER_NEW=false

# ── Schritt 6: Gaming einrichten ─────────────────────────────────────────────

# Steam und viele Spiele brauchen 32-Bit-Bibliotheken. Dafür muss dpkg die
# Architektur i386 zusätzlich kennen. Die Paketlisten lädt der nächste apt-get update.
enable_i386() {
  if dpkg --print-foreign-architectures | grep -qx i386; then
    log "32-bit architecture (i386) already enabled"
    return
  fi
  log "Enabling 32-bit architecture (i386)"
  sudo dpkg --add-architecture i386
}

# Gibt die Versionsnummer des installierten Nvidia-Treibers aus (z. B. 620), sonst nichts.
# Paketnamen sehen so aus: nvidia-driver-620 oder nvidia-driver-620-open.
nvidia_driver_version() {
  dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 'nvidia-driver-*' 2>/dev/null \
    | awk '$1 == "ii" {print $2}' \
    | sed -nE 's/^nvidia-driver-([0-9]+).*/\1/p' \
    | head -n 1 || true
}

# Installiert den von Ubuntu empfohlenen Nvidia-Treiber und dessen 32-Bit-Grafikbibliothek.
install_nvidia_driver() {
  # Ohne Nvidia-Grafikkarte gibt es nichts zu tun.
  if [[ $(lspci 2>/dev/null) != *NVIDIA* ]]; then
    log "No Nvidia GPU found, skipping Nvidia driver"
    return
  fi

  local ver
  ver=$(nvidia_driver_version)
  if [[ -n "$ver" ]]; then
    log "Nvidia driver $ver already installed"
  else
    # ubuntu-drivers wählt den passenden Treiber für die Grafikkarte selbst aus.
    log "Installing the recommended Nvidia driver"
    sudo apt-get update
    is_installed ubuntu-drivers-common || sudo apt-get install -y ubuntu-drivers-common
    sudo ubuntu-drivers install
    ver=$(nvidia_driver_version)
    [[ -n "$ver" ]] || die "ubuntu-drivers did not install an nvidia-driver package."
    NVIDIA_DRIVER_NEW=true
  fi

  # 32-Bit-Teil des Treibers für Steam und ältere Spiele. Läuft auch bei vorhandenem
  # Treiber, damit er bei einem erneuten Lauf nachinstalliert wird.
  if is_installed "libnvidia-gl-$ver:i386"; then
    log "32-bit Nvidia libraries already installed"
  else
    log "Installing 32-bit Nvidia libraries: libnvidia-gl-$ver:i386"
    sudo apt-get update
    sudo apt-get install -y "libnvidia-gl-$ver:i386"
  fi
}

# Installiert Steam und die übrigen Gaming-Pakete.
install_steam() {
  # Steam liegt in der Paketquelle multiverse. Das Skript fügt keine Quellen hinzu, es prüft nur.
  grep -Eqs '^Components:.*\bmultiverse\b' /etc/apt/sources.list.d/ubuntu.sources \
    || grep -Eqs '^deb .*\bmultiverse\b' /etc/apt/sources.list \
    || die "The multiverse repository is not enabled. Enable it with 'sudo add-apt-repository multiverse' and run the script again."

  local pkg missing=()
  for pkg in "${GAMING_PACKAGES[@]}"; do
    is_installed "$pkg" || missing+=("$pkg")
  done
  if ((${#missing[@]} == 0)); then
    log "Gaming packages already installed: ${GAMING_PACKAGES[*]}"
    return
  fi
  # Die Steam-Lizenz fragt apt im Terminal ab; das Skript nimmt sie nicht automatisch an.
  log "Installing gaming packages: ${missing[*]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
}

# Installiert die Gaming-Snaps, die noch fehlen.
install_gaming_snaps() {
  local snap
  for snap in "${GAMING_SNAPS[@]}"; do
    if snap list "$snap" &>/dev/null; then
      log "Snap already installed: $snap"
      continue
    fi
    log "Installing snap: $snap"
    sudo snap install "$snap"
  done
}
