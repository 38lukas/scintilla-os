# Scintilla OS, Schritt 4: Entschlacken (Bereich "debloat").

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh debloat" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly BLOAT_PACKAGES=(
  discover
)

# ── Schritt 4: Entschlacken ──────────────────────────────────────────────────

# Entfernt die Bloat-Pakete, an denen kein anderes Paket hängt.
remove_bloat() {
  local pkg removable=()
  for pkg in "${BLOAT_PACKAGES[@]}"; do
    is_installed "$pkg" || continue
    if pacman -Rns --print "$pkg" &>/dev/null; then
      removable+=("$pkg")
    else
      log "Keeping $pkg: another installed package depends on it"
    fi
  done

  if ((${#removable[@]} == 0)); then
    log "No bloat packages to remove"
    return
  fi
  log "Removing bloat packages: ${removable[*]}"
  sudo pacman -Rns --noconfirm "${removable[@]}"
}
