# Scintilla OS, Schritt 1 und 2: System prüfen, Basispakete und paru installieren (Bereich "base").

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh base" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly BASE_PACKAGES=(curl git base-devel konsole dolphin)

readonly PARU_REPO=https://aur.archlinux.org/paru-bin.git

# ── Schritt 1: System prüfen ─────────────────────────────────────────────────

# Bricht ab, wenn das Skript als root läuft oder das System kein Arch Linux mit KDE Plasma ist.
check_system() {
  [[ $EUID -ne 0 ]] || die "Run as your normal user, not with sudo. The script asks for your password when it needs it."
  [[ -r /etc/os-release ]] || die "Cannot read /etc/os-release, unknown system."
  . /etc/os-release

  [[ "${ID:-}" == arch ]] || die "Scintilla OS needs Arch Linux, found: ${PRETTY_NAME:-unknown}."
  is_installed plasma-workspace || die "Scintilla OS needs KDE Plasma (package plasma-workspace is missing)."
}

# ── Schritt 2: Basispakete installieren ──────────────────────────────────────

# Aktualisiert das System und installiert die Basispakete.
install_base_packages() {
  log "Updating the system (pacman -Syu)"
  sudo pacman -Syu --noconfirm
  install_packages "${BASE_PACKAGES[@]}"
}

# ── Schritt 2.1: AUR-Helfer paru installieren ────────────────────────────────

# Baut und installiert paru aus dem AUR, ohne Debug-Paket.
install_paru() {
  if command -v paru >/dev/null; then
    installed paru
    return
  fi
  installing paru
  (
    dir=$(mktemp -d)
    trap 'rm -rf "$dir"' EXIT
    git clone --depth 1 "$PARU_REPO" "$dir/paru-bin"
    cd "$dir/paru-bin"
    # Eigene Konfiguration nur für diesen Bau, /etc/makepkg.conf bleibt, wie sie ist: ohne Debug-Paket (paru-bin-debug).
    printf '%s\n' '. /etc/makepkg.conf' 'for conf in /etc/makepkg.conf.d/*.conf; do . "$conf"; done' "OPTIONS+=('!debug')" >"$dir/makepkg.conf"
    makepkg --config "$dir/makepkg.conf" -si --noconfirm
  )
}
