# Scintilla OS, Schritt 4: Entschlacken (Bereich "debloat").
# Zurückholen: sudo pacman -S <paket>. Das Meta-Paket mit allem, was dazugehört: sudo pacman -S plasma-meta

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh debloat" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Hält alle Plasma-Pakete als Abhängigkeit fest, auch die überflüssigen: Es geht, seine übrigen Bestandteile bleiben.
readonly PLASMA_META=plasma-meta

# Bleiben, auch wenn das Paket verschwindet, das sie mitgebracht hat.
# python-gobject braucht powerprofilesctl (Leistungsmodi in Orbit und scintilla-power).
readonly KEEP_PACKAGES=(openssh python-psutil python-gobject noto-fonts-emoji)

readonly BLOAT_PACKAGES=(
  discover oxygen oxygen-sounds plasma-welcome flatpak-kcm print-manager krdp plasma-vault kup
  plasma-thunderbolt plasma-browser-integration
  xf86-video-amdgpu xf86-video-ati xf86-video-nouveau vulkan-radeon vulkan-nouveau libva-intel-driver
  network-manager-applet paru-bin-debug extra-cmake-modules
)

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Gibt die Abhängigkeiten eines installierten Pakets aus, eine pro Zeile, ohne Versionsangaben.
package_dependencies() {
  LC_ALL=C pacman -Qi "$1" 2>/dev/null | sed -n 's/^Depends On *: //p' | tr -s ' ' '\n' | sed -E 's/[<>=].*//; /^(None)?$/d'
}

# ── Schritt 4.1: Pakete behalten ─────────────────────────────────────────────

# Markiert als ausdrücklich installiert, was bleiben soll: die Bestandteile von plasma-meta außer dem Bloat und KEEP_PACKAGES.
keep_packages() {
  local pkg keep=("${KEEP_PACKAGES[@]}") parts=() mark=()
  if is_installed "$PLASMA_META"; then
    mapfile -t parts < <(package_dependencies "$PLASMA_META")
    # Ohne die Liste blieben die Bestandteile nach Schritt 4.2 als verwaiste Pakete zurück.
    ((${#parts[@]} > 0)) || die "Could not read the dependencies of $PLASMA_META. Nothing was removed."
    for pkg in "${parts[@]}"; do
      [[ " ${BLOAT_PACKAGES[*]} " == *" $pkg "* ]] || keep+=("$pkg")
    done
  fi
  for pkg in "${keep[@]}"; do
    # -Qd: nur Pakete, die installiert und noch als Abhängigkeit markiert sind.
    if pacman -Qqd "$pkg" &>/dev/null; then mark+=("$pkg"); fi
  done
  if ((${#mark[@]} == 0)); then
    installed "Packages to keep (marked as explicitly installed)"
    return
  fi
  sudo pacman -D --asexplicit "${mark[@]}" >/dev/null
  applied "Marked ${#mark[@]} packages as explicitly installed: ${mark[*]}"
}

# ── Schritt 4.2: plasma-meta entfernen ───────────────────────────────────────

# Entfernt nur das Meta-Paket (ohne -s), seine Bestandteile bleiben installiert.
remove_plasma_meta() {
  is_installed "$PLASMA_META" || return 0
  if ! pacman -R --print "$PLASMA_META" &>/dev/null; then
    log "Keeping $PLASMA_META: another installed package depends on it"
    return
  fi
  sudo pacman -R --noconfirm "$PLASMA_META"
  applied "Removed $PLASMA_META (its components stay installed)"
}

# ── Schritt 4.3: Entschlacken ────────────────────────────────────────────────

# Entfernt die Bloat-Pakete, an denen kein anderes Paket hängt, samt ihren nicht mehr gebrauchten Abhängigkeiten.
remove_bloat() {
  local pkg present=() removable=() all
  for pkg in "${BLOAT_PACKAGES[@]}"; do
    if is_installed "$pkg"; then present+=("$pkg"); fi
  done
  if ((${#present[@]} == 0)); then
    log "No bloat packages to remove"
    return
  fi
  # Geprüft wird mit -Rs: pacman lehnt --print zusammen mit -n ab. Erst alle zusammen, weil Bloat-Pakete aneinander hängen können.
  if pacman -Rs --print "${present[@]}" &>/dev/null; then
    removable=("${present[@]}")
  else
    for pkg in "${present[@]}"; do
      if pacman -Rs --print "$pkg" &>/dev/null; then
        removable+=("$pkg")
      else
        log "Keeping $pkg: another installed package depends on it"
      fi
    done
  fi
  if ((${#removable[@]} == 0)); then
    return
  fi
  all=$(pacman -Rs --print --print-format '%n' "${removable[@]}" | sort | paste -sd ' ')
  log "Removing bloat packages and their unused dependencies: $all"
  sudo pacman -Rns --noconfirm "${removable[@]}"
  applied "Removed ${#removable[@]} bloat packages"
}

# ── Schritt 4.4: Verwaiste Pakete melden ─────────────────────────────────────

# Meldet Pakete, die als Abhängigkeit kamen und die nichts mehr braucht; gelöscht wird hier nichts.
report_orphans() {
  local orphans
  orphans=$(pacman -Qdtq 2>/dev/null | paste -sd ' ') || true
  [[ -n "$orphans" ]] || return 0
  log "Orphaned packages, not removed: $orphans"
  log "Remove them with: sudo pacman -Rns $orphans"
}
