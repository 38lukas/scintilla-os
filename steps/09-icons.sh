# Scintilla OS, Schritt 11: eigene Icons für System-Apps (Bereich "icons").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Eigene Icons im Repo: assets/icons/apps/<App-Kennung>.png, z. B. org.gnome.Settings.png für „Einstellungen“.
# Die Kennung ist der Dateiname des Starters ohne .desktop (ls /usr/share/applications).
# Ein neues Icon braucht nur eine neue Datei dort, keinen Code.
readonly APP_ICON_SRC_DIR="$SCRIPT_DIR/assets/icons/apps"
# Ablage der Icons beim Benutzer.
readonly APP_ICON_DIR="$HOME/.local/share/icons/scintilla"
# Orte der Original-Starter: apt-Pakete und Snaps.
readonly APP_LAUNCHER_DIRS=(/usr/share/applications /var/lib/snapd/desktop/applications)
# Rückgängig für eine App: rm ~/.local/share/applications/<App-Kennung>.desktop, dann ab- und anmelden.
# Ordnerfarbe: Papirus' blaue Ordner in Scintilla-Orange, als Überlagerung im Benutzerordner. GTK und GNOME Shell
# suchen ein Theme in allen Icon-Ordnern, der Benutzerordner gewinnt; alle anderen Icons kommen weiter aus dem System.
# Rückgängig: rm -r ~/.local/share/icons/Papirus-Dark
readonly PAPIRUS_SRC=/usr/share/icons/Papirus
readonly FOLDER_OVERLAY="$HOME/.local/share/icons/Papirus-Dark"
# Papirus-Blau → Scintilla: Vorderseite, Rückseite, Symbol auf dem Ordner (Farben wie steps/06-theme.sh).
readonly FOLDER_RECOLOR='s/#5294e2/#D97757/gI; s/#4877b1/#B5603F/gI; s/#1d344f/#3D1F14/gI'
# Startknopf der Taskleiste (Simple Taskbar): Scintilla-Funke statt GNOME-Fuß (erzeugt von tools/make-icons.py).
# Rückgängig: Simple Taskbar → Einstellungen → Startmenü → Icon, oder
#   GSETTINGS_SCHEMA_DIR=~/.local/share/gnome-shell/extensions/simple-taskbar@sultech/schemas \
#   gsettings reset org.gnome.shell.extensions.simple-taskbar start-button-custom-icon
readonly START_ICON_SRC="$SCRIPT_DIR/assets/icons/scintilla-start.svg"
readonly START_ICON="$USER_ICON_DIR/scintilla-start.svg"

# ── Schritt 11: Icons ersetzen ───────────────────────────────────────────────

# Kopiert jedes Icon zum Benutzer und legt eine Kopie des Starters an, die darauf zeigt.
# Die Kopie entsteht bei jedem Lauf neu aus dem Original, damit Änderungen durch Updates ankommen.
apply_app_icons() {
  local src id dir original="" icon
  shopt -s nullglob
  local icons=("$APP_ICON_SRC_DIR"/*.png)
  shopt -u nullglob
  if ((${#icons[@]} == 0)); then
    log "No custom app icons in assets/icons/apps, skipping"
    return
  fi
  for src in "${icons[@]}"; do
    id=$(basename "$src" .png)
    original=""
    for dir in "${APP_LAUNCHER_DIRS[@]}"; do
      [[ -f "$dir/$id.desktop" ]] && { original="$dir/$id.desktop"; break; }
    done
    if [[ -z "$original" ]]; then
      log "Skipping icon $id: app is not installed"
      continue
    fi
    # PNG ist binär: vergleichen und kopieren statt write_if_changed (das arbeitet mit Text).
    icon="$APP_ICON_DIR/$id.png"
    if ! cmp -s "$src" "$icon"; then
      mkdir -p "$APP_ICON_DIR"
      cp "$src" "$icon"
    fi
    # Absoluter Pfad: unabhängig vom Icon-Theme (Papirus würde sonst sein eigenes Icon zeigen).
    sed "s|^Icon=.*|Icon=$icon|" "$original" \
      | write_if_changed "$HOME/.local/share/applications/$id.desktop" "Icon: $id"
  done
}

# Legt das Funken-Symbol ab und stellt es als Icon des Startknopfs ein.
apply_start_icon() {
  write_if_changed "$START_ICON" "Start button icon" <"$START_ICON_SRC"
  taskbar_set start-button-custom-icon "$START_ICON"
}

# Färbt jeden Ordner-Namen, der in Papirus (auch über Zwischenschritte) auf eine blaue Variante zeigt, um und legt ihn in die Überlagerung.
# Größen, die in Papirus nur Verweise sind (z. B. 48x48@2x → 48x48), werden ebenso Verweise.
apply_folder_color() {
  if [[ ! -d "$PAPIRUS_SRC" ]]; then
    log "Skipping folder color: Papirus is not installed (run 'bash install.sh theme' first)"
    return
  fi
  local dir size link target dest changed=0
  for dir in "$PAPIRUS_SRC"/*/; do
    size=$(basename "$dir")
    if [[ -L "${dir%/}" ]]; then
      # -L zusätzlich: Ein Verweis auf eine (noch) leere Größe zählt sonst als fehlend.
      [[ -e "$FOLDER_OVERLAY/$size" || -L "$FOLDER_OVERLAY/$size" ]] || { mkdir -p "$FOLDER_OVERLAY"; ln -s "$(readlink "${dir%/}")" "$FOLDER_OVERLAY/$size"; }
      continue
    fi
    [[ -d "$dir/places" ]] || continue
    for link in "$dir"places/*; do
      [[ -L "$link" ]] || continue
      # Ganz auflösen: Viele Namen zeigen über Zwischenschritte auf Blau (inode-directory → folder → folder-blue).
      target=$(readlink -f "$link")
      [[ "$(basename "$target")" == *-blue* && -f "$target" ]] || continue
      dest="$FOLDER_OVERLAY/$size/places/$(basename "$link")"
      if ! sed "$FOLDER_RECOLOR" "$target" | cmp -s - "$dest"; then
        mkdir -p "${dest%/*}"
        sed "$FOLDER_RECOLOR" "$target" >"$dest"
        changed=1
      fi
    done
  done
  if ((changed)); then installing "Folder color (Scintilla orange)"; else installed "Folder color (Scintilla orange)"; fi
}
