# Scintilla OS, Schritt 8: Apps installieren (Bereich "apps").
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

# Tastenkürzel für Apps, gleiche Form wie in steps/04-claude.sh: "Kennung|Tasten|Name|Befehl".
# Super+Shift+S wie in Windows: Bereich wählen, danach öffnet er sich in Gradia zum Bearbeiten.
# Die Druck-Taste bleibt bei GNOMEs eingebautem Screenshot.
# Rückgängig: Einstellungen → Tastatur → Tastenkürzel → Eigene Tastenkürzel, Eintrag löschen.
readonly APP_SHORTCUTS=(
  "scintilla-screenshot|<Shift><Super>s|Screenshot (Gradia)|gradia --screenshot=INTERACTIVE"
)

# Befehl scintilla-updates: zeigt vor einem Upgrade, welche apt-Updates anstehen (Vorlage im Repo).
# Die App "Scintilla Doctor" ruft ihn auf. Rückgängig: sudo rm /usr/local/bin/scintilla-updates
readonly UPDATES_HELPER_SRC="$SCRIPT_DIR/bin/scintilla-updates"
readonly UPDATES_HELPER=/usr/local/bin/scintilla-updates
# Befehl scintilla-doctor: Gesundheitscheck, der nur liest (Vorlage im Repo).
# Rückgängig: sudo rm /usr/local/bin/scintilla-doctor
readonly DOCTOR_HELPER_SRC="$SCRIPT_DIR/bin/scintilla-doctor"
readonly DOCTOR_HELPER=/usr/local/bin/scintilla-doctor
# App-Einträge "Scintilla Doctor" (Prüfungen und Updates, danach auf Wunsch installieren) und "Scintilla Install"
# (startet install.sh aus diesem Ordner im Terminal). Symbole aus assets/icons.
# Rückgängig: rm ~/.local/share/applications/scintilla-{doctor,install}.desktop
#             ~/.local/share/icons/hicolor/scalable/apps/scintilla-{doctor,install}.svg
readonly DOCTOR_LAUNCHER="$HOME/.local/share/applications/scintilla-doctor.desktop"
# Frühere App "Scintilla Updates", in "Scintilla Doctor" aufgegangen: wird beim Lauf entfernt.
readonly OLD_UPDATES_LAUNCHER="$HOME/.local/share/applications/scintilla-updates.desktop"
readonly INSTALL_LAUNCHER="$HOME/.local/share/applications/scintilla-install.desktop"

# ── Schritt 8: Apps installieren ─────────────────────────────────────────────

# Installiert die App-Pakete, die noch fehlen.
install_app_packages() { install_packages "${APP_PACKAGES[@]}"; }

# Installiert die App-Snaps, die noch fehlen.
install_app_snaps() { install_snaps "${APP_SNAPS[@]}"; }

# Legt die Tastenkürzel für Apps an (Super+Shift+S: Screenshot).
apply_app_shortcuts() { apply_shortcuts "${APP_SHORTCUTS[@]}"; }

# ── Schritt 8.1: Updates prüfen und Scintilla-Apps ───────────────────────────

# Installiert den Befehl scintilla-updates (aktualisiert ihn, wenn er abweicht). @REPO@ wird dieser Repo-Ordner,
# damit er neue Scintilla-Commits auf GitHub findet.
install_updates_helper() {
  sed "s|@REPO@|$SCRIPT_DIR|" "$UPDATES_HELPER_SRC" | install_if_changed "$UPDATES_HELPER" 755 scintilla-updates
}

# Installiert den Befehl scintilla-doctor (aktualisiert ihn, wenn er abweicht) und seinen App-Eintrag.
install_doctor_helper() {
  local old
  install_if_changed "$DOCTOR_HELPER" 755 scintilla-doctor <"$DOCTOR_HELPER_SRC"
  write_if_changed "$USER_ICON_DIR/scintilla-doctor.svg" "Doctor icon" <"$SCRIPT_DIR/assets/icons/scintilla-doctor.svg"
  write_if_changed "$DOCTOR_LAUNCHER" "Scintilla Doctor app" <<EOF
[Desktop Entry]
Type=Application
Name=Scintilla Doctor
Comment=Check the system health and install updates
Exec=ptyxis --new-window -- $DOCTOR_HELPER --app
TryExec=$DOCTOR_HELPER
Icon=scintilla-doctor
Terminal=false
Categories=System;
EOF
  # Die alte App "Scintilla Updates" würde sonst neben "Scintilla Doctor" im Menü stehen bleiben.
  for old in "$OLD_UPDATES_LAUNCHER" "$USER_ICON_DIR/scintilla-updates.svg"; do
    [[ -e "$old" ]] || continue
    rm -f "$old"
    log "Removed old Scintilla Updates app file: $old"
  done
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
