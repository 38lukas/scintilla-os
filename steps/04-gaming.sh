# Scintilla OS, Schritt 6: Gaming einrichten (Bereich "gaming").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Gaming-Pakete: Steam (aus multiverse), 32-Bit-Vulkan für ältere Spiele unter Proton, gamemode,
# MangoHud (Einblendung von FPS, Temperaturen, GPU-Last im Spiel) und GOverlay (Oberfläche dafür).
readonly GAMING_PACKAGES=(steam-installer mesa-vulkan-drivers:i386 gamemode mangohud goverlay)
# Befehl, der ein Programm auf der Nvidia-Karte startet (siehe install_prime_run).
# Rückgängig: sudo rm /usr/local/bin/prime-run
readonly PRIME_RUN=/usr/local/bin/prime-run
readonly PRIME_RUN_MARKER='# managed by scintilla-os'
# Gaming-Snaps: Discord gibt es nicht in Ubuntus Paketquellen. Der Snap aktualisiert sich selbst.
# Rückgängig: sudo snap remove discord
readonly GAMING_SNAPS=(discord)
# Heroic Games Launcher (Epic, GOG, Amazon) als .deb aus den offiziellen GitHub-Releases,
# bei jedem Lauf auf das neueste Release gebracht. Rückgängig: sudo apt remove heroic
# Heroic liefert keine Signatur für die .deb. Geprüft wird die SHA-256-Prüfsumme, die GitHub
# für jede Release-Datei angibt; das Vertrauen beruht damit auf HTTPS zu GitHub.
readonly HEROIC_REPO=Heroic-Games-Launcher/HeroicGamesLauncher
readonly HEROIC_API="https://api.github.com/repos/$HEROIC_REPO/releases/latest"
# Wird true, wenn dieser Lauf den Nvidia-Treiber neu installiert hat (dann ist ein Neustart nötig).
NVIDIA_DRIVER_NEW=false

# ── Schritt 6: Gaming einrichten ─────────────────────────────────────────────

