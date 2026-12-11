# Scintilla OS, Schritt 8: Steam, Heroic, GameMode und MangoHud installieren (Bereich "gaming").
# Entfernen: sudo pacman -Rns steam gamemode lib32-gamemode mangohud lib32-mangohud heroic-games-launcher-bin
# und ~/.local/share/applications/{steam,heroic}.desktop löschen.
# Proton-GE entfernen: sudo rm /usr/local/bin/scintilla-proton, dann rm -r ~/.local/share/Steam/compatibilitytools.d/GE-Proton*

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh gaming" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly GAMING_PACKAGES=(steam gamemode lib32-gamemode mangohud lib32-mangohud)

readonly AUR_GAMING_PACKAGES=(heroic-games-launcher-bin)

readonly LAUNCHER_SOURCE_DIR=/usr/share/applications
readonly NVIDIA_LAUNCHER_IDS=(steam heroic)

readonly PROTON_COMMAND=scintilla-proton

GAMING_RELOGIN_NEEDED=0

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Legt eine Benutzerkopie des Starters an, die das Programm mit prime-run auf der Nvidia-Karte startet (Ordner nur für Tests).
nvidia_launcher() {
  local id=$1 src="${2:-$LAUNCHER_SOURCE_DIR}/$1.desktop"
  if [[ ! -f "$src" ]]; then
    log "No $src, skipping Nvidia launcher"
    return
  fi
  sed -E '/^Exec=prime-run /! s/^Exec=/Exec=prime-run /' "$src" |
    write_if_changed "$HOME/.local/share/applications/$id.desktop" "Nvidia launcher: $id.desktop"
}

# ── Schritt 8: Spiele-Pakete installieren ────────────────────────────────────

# Installiert Steam, GameMode und MangoHud; die 32-Bit-Pakete brauchen multilib aus dem Bereich "system".
install_gaming_packages() {
  grep -qx '\[multilib\]' "$PACMAN_CONF" || die "Steam needs the multilib repository. Run first: bash install.sh system"
  install_packages "${GAMING_PACKAGES[@]}"
}

# Installiert Heroic aus dem AUR.
install_heroic() { install_aur_packages "${AUR_GAMING_PACKAGES[@]}"; }

# ── Schritt 8.1: Gruppe gamemode ─────────────────────────────────────────────

# Nimmt den Benutzer in die Gruppe gamemode auf, damit GameMode die Prozess-Priorität anheben darf.
join_gamemode_group() {
  if [[ " $(id -nG "$USER") " == *" gamemode "* ]]; then
    installed "gamemode group" member
    return
  fi
  sudo usermod -aG gamemode "$USER"
  GAMING_RELOGIN_NEEDED=1
  applied "Added $USER to the gamemode group"
}

# ── Schritt 8.2: Steam und Heroic auf der Nvidia-Karte ───────────────────────

# Startet Steam und Heroic auf der Nvidia-Karte; ihre Spiele erben das.
setup_nvidia_launchers() {
  local id
  if ! has_nvidia; then
    log "No Nvidia GPU found, skipping Nvidia launchers"
    return
  fi
  # Ohne prime-run würden die geänderten Starter nichts mehr starten.
  if ! command -v prime-run >/dev/null; then
    log "prime-run is missing, skipping Nvidia launchers. Run first: bash install.sh system"
    return
  fi
  for id in "${NVIDIA_LAUNCHER_IDS[@]}"; do nvidia_launcher "$id"; done
}

# ── Schritt 8.3: Proton-GE ───────────────────────────────────────────────────

# Installiert den Befehl scintilla-proton und einmal die neueste Proton-GE-Version, falls noch keine da ist.
install_proton_ge() {
  local status
  install_if_changed "$SCINTILLA_BIN_DIR/$PROTON_COMMAND" 755 "$PROTON_COMMAND" <"$SCRIPT_DIR/bin/$PROTON_COMMAND"
  status=$(bash "$SCRIPT_DIR/bin/$PROTON_COMMAND" status)
  if grep -q '^installed=.' <<<"$status"; then
    installed "GE-Proton" "$(sed -n 's/^installed=//p' <<<"$status")"
    return
  fi
  installing "GE-Proton"
  if ! bash "$SCRIPT_DIR/bin/$PROTON_COMMAND" install; then
    log "GE-Proton was not installed (no network?). Try again later: $PROTON_COMMAND install"
  fi
}
