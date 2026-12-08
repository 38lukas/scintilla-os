#!/usr/bin/env bash
# Scintilla OS Installer: macht aus einem frischen Ubuntu 26.04 Scintilla OS.
# Darf mehrfach laufen: jeder Schritt prüft zuerst und überspringt, was schon erledigt ist.

# Abbrechen bei Fehlern (-e), unbekannten Variablen (-u) und Fehlern in Pipes (pipefail).
set -euo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

# Pakete, die spätere Schritte brauchen.
readonly BASE_PACKAGES=(curl git gnupg)
# Ordner, in dem dieses Skript liegt (dort liegt auch theme.sh).
readonly SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Erwarteter Fingerabdruck des Signaturschlüssels von Anthropic (für Desktop-App und Claude Code gleich).
readonly CLAUDE_KEY_FPR=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE

# Claude-Desktop-App, Quelle: https://code.claude.com/docs/en/desktop-linux
readonly CLAUDE_KEY_URL=https://downloads.claude.ai/claude-desktop/key.asc
# Ablageort des Schlüssels und der Paketquelle im System.
readonly CLAUDE_KEYRING=/usr/share/keyrings/claude-desktop-archive-keyring.asc
readonly CLAUDE_LIST=/etc/apt/sources.list.d/claude-desktop.list

# Claude Code (Befehl `claude` im Terminal), Quelle: https://code.claude.com/docs/en/setup
readonly CODE_KEY_URL=https://downloads.claude.ai/keys/claude-code.asc
readonly CODE_KEYRING=/etc/apt/keyrings/claude-code.asc
readonly CODE_LIST=/etc/apt/sources.list.d/claude-code.list

# Pakete, die Scintilla OS entfernt. Rückgängig: sudo apt install <paket>
readonly BLOAT_PACKAGES=(
  ubuntu-report ubuntu-insights apport apport-gtk whoopsie kdump-tools # Telemetrie und Fehlerberichte
  ubuntu-pro-client                                    # Werbung für Ubuntu Pro
  yelp gnome-clocks gnome-characters gnome-font-viewer # kleine Apps
  ubuntu-docs gnome-user-docs-de sysprof               # Handbücher, Entwickler-Profiler
  cloud-init sysstat                                   # Dienste ohne Nutzen auf dem Desktop
  rygel                                                # Medienfreigabe im Netzwerk (DLNA)
  # Eingabemethoden für Chinesisch, die der Installer mitbringt
  ibus-table ibus-table-cangjie-big ibus-table-cangjie3 ibus-table-cangjie5
  libchewing3 libchewing3-data libpinyin15 libpinyin-data
  libm17n-0 m17n-db libotf1 libmarisa1 libopencc1.1 libopencc-data
  # Software für virtuelle Maschinen (QEMU)
  ubuntu-virt ubuntu-helper-virt-hwe qemu-system-x86 qemu-system-common qemu-system-data
  qemu-system-gui qemu-system-modules-opengl qemu-system-modules-spice qemu-block-extra qemu-utils
  # Drucken und Geräte im Netzwerk finden
  cups avahi-daemon hplip hplip-data printer-driver-foo2zjs printer-driver-foo2zjs-common
  orca speech-dispatcher                               # Bildschirmleser und Sprachausgabe
)
# Snaps, die Scintilla OS entfernt. Rückgängig: sudo snap install <snap>
# Firefox bleibt, solange er der Standardbrowser ist (siehe Schritt 3).
readonly BLOAT_SNAPS=(hwctl firefox)
# Dienste und Timer, die nur abgeschaltet werden, weil ihr Paket an anderem hängt.
# Rückgängig: sudo systemctl enable --now <dienst>
readonly BLOAT_SERVICES=(cups-browsed sssd openvpn ModemManager motd-news.timer)
# Benutzerdienste, die gesperrt werden, weil ihr Paket am Ubuntu-Metapaket hängt.
# spice-vdagent hilft nur innerhalb einer VM. Rückgängig: systemctl --user unmask <dienst>
readonly BLOAT_USER_SERVICES=(spice-vdagent.service)
# Programme, die beim Anmelden nicht mehr starten. Rückgängig: rm ~/.config/autostart/<name>.desktop
readonly BLOAT_AUTOSTART=(
  spice-vdagent                 # siehe oben
  ubuntu-advantage-notification # Werbung für Ubuntu Pro (Teil von update-notifier, das bleibt)
)

