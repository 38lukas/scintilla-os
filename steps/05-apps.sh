# Scintilla OS, Schritt 7: Apps und Web-Apps installieren (Bereich "apps").
# Entfernen (Leistungsmodus-Helfer): sudo rm /usr/local/bin/scintilla-power /usr/share/polkit-1/actions/org.scintilla.power.policy

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh apps" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly WEB_APPS=(
  "crunchyroll|Crunchyroll|https://www.crunchyroll.com"
  "netflix|Netflix|https://www.netflix.com"
)

readonly APP_BROWSERS=(google-chrome\|chrome google-chrome-stable\|chrome chromium\|chromium brave-browser\|brave microsoft-edge\|msedge)

readonly AUR_APP_PACKAGES=(google-chrome visual-studio-code-bin)

readonly APP_PACKAGES=(discord spotify-launcher)

readonly WEB_APP_DIR="$HOME/.local/share/applications"

# pacman-contrib liefert checkupdates und paccache für scintilla-doctor und scintilla-updates.
readonly SCINTILLA_TOOL_PACKAGES=(pacman-contrib)

readonly SCINTILLA_COMMANDS=(scintilla-doctor scintilla-updates scintilla-install)

readonly SCINTILLA_BIN_DIR=/usr/local/bin

# Scintilla Orbit (eigenes Repo) ersetzt die alten App-Einträge; die Befehle oben ruft es auf.
readonly ORBIT_PACKAGES=(pyside6 python-psutil)
readonly ORBIT_REPO_URL=https://github.com/38lukas/scintilla-orbit.git
readonly ORBIT_DIR="$HOME/code/scintilla-orbit"
# ~/.local/bin liegt nicht immer im PATH, daher ein kleiner Starter in /usr/local/bin.
readonly ORBIT_WRAPPER='#!/bin/sh
# Scintilla OS: startet Scintilla Orbit des jeweiligen Benutzers (installiert von bash install.sh apps).
exec "$HOME/.local/bin/scintilla-orbit" "$@"'

# scintilla-power läuft über pkexec als root; die polkit-Aktion erlaubt das dem angemeldeten Benutzer ohne Passwort.
readonly POWER_COMMAND=scintilla-power
readonly POWER_POLICY_FILE=/usr/share/polkit-1/actions/org.scintilla.power.policy
readonly POWER_POLICY='<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1.0/policyconfig.dtd">
<!-- Scintilla OS: installiert von bash install.sh apps. -->
<policyconfig>
  <vendor>Scintilla OS</vendor>
  <action id="org.scintilla.power">
    <description>Switch the power mode or reboot into Windows</description>
    <message>Authentication is required to switch the power mode or reboot into Windows</message>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>yes</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">/usr/local/bin/scintilla-power</annotate>
  </action>
</policyconfig>'

# Frühere App-Einträge (Befehl|Titel), die Orbit ersetzt.
readonly OLD_SCINTILLA_LAUNCHERS=("scintilla-doctor|Scintilla Doctor" "scintilla-install|Scintilla Install" "scintilla-snapshot|Scintilla Snapshot")

# ── Schritt 7: Apps installieren ─────────────────────────────────────────────

# Installiert die Apps aus den offiziellen Quellen.
install_app_packages() { install_packages "${APP_PACKAGES[@]}"; }

# Installiert die Apps aus dem AUR.
install_aur_apps() { install_aur_packages "${AUR_APP_PACKAGES[@]}"; }

# ── Schritt 7.1: Web-Apps anlegen ────────────────────────────────────────────

# Gibt den ersten installierten Browser aus der Liste aus (Befehl|Kürzel).
web_app_browser() {
  local entry
  for entry in "${APP_BROWSERS[@]}"; do
    if command -v "${entry%%|*}" &>/dev/null; then
      printf '%s' "$entry"
      return
    fi
  done
}

