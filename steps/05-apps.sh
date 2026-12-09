# Scintilla OS, Schritt 7: Apps installieren (Bereich "apps").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh apps" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Apps als Snap. Form: name oder name:classic.
# "classic" heißt: Der Snap läuft ohne Sandbox, weil er wie VS Code auf alle Dateien und Programme zugreifen muss.
#   code: Visual Studio Code, veröffentlicht von Microsoft selbst. Aktualisiert sich von allein.
#   gradia: Screenshots bearbeiten (GNOME-App): Pfeile, Text, Markierungen, Schwärzen, Hintergrund und
#           Rahmen. Veröffentlicht vom Entwickler Alexander Vanhee selbst, nicht in Ubuntus Quellen.
#   spotify: Musik-Streaming, veröffentlicht von Spotify selbst (verifiziert). Landet im Ordner „Unterhaltung“.
# Rückgängig: sudo snap remove <name>
readonly APP_SNAPS=(code:classic gradia spotify)

# Apps als apt-Paket aus Ubuntus eigenen Quellen.
#   gnome-sushi: Vorschau im Dateimanager. Datei markieren und Leertaste drücken.
# Rückgängig: sudo apt remove <name>
readonly APP_PACKAGES=(gnome-sushi)

# Tastenkürzel für Apps, gleiche Form wie in steps/03-claude.sh: "Kennung|Tasten|Name|Befehl".
# Super+Shift+S wie in Windows: Bereich wählen, danach öffnet er sich in Gradia zum Bearbeiten.
# Die Druck-Taste bleibt bei GNOMEs eingebautem Screenshot.
# Rückgängig: Einstellungen → Tastatur → Tastenkürzel → Eigene Tastenkürzel, Eintrag löschen.
readonly APP_SHORTCUTS=(
  "scintilla-screenshot|<Shift><Super>s|Screenshot (Gradia)|gradia --screenshot=INTERACTIVE"
)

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

# Befehl scintilla-updates: zeigt vor einem Upgrade, welche apt-Updates anstehen (Vorlage im Repo).
# Rückgängig: sudo rm /usr/local/bin/scintilla-updates
readonly UPDATES_HELPER_SRC="$SCRIPT_DIR/assets/scintilla-updates"
readonly UPDATES_HELPER=/usr/local/bin/scintilla-updates
# App-Einträge "Scintilla Updates" (Übersicht, danach auf Wunsch installieren) und "Scintilla Install"
# (startet install.sh aus diesem Ordner im Terminal). Symbole aus assets/icons.
# Rückgängig: rm ~/.local/share/applications/scintilla-{updates,install}.desktop
#             ~/.local/share/icons/hicolor/scalable/apps/scintilla-{updates,install}.svg
readonly UPDATES_LAUNCHER="$HOME/.local/share/applications/scintilla-updates.desktop"
readonly INSTALL_LAUNCHER="$HOME/.local/share/applications/scintilla-install.desktop"

# ── Schritt 7: Apps installieren ─────────────────────────────────────────────

# Installiert die App-Pakete, die noch fehlen.
install_app_packages() {
  local pkg missing=()
  for pkg in "${APP_PACKAGES[@]}"; do
    if is_installed "$pkg"; then installed "$pkg"; else missing+=("$pkg"); fi
  done
  if ((${#missing[@]} == 0)); then
    return
  fi
  installing "${missing[@]}"
  sudo apt-get update
  sudo apt-get install -y "${missing[@]}"
}

# Installiert die App-Snaps, die noch fehlen.
install_app_snaps() {
  local entry name
  for entry in "${APP_SNAPS[@]}"; do
    name=${entry%%:*}
    if snap list "$name" &>/dev/null; then
      installed "$name" snap
      continue
    fi
    installing "$name"
    if [[ "$entry" == *:classic ]]; then
      sudo snap install "$name" --classic
    else
      sudo snap install "$name"
    fi
  done
}

# Legt die Tastenkürzel für Apps an (Super+Shift+S: Screenshot). Nutzt die Pfade aus steps/03-claude.sh.
apply_app_shortcuts() {
  local entry id keys name command path
  for entry in "${APP_SHORTCUTS[@]}"; do
    IFS='|' read -r id keys name command <<<"$entry"
    path="$SHORTCUT_DIR/$id/"
    gsettings set "$SHORTCUT_SCHEMA:$path" name "$name"
    gsettings set "$SHORTCUT_SCHEMA:$path" binding "$keys"
    gsettings set "$SHORTCUT_SCHEMA:$path" command "$command"
    # Erst durch den Eintrag in der Liste kennt GNOME das Kürzel.
    list_add "$MEDIA_KEYS" custom-keybindings "$path"
    applied "Shortcut $keys: $name"
  done
}

# ── Schritt 7.1: App-Ordner ──────────────────────────────────────────────────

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

# ── Schritt 7.2: Updates prüfen und Scintilla-Apps ──────────────────────────────────────────────

# Installiert den Befehl scintilla-updates (aktualisiert ihn, wenn er abweicht) und seinen App-Eintrag.
install_updates_helper() {
  install_if_changed "$UPDATES_HELPER" 755 scintilla-updates <"$UPDATES_HELPER_SRC"
  write_if_changed "$USER_ICON_DIR/scintilla-updates.svg" "Updates icon" <"$SCRIPT_DIR/assets/icons/scintilla-updates.svg"
  write_if_changed "$UPDATES_LAUNCHER" "Scintilla Updates app" <<EOF
[Desktop Entry]
Type=Application
Name=Scintilla Updates
Comment=Show pending updates and install them
Exec=ptyxis --new-window -- $UPDATES_HELPER --app
TryExec=$UPDATES_HELPER
Icon=scintilla-updates
Terminal=false
Categories=System;
EOF
}

# App-Eintrag "Scintilla Install": install.sh im Terminal, Fenster bleibt bis Enter offen.
install_install_launcher() {
  # Der Pfad steht ungeschützt in der Exec-Zeile; mit Leerzeichen würde er dort zerfallen.
  if [[ "$SCRIPT_DIR" == *[[:space:]]* ]]; then
    log "Skipping Scintilla Install app: the repository path contains spaces"
    return
  fi
  write_if_changed "$USER_ICON_DIR/scintilla-install.svg" "Install icon" <"$SCRIPT_DIR/assets/icons/scintilla-install.svg"
  write_if_changed "$INSTALL_LAUNCHER" "Scintilla Install app" <<EOF
[Desktop Entry]
Type=Application
Name=Scintilla Install
Comment=Run install.sh to set up or update Scintilla OS
Exec=ptyxis --new-window -d $SCRIPT_DIR -- bash -c "bash install.sh; read -rp 'Press Enter to close. ' _"
TryExec=ptyxis
Icon=scintilla-install
Terminal=false
Categories=System;
EOF
}