# Gaming-Pakete: Steam (aus multiverse), 32-Bit-Vulkan für ältere Spiele unter Proton, gamemode.
readonly GAMING_PACKAGES=(steam-installer mesa-vulkan-drivers:i386 gamemode)
# Wird true, wenn dieser Lauf den Nvidia-Treiber neu installiert hat (dann ist ein Neustart nötig).
NVIDIA_DRIVER_NEW=false

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Statusmeldung in Magenta.
log() { printf '\033[1;35m[scin]\033[0m %s\n' "$*"; }
# Fehlermeldung in Rot, danach Abbruch.
die() { printf '\033[1;31m[scin] error:\033[0m %s\n' "$*" >&2; exit 1; }
# Wahr, wenn das Paket vollständig installiert ist.
is_installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'; }

# Trägt eine apt-Paketquelle von Anthropic ein.
# Argumente: Schlüssel-URL, Ablageort des Schlüssels, Listendatei, Quelle ("<url> <suite> <component>").
add_anthropic_repo() {
  local key_url=$1 keyring=$2 list=$3 source=$4 key fpr

  # Schlüssel in eine temporäre Datei laden.
  key=$(mktemp)
  curl -fsSL "$key_url" -o "$key"

  # Vertrauensgrenze: Der Schlüssel wird nur installiert, wenn er genau einen
  # Hauptschlüssel mit dem veröffentlichten Fingerabdruck von Anthropic enthält.
  fpr=$(gpg --show-keys --with-colons "$key" | awk -F: '$1 == "pub" {p = 1; next} p && $1 == "fpr" {print $10; p = 0}')
  [[ "$fpr" == "$CLAUDE_KEY_FPR" ]] || { rm -f "$key"; die "Anthropic signing key has the wrong fingerprint: ${fpr:-none}"; }

  # Schlüssel ins System kopieren, temporäre Datei löschen.
  sudo install -d -m 755 "${keyring%/*}"
  sudo install -m 644 "$key" "$keyring"
  rm -f "$key"

  # Paketquelle eintragen; apt akzeptiert daraus nur Pakete mit diesem Schlüssel.
  echo "deb [arch=amd64,arm64 signed-by=$keyring] $source" | sudo tee "$list" >/dev/null
}

# ── Schritt 1: System prüfen ─────────────────────────────────────────────────

