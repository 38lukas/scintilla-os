# Scintilla OS, Schritt 1 und 2: System prüfen, Basispakete und den AUR-Helfer paru installieren (Bereich "base").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Pakete, die spätere Schritte brauchen. base-devel und git baut paru; konsole ist das Terminal
# (das KDE-Profil von archinstall bringt keines mit).
readonly BASE_PACKAGES=(curl git base-devel konsole)

# paru installiert Pakete aus dem AUR (Arch User Repository). Die fertig gebaute Variante paru-bin
# spart das Kompilieren. Rückgängig: sudo pacman -Rns paru-bin
readonly PARU_REPO=https://aur.archlinux.org/paru-bin.git

# ── Schritt 1: System prüfen ─────────────────────────────────────────────────

check_system() {
  # Prüfen, ob das Skript als normaler Benutzer läuft. makepkg und paru verweigern root ohnehin.
  [[ $EUID -ne 0 ]] || die "Run as your normal user, not with sudo. The script asks for your password when it needs it."
  [[ -r /etc/os-release ]] || die "Cannot read /etc/os-release, unknown system."
  . /etc/os-release

  # Nur Arch Linux mit KDE Plasma ist erlaubt. Geprüft wird das Paket, nicht die laufende Sitzung,
  # damit das Skript auch in einer Text-Konsole (TTY) oder über SSH läuft.
  [[ "${ID:-}" == arch ]] || die "Scintilla OS needs Arch Linux, found: ${PRETTY_NAME:-unknown}."
  is_installed plasma-workspace || die "Scintilla OS needs KDE Plasma (package plasma-workspace is missing)."
}

# ── Schritt 2: Basispakete installieren ──────────────────────────────────────

# Erst das ganze System aktualisieren: Arch unterstützt keine Teil-Updates, und mit veralteter
# Paketdatenbank findet pacman -S manche Pakete nicht mehr auf den Servern.
install_base_packages() {
  log "Updating the system (pacman -Syu)"
  sudo pacman -Syu --noconfirm
  install_packages "${BASE_PACKAGES[@]}"
}

# ── Schritt 2.1: AUR-Helfer paru installieren ────────────────────────────────

# Baut paru aus dem AUR mit makepkg (als normaler Benutzer; nur die Installation am Ende fragt nach dem Passwort).
install_paru() {
  if command -v paru >/dev/null; then
    installed paru
    return
  fi
  installing paru
  # In einer Subshell: cd und trap gelten nur hier, der temporäre Ordner verschwindet auch bei einem Fehler.
  (
    dir=$(mktemp -d)
    trap 'rm -rf "$dir"' EXIT
    git clone --depth 1 "$PARU_REPO" "$dir/paru-bin"
    cd "$dir/paru-bin"
    makepkg -si --noconfirm
  )
}