# Steam und viele Spiele brauchen 32-Bit-Bibliotheken. Dafür muss dpkg die
# Architektur i386 zusätzlich kennen. Die Paketlisten lädt der nächste apt-get update.
enable_i386() {
  if dpkg --print-foreign-architectures | grep -qx i386; then
    installed "32-bit architecture (i386)"
    return
  fi
  installing "32-bit architecture (i386)"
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
    installed "Nvidia driver $ver"
  else
    # ubuntu-drivers wählt den passenden Treiber für die Grafikkarte selbst aus.
    installing "Nvidia driver (recommended by ubuntu-drivers)"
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
    installed "32-bit Nvidia libraries"
  else
    installing "32-bit Nvidia libraries"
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
    if is_installed "$pkg"; then installed "$pkg"; else missing+=("$pkg"); fi
  done
  if ((${#missing[@]} == 0)); then
    return
  fi
  # Die Steam-Lizenz fragt apt im Terminal ab; das Skript nimmt sie nicht automatisch an.
  installing "${missing[@]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
}

# Inhalt von prime-run. Bei Hybridgrafik ("on-demand") läuft sonst alles auf der Intel-Grafik,
# bis ein Programm die Nvidia-Karte ausdrücklich anfordert. Diese Variablen sind die Anforderung
# (PRIME Render Offload): für OpenGL (GLX) und Vulkan.
prime_run_script() {
  cat <<EOF
#!/bin/sh
$PRIME_RUN_MARKER
# Startet ein Programm auf der Nvidia-Grafikkarte. Beispiel in Steam: prime-run gamemoderun %command%
export __NV_PRIME_RENDER_OFFLOAD=1
export __GLX_VENDOR_LIBRARY_NAME=nvidia
export __VK_LAYER_NV_optimus=NVIDIA_only
exec "\$@"
EOF
}

# Legt den Befehl prime-run an. Eine fremde Datei gleichen Namens wird nicht überschrieben.
install_prime_run() {
  if [[ $(lspci 2>/dev/null) != *NVIDIA* ]]; then
    log "No Nvidia GPU found, skipping prime-run"
    return
  fi
  if [[ -f "$PRIME_RUN" ]]; then
    if [[ "$(cat "$PRIME_RUN")" == "$(prime_run_script)" ]]; then
      installed prime-run
      return
    fi
    if ! grep -qxF "$PRIME_RUN_MARKER" "$PRIME_RUN"; then
      log "Keeping existing $PRIME_RUN: it was not created by Scintilla OS"
      return
    fi
  fi
  # Erst in eine temporäre Datei schreiben, dann mit den richtigen Rechten ins System kopieren.
  local tmp
  tmp=$(mktemp)
  prime_run_script >"$tmp"
  installing prime-run
  sudo install -m 755 "$tmp" "$PRIME_RUN"
  rm -f "$tmp"
}

# Installiert die Gaming-Snaps, die noch fehlen.
install_gaming_snaps() {
  local snap
  for snap in "${GAMING_SNAPS[@]}"; do
    if snap list "$snap" &>/dev/null; then
      installed "$snap" snap
      continue
    fi
    installing "$snap"
    sudo snap install "$snap"
  done
}

# Gibt "<version> <url> <sha256>" der amd64-.deb aus dem neuesten Heroic-Release aus, sonst nichts.
# Ohne jq: Die JSON-Antwort wird an Kommas und Klammern in Zeilen zerlegt. In jedem Asset steht
# "digest" vor "browser_download_url".
heroic_latest_release() {
  local json version
  json=$(curl -fsSL --proto '=https' --max-time 30 "$HEROIC_API" 2>/dev/null | tr ',{}' '\n\n\n') || return 0
  version=$(sed -nE 's/^[[:space:]]*"tag_name":[[:space:]]*"v?([^"]+)".*/\1/p' <<<"$json")
  [[ -n "$version" ]] || return 0
  awk -F'"' -v v="$version" '
    $2 == "digest" { d = $4 }
    $2 == "browser_download_url" {
      if ($4 ~ /-linux-amd64\.deb$/ && d ~ /^sha256:[0-9a-f]{64}$/) { print v, $4, substr(d, 8); exit }
      d = ""
    }' <<<"$json"
}

# Installiert oder aktualisiert Heroic aus dem neuesten GitHub-Release.
install_heroic() {
  local current='' version url sha tmp
  is_installed heroic && current=$(dpkg-query -W -f='${Version}' heroic)
  read -r version url sha <<<"$(heroic_latest_release)" || true

  # Nur https-Downloads aus den Releases des offiziellen Repos annehmen.
  if [[ -z "$version" || "$url" != "https://github.com/$HEROIC_REPO/releases/download/"*-linux-amd64.deb ]]; then
    [[ -n "$current" ]] || die "Could not get the latest Heroic release from GitHub. Check the internet connection and run the script again."
    log "GitHub not reachable, keeping Heroic $current"
    return
  fi
  if [[ -n "$current" ]] && dpkg --compare-versions "$current" ge "$version"; then
    installed heroic
    return
  fi

  # Herunterladen (auch Weiterleitungen nur über https), Prüfsumme vergleichen, mit apt installieren:
  # apt zieht die Abhängigkeiten nach. Lesbar für apts Benutzer _apt, sonst warnt apt.
  installing heroic
  tmp=$(mktemp --suffix=.deb)
  chmod 644 "$tmp"
  if ! curl -fL --proto '=https' --proto-redir '=https' -o "$tmp" "$url" \
    || [[ "$(sha256sum "$tmp" | cut -d' ' -f1)" != "$sha" ]]; then
    rm -f "$tmp"
    die "Heroic download failed or checksum mismatch: $url"
  fi
  sudo apt-get install -y "$tmp" || { rm -f "$tmp"; die "Installing Heroic failed."; }
  rm -f "$tmp"
}