check_system() {
  # Nicht als root: spätere Schritte ändern Benutzereinstellungen (gsettings).
  # sudo wird nur dort benutzt, wo es nötig ist.
  [[ $EUID -ne 0 ]] || die "Run as your normal user, not with sudo. The script asks for your password when it needs it."
  [[ -r /etc/os-release ]] || die "Cannot read /etc/os-release, unknown system."
  # Lädt ID, VERSION_ID und PRETTY_NAME des Systems als Variablen.
  # shellcheck source=/dev/null
  . /etc/os-release
  # Nur Ubuntu 26.04 ist erlaubt.
  [[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" == 26.04 ]] \
    || die "Scintilla OS needs Ubuntu 26.04, found: ${PRETTY_NAME:-unknown}."
  log "System: ${PRETTY_NAME}"
}

# ── Schritt 2: Basispakete installieren ──────────────────────────────────────

install_base_packages() {
  # Sammelt nur die Pakete, die noch fehlen.
  local pkg missing=()
  for pkg in "${BASE_PACKAGES[@]}"; do
    is_installed "$pkg" || missing+=("$pkg")
  done
  # Nichts fehlt: Schritt überspringen.
  if ((${#missing[@]} == 0)); then
    log "Base packages already installed: ${BASE_PACKAGES[*]}"
    return
  fi
  log "Installing base packages: ${missing[*]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
}

# ── Schritt 3: Entschlacken ──────────────────────────────────────────────────

remove_bloat() {
  local pkg metas removable=()
  for pkg in "${BLOAT_PACKAGES[@]}"; do
    is_installed "$pkg" || continue
    # Trockentest: Würde apt dabei ein Ubuntu-Metapaket mitnehmen, bleibt das Paket.
    # Ohne Metapaket würden spätere Aufräumläufe (autoremove) große Teile des Desktops löschen.
    metas=$(apt-get -s purge "$pkg" 2>/dev/null \
      | awk '$1 == "Purg" || $1 == "Remv" {print $2}' \
      | grep -E '^ubuntu-(desktop|minimal|standard)' || true)
    if [[ -n "$metas" ]]; then
      log "Keeping $pkg: removing it would also remove ${metas//$'\n'/ }"
    else
      removable+=("$pkg")
    fi
  done

  if ((${#removable[@]} == 0)); then
    log "No bloat packages to remove"
  else
    log "Removing bloat packages: ${removable[*]}"
    sudo apt-get purge -y "${removable[@]}"
  fi
  # Verwaiste Abhängigkeiten der entfernten Pakete löschen. Sicher, weil die Metapakete oben geschützt bleiben.
  sudo apt-get autoremove --purge -y

  # Dienste abschalten, falls sie noch aktiv sind.
  local svc
  for svc in "${BLOAT_SERVICES[@]}"; do
    if systemctl is-enabled --quiet "$svc" 2>/dev/null; then
      log "Disabling service: $svc"
      sudo systemctl disable --now "$svc"
    fi
  done

  # Benutzerdienste sperren (mask). Abschalten reicht nicht, weil ihr Paket sie fest
  # an die Desktop-Sitzung bindet.
  for svc in "${BLOAT_USER_SERVICES[@]}"; do
    if [[ $(systemctl --user is-enabled "$svc" 2>/dev/null || true) != masked ]] \
      && systemctl --user cat "$svc" &>/dev/null; then
      log "Masking user service: $svc"
      systemctl --user mask --now "$svc"
    fi
  done

  # Autostarts abschalten: Eine gleichnamige Datei mit Hidden=true in
  # ~/.config/autostart überdeckt die Systemdatei, ohne sie anzufassen.
  local name file
  for name in "${BLOAT_AUTOSTART[@]}"; do
    file=~/.config/autostart/$name.desktop
    [[ -e /etc/xdg/autostart/$name.desktop ]] || continue
    grep -qsx 'Hidden=true' "$file" && continue
    log "Disabling autostart: $name"
    mkdir -p ~/.config/autostart
    printf '[Desktop Entry]\nType=Application\nName=%s\nHidden=true\n' "$name" >"$file"
  done

  # Snaps entfernen. Firefox nur, wenn ein anderer Browser Standard ist,
  # sonst stünde das System ohne Browser da.
  local snap
  for snap in "${BLOAT_SNAPS[@]}"; do
    snap list "$snap" &>/dev/null || continue
    if [[ $snap == firefox && $(xdg-settings get default-web-browser 2>/dev/null || true) == firefox* ]]; then
      log "Keeping firefox: it is the default browser"
      continue
    fi
    log "Removing snap: $snap"
    sudo snap remove --purge "$snap"
    # Das apt-Paket firefox ist nur eine Hülle, die den Snap nachinstallieren würde.
    if [[ $snap == firefox ]] && is_installed firefox; then
      sudo apt-get purge -y firefox
    fi
  done
}

# ── Schritt 4: Claude-Desktop-App installieren ───────────────────────────────

install_claude_desktop() {
  # Schon installiert: Schritt überspringen.
  if is_installed claude-desktop; then
    log "Claude desktop app already installed"
    return
  fi
  log "Adding Anthropic's apt repository for the Claude desktop app"
  add_anthropic_repo "$CLAUDE_KEY_URL" "$CLAUDE_KEYRING" "$CLAUDE_LIST" \
    "https://downloads.claude.ai/claude-desktop/apt/stable stable main"

  log "Installing the Claude desktop app"
  sudo apt-get update
  sudo apt-get install -y claude-desktop
}

# ── Schritt 5: Claude Code installieren ──────────────────────────────────────

# Claude Code ist ein eigenes Paket; die Desktop-App bringt den Befehl `claude` nicht mit.
# Über apt statt über den Installer von claude.ai: Updates kommen dann mit `apt upgrade`.
install_claude_code() {
  if is_installed claude-code; then
    log "Claude Code already installed"
    return
  fi
  log "Adding Anthropic's apt repository for Claude Code"
  add_anthropic_repo "$CODE_KEY_URL" "$CODE_KEYRING" "$CODE_LIST" \
    "https://downloads.claude.ai/claude-code/apt/stable stable main"

  log "Installing Claude Code"
  sudo apt-get update
  sudo apt-get install -y claude-code
}

# ── Schritt 7: Gaming einrichten ─────────────────────────────────────────────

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

# ── Schritt 8: Theme anwenden ────────────────────────────────────────────────

apply_theme() {
  log "Applying the Scintilla look"
  bash "$SCRIPT_DIR/theme.sh"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

main() {
  check_system
  install_base_packages
  remove_bloat
  install_claude_desktop
  install_claude_code
  enable_i386
  install_nvidia_driver
  install_steam
  apply_theme
  log "Done. Close and reopen the terminal and apps to see the new look. Then run 'claude' to sign in."
  if [[ "$NVIDIA_DRIVER_NEW" == true ]]; then
    log "Reboot to load the Nvidia driver."
  fi
  log "Then start Steam and enable Steam Play (Proton) for all titles under Settings > Compatibility."
}

main "$@"