# Legt die Web-Apps im App-Menü an.
install_web_apps() {
  local entry name title url file content browser host exec_line class_line
  mkdir -p "$WEB_APP_DIR"
  browser=$(web_app_browser)
  for entry in "${WEB_APPS[@]}"; do
    IFS='|' read -r name title url <<<"$entry"
    file="$WEB_APP_DIR/scintilla-$name.desktop"
    if [[ -n "$browser" ]]; then
      exec_line="${browser%%|*} --app=$url"
      host=${url#*://}
      host=${host%%/*}
      class_line="
StartupWMClass=${browser#*|}-${host}__-Default"
    else
      exec_line="xdg-open $url"
      class_line=''
    fi
    content="[Desktop Entry]
Type=Application
Name=$title
Comment=$title (web app)
Exec=$exec_line
Icon=$name
Terminal=false
Categories=AudioVideo;Video;Player;$class_line"
    if [[ -f "$file" && "$(<"$file")" == "$content" ]]; then
      installed "$title" "web app"
      continue
    fi
    installing "$title"
    printf '%s\n' "$content" >"$file"
  done
}

# ── Schritt 7.2: Scintilla-Befehle ───────────────────────────────────────────

# Installiert die Scintilla-Befehle aus bin/ nach /usr/local/bin und trägt den Repo-Ordner ein.
install_scintilla_commands() {
  local name
  for name in "${SCINTILLA_COMMANDS[@]}"; do
    sed "s|@REPO@|$SCRIPT_DIR|" "$SCRIPT_DIR/bin/$name" | install_if_changed "$SCINTILLA_BIN_DIR/$name" 755 "$name"
  done
}

# Installiert scintilla-power (Leistungsmodus, Neustart nach Windows) samt polkit-Aktion für pkexec.
install_power_helper() {
  install_if_changed "$SCINTILLA_BIN_DIR/$POWER_COMMAND" 755 "$POWER_COMMAND" <"$SCRIPT_DIR/bin/$POWER_COMMAND"
  install_if_changed "$POWER_POLICY_FILE" 644 "polkit action for $POWER_COMMAND" <<<"$POWER_POLICY"
}

# Entfernt die alten App-Einträge samt Symbol, aber nur, wenn der Eintrag von Scintilla stammt.
remove_old_scintilla_launchers() {
  local entry name title file
  for entry in "${OLD_SCINTILLA_LAUNCHERS[@]}"; do
    IFS='|' read -r name title <<<"$entry"
    file="$WEB_APP_DIR/$name.desktop"
    [[ -f "$file" ]] || continue
    if ! grep -qE "^Exec=konsole -e $SCINTILLA_BIN_DIR/$name( |$)" "$file"; then
      log "Keeping $file: not created by Scintilla"
      continue
    fi
    # Erst das Symbol: Bricht der Lauf dazwischen ab, findet der nächste den Eintrag noch.
    rm -f "$USER_ICON_DIR/$name.svg"
    rm -f "$file"
    applied "Removed the old app '$title' (Scintilla Orbit replaces it, the command $name stays)"
  done
}

# ── Schritt 7.3: Scintilla Orbit ─────────────────────────────────────────────

# Klont Scintilla Orbit oder holt neue Commits, wenn der Arbeitsbaum sauber ist; ohne Netz nur ein Hinweis.
sync_orbit_repo() {
  local before after
  if [[ ! -d "$ORBIT_DIR/.git" ]]; then
    if [[ -e "$ORBIT_DIR" ]]; then
      log "Not cloning Scintilla Orbit: $ORBIT_DIR exists but is no git repository"
      return
    fi
    installing "Scintilla Orbit ($ORBIT_DIR)"
    mkdir -p "${ORBIT_DIR%/*}"
    git clone -q "$ORBIT_REPO_URL" "$ORBIT_DIR" || log "Could not clone $ORBIT_REPO_URL (offline?). Run again later: bash install.sh apps"
    return
  fi
  if [[ -n "$(git -C "$ORBIT_DIR" status --porcelain 2>/dev/null)" ]]; then
    log "Not updating Scintilla Orbit: $ORBIT_DIR has uncommitted changes"
    return
  fi
  if ! git -C "$ORBIT_DIR" rev-parse --abbrev-ref '@{u}' &>/dev/null; then
    log "Not updating Scintilla Orbit: the branch in $ORBIT_DIR has no upstream"
    return
  fi
  before=$(git -C "$ORBIT_DIR" rev-parse HEAD)
  if ! git -C "$ORBIT_DIR" pull -q --ff-only; then
    log "Could not update Scintilla Orbit (offline, or the branch has diverged). Using the local copy."
    return
  fi
  after=$(git -C "$ORBIT_DIR" rev-parse HEAD)
  if [[ "$before" == "$after" ]]; then
    installed "Scintilla Orbit" "repository up to date"
  else
    applied "Updated Scintilla Orbit (${before:0:7} -> ${after:0:7})"
  fi
}

# Führt install.sh von Scintilla Orbit aus und gibt seine Zeilen im Stil dieses Installers aus.
run_orbit_install() {
  local out status=0 line tag text
  if [[ ! -f "$ORBIT_DIR/install.sh" ]]; then
    log "Skipping Scintilla Orbit: $ORBIT_DIR/install.sh is missing"
    return
  fi
  out=$(bash "$ORBIT_DIR/install.sh" 2>&1) || status=$?
  while IFS= read -r line; do
    if [[ "$line" =~ ^\[([A-Za-z]+)\][[:space:]]+(.*)$ ]]; then
      tag=${BASH_REMATCH[1]} text=${BASH_REMATCH[2]}
    else
      tag='' text=$line
    fi
    case $tag in
      Installed) installing "Scintilla Orbit: $text" ;;
      Unchanged) installed "Scintilla Orbit: $text" ;;
      # Den PATH-Hinweis und die Schlusszeile ersetzt der Starter in /usr/local/bin.
      Done) ;;
      Info) [[ "$text" == *"not in PATH"* ]] || log "Scintilla Orbit: $text" ;;
      *) [[ -z "$text" || "$text" == *"── Scintilla Orbit ──"* ]] || log "Scintilla Orbit: $text" ;;
    esac
  done <<<"$out"
  ((status == 0)) || log "Scintilla Orbit was not installed (see above). Fix it, then run: bash install.sh apps"
}

# Installiert Scintilla Orbit aus seinem Repo und den Befehl scintilla-orbit in /usr/local/bin.
install_orbit() {
  install_packages "${ORBIT_PACKAGES[@]}"
  sync_orbit_repo
  run_orbit_install
  install_if_changed "$SCINTILLA_BIN_DIR/scintilla-orbit" 755 scintilla-orbit <<<"$ORBIT_WRAPPER"
}

# Installiert die Scintilla-Befehle und Scintilla Orbit, das die alten App-Einträge ersetzt.
install_scintilla_apps() {
  install_packages "${SCINTILLA_TOOL_PACKAGES[@]}"
  install_scintilla_commands
  install_power_helper
  remove_old_scintilla_launchers
  install_orbit
}
