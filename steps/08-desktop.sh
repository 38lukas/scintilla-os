# Scintilla OS, Schritt 10: Desktop einrichten: Taskleiste, App-Ordner, Startknopf (Bereich "desktop").
# Läuft nach dem Theme, weil taskbar_set die Erweiterung Simple Taskbar aus dem Bereich "theme" braucht.
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh desktop" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Apps, die in der Taskleiste angeheftet werden (Namen der .desktop-Dateien). Fehlt eine App noch,
# blendet GNOME sie aus, bis sie installiert ist. Vorhandene Pins bleiben, neue kommen hinten dazu.
# Rückgängig: in der Taskleiste Rechtsklick → Lösen.
readonly PINNED_APPS=(com.anthropic.Claude.desktop org.gnome.Ptyxis.desktop steam.desktop discord_discord.desktop)

# Ordner in der App-Übersicht (Super-Taste). Form: id|Anzeigename|Kategorien|Apps.
# Kategorien und Apps sind mit ; getrennt. Kategorien sammeln jede App ein, die sie in ihrer .desktop-Datei
# trägt, auch später installierte. Apps nennen einzelne .desktop-Dateien. Ohne Anzeigenamen wird ein
# vorhandener Ordner (hier Ubuntus "System") nur ergänzt, sein Name bleibt.
# Hinzugefügt wird nur, nie entfernt: eigene Ordner und von Hand einsortierte Apps bleiben.
#   Entertainment: Streaming-Web-Apps aus dem Bereich "entertainment" (Kategorie AudioVideo).
#   Gaming: Steam, GOverlay und alle weiteren Spiele (Kategorie Game), dazu Discord.
#   System: Systemmonitor, Nvidia-Einstellungen, Updates und Erweiterungen.
# Rückgängig: gsettings reset-recursively org.gnome.desktop.app-folders.folder:/org/gnome/desktop/app-folders/folders/<id>/
#             und die id aus "gsettings get org.gnome.desktop.app-folders folder-children" entfernen.
readonly APP_FOLDERS=(
  "Scintilla-Entertainment|Unterhaltung|AudioVideo|"
  "Scintilla-Gaming|Gaming|Game|discord_discord.desktop"
  "System|||net.nokyan.Resources.desktop;nvidia-settings.desktop;update-manager.desktop;org.gnome.Shell.Extensions.desktop"
)
readonly FOLDERS_SCHEMA=org.gnome.desktop.app-folders

# Startknopf der Taskleiste (Simple Taskbar): Scintilla-Funke statt GNOME-Fuß (erzeugt von tools/make-icons.py).
# Rückgängig: Simple Taskbar → Einstellungen → Startmenü → Icon, oder
#   GSETTINGS_SCHEMA_DIR=~/.local/share/gnome-shell/extensions/simple-taskbar@sultech/schemas \
#   gsettings reset org.gnome.shell.extensions.simple-taskbar start-button-custom-icon
readonly START_ICON_SRC="$SCRIPT_DIR/assets/icons/scintilla-start.svg"
readonly START_ICON="$USER_ICON_DIR/scintilla-start.svg"

# ── Schritt 10: Desktop einrichten ───────────────────────────────────────────

# Heftet die Apps an die Taskleiste (Simple Taskbar und Ubuntus Dock nutzen dieselbe Favoritenliste).
pin_apps() {
  local app
  for app in "${PINNED_APPS[@]}"; do
    list_add org.gnome.shell favorite-apps "$app"
  done
  applied "Pinned apps: Claude, Terminal, Steam, Discord"
}

# Legt die Ordner in der App-Übersicht an oder ergänzt sie. Läuft gefahrlos mehrfach, weil nur Fehlendes dazukommt.
set_app_folders() {
  local entry id title categories apps item folder names=() items
  for entry in "${APP_FOLDERS[@]}"; do
    IFS='|' read -r id title categories apps <<<"$entry"
    # Jeder Ordner hat eigene Einstellungen unter seinem Pfad; folder-children macht ihn sichtbar.
    folder="$FOLDERS_SCHEMA.folder:/org/gnome/desktop/app-folders/folders/$id/"
    list_add "$FOLDERS_SCHEMA" folder-children "$id"
    if [[ -n "$title" ]]; then
      # Fester Name statt Übersetzungsdatei.
      gsettings set "$folder" name "$title"
      gsettings set "$folder" translate false
    fi
    IFS=';' read -ra items <<<"$categories"
    for item in "${items[@]}"; do list_add "$folder" categories "$item"; done
    IFS=';' read -ra items <<<"$apps"
    for item in "${items[@]}"; do list_add "$folder" apps "$item"; done
    names+=("${title:-$id}")
  done
  applied "App folders: $(IFS=','; printf '%s' "${names[*]}" | sed 's/,/, /g')"
}

# Den Aktivitäten-Knopf (Arbeitsflächen-Anzeige neben dem Startknopf) ausblenden. Super öffnet die Übersicht weiter.
hide_activities_button() { taskbar_set activities-button-visible false; }

# Legt das Funken-Symbol ab und stellt es als Icon des Startknopfs ein.
apply_start_icon() {
  write_if_changed "$START_ICON" "Start button icon" <"$START_ICON_SRC"
  taskbar_set start-button-custom-icon "$START_ICON"
}
