# Scintilla OS, Schritt 4: Entschlacken (Bereich "debloat").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Pakete, die Scintilla OS entfernt. Arch bringt kaum Überflüssiges mit. Rückgängig: sudo pacman -S <paket>
readonly BLOAT_PACKAGES=(
  discover # KDE-Softwarezentrum: zeigt ohne PackageKit nur Fehler; Pakete kommen über pacman und paru
)

# ── Schritt 4: Entschlacken ──────────────────────────────────────────────────

remove_bloat() {
  local pkg removable=()
  for pkg in "${BLOAT_PACKAGES[@]}"; do
    is_installed "$pkg" || continue
    # Trockentest: Hängt ein anderes Paket daran (z. B. plasma-meta an discover), bleibt das Paket,
    # statt dass pacman den ganzen Lauf mit einem Fehler abbricht.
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
  # -Rns entfernt auch die Einstellungen und Abhängigkeiten, die sonst niemand mehr braucht.
  sudo pacman -Rns --noconfirm "${removable[@]}"
}
