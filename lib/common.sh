# Scintilla OS: gemeinsame Hilfsfunktionen für alle Schritte.
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Einstellungen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Hier legt GNOME eigene Tastenkürzel ab: eine Liste von Pfaden, darunter je Name, Tasten und Befehl.
readonly MEDIA_KEYS=org.gnome.settings-daemon.plugins.media-keys
readonly SHORTCUT_SCHEMA=org.gnome.settings-daemon.plugins.media-keys.custom-keybinding
readonly SHORTCUT_DIR=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings

# Wird true nach dem ersten apt-get update eines Laufs (siehe apt_update). Nur noch für Bereiche, die noch nicht auf Arch portiert sind.
APT_UPDATED=false

# Farben für die Konsole, dieselben wie im Theme (Orange, Grün, Rot aus steps/07-theme.sh).
# Nur im Terminal: Wird die Ausgabe in eine Datei umgeleitet, bleiben die Steuerzeichen weg.
if [[ -t 1 ]]; then
  readonly C_ORANGE=$'\033[1;38;2;217;119;87m' C_GREEN=$'\033[1;38;2;169;188;133m'
  readonly C_YELLOW=$'\033[1;38;2;232;184;109m' C_RED=$'\033[1;38;2;224;108;117m'
  readonly C_DIM=$'\033[38;2;107;101;96m' C_BOLD=$'\033[1m' C_RESET=$'\033[0m'
else
  readonly C_ORANGE='' C_GREEN='' C_YELLOW='' C_RED='' C_DIM='' C_BOLD='' C_RESET=''
fi

# Breite der Trennlinien wie in scintilla-doctor: Terminalbreite, höchstens 80; ohne Terminal 80.
RULE_WIDTH=80
if [[ -t 1 ]]; then RULE_WIDTH=$(tput cols 2>/dev/null || echo 80); ((RULE_WIDTH <= 80)) || RULE_WIDTH=80; fi

# Zähler für die Zeile unter "Result": neu installiert, eingestellt, schon vorhanden.
COUNT_INSTALLING=0 COUNT_APPLIED=0 COUNT_INSTALLED=0

# Lesbare Namen für Pakete (pacman, AUR), Snaps und Erweiterungen in der Ausgabe.
# Fehlt ein Eintrag, erscheint der technische Name.
declare -rA DISPLAY_NAMES=(
  [curl]=curl [git]=Git [base-devel]="Build tools" [paru]="paru (AUR helper)" [konsole]=Konsole
  [claude-desktop]="Claude Desktop" [claude-code]="Claude Code"
  [google-chrome]="Google Chrome" [kwallet]=KWallet [xdg-desktop-portal-kde]="KDE desktop portal" [discover]=Discover
  [steam-installer]=Steam [mesa-vulkan-drivers:i386]="32-bit Vulkan drivers"
  [gamemode]=GameMode [mangohud]=MangoHud [goverlay]=GOverlay [discord]=Discord [heroic]="Heroic Games Launcher"
  [code]="Visual Studio Code" [papirus-icon-theme]="Papirus icons"
  [fonts-nunito]="Nunito font" [fonts-jetbrains-mono]="JetBrains Mono font"
  [simple-taskbar@sultech]="Simple Taskbar" [blur-my-shell@aunetx]="Blur My Shell"
  [rounded-window-corners@fxgn]="Rounded Window Corners"
  [fastfetch]=fastfetch [gnome-sushi]="File preview (Sushi)" [gradia]=Gradia [spotify]=Spotify
  [timeshift]=Timeshift [scintilla-snapshot]="Snapshot helper" [scintilla-updates]="Update overview"
  [scintilla-doctor]="Health check"
)

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Gibt den lesbaren Namen aus, z. B. steam-installer -> Steam.
name_of() { printf '%s' "${DISPLAY_NAMES[$1]:-$1}"; }

# Klammer-Spalte jeder Statuszeile, 13 Zeichen breit (passt für "[Installing] "). Argumente: Farbe, Wort.
tag() { printf '%s%-13s%s' "$1" "[$2]" "$C_RESET"; }

# Statusmeldung: [Info] Text
log() { tag "$C_DIM" Info; printf '%s\n' "$*"; }

# Trennlinie "── Titel ───…─── Zusatz" über die ganze Breite, wie in scintilla-doctor. Argumente: Titel, grauer Zusatz (optional).
rule() {
  local LC_ALL=C.UTF-8 extra=${2:+ $2} line fill
  # Mit UTF-8 zählt ${#…} Zeichen statt Bytes (─ und · sind mehrere Bytes).
  fill=$((RULE_WIDTH - ${#1} - 4 - ${#extra}))
  ((fill >= 3)) || fill=3
  printf -v line '%*s' "$fill" ''
  printf '%s── %s %s%s%s%s\n' "$C_ORANGE" "$1" "${line// /─}" "$C_DIM" "$extra" "$C_RESET"
}

# Überschrift für einen Bereich: Trennlinie mit Leerzeile davor. Argumente wie rule.
section() { printf '\n'; rule "$@"; }

# Etwas ist schon da (grün, Text grau). Argumente: technischer Name, optional Art (snap, extension).
# Ausgabe z. B.: [Installed]  Steam (steam-installer)  oder  [Installed]  Discord (snap)
installed() {
  local id=$1 kind=${2:-} name detail=''
  name=$(name_of "$id")
  # Den technischen Namen nur zeigen, wenn er sich vom lesbaren unterscheidet (Groß-/Kleinschreibung egal).
  [[ "${name,,}" == "${id,,}" ]] || detail=$id
  [[ -z "$kind" ]] || detail="$kind${detail:+: $detail}"
  COUNT_INSTALLED=$((COUNT_INSTALLED + 1))
  tag "$C_GREEN" Installed
  printf '%s%s%s%s\n' "$C_DIM" "$name" "${detail:+ ($detail)}" "$C_RESET"
}

# Etwas wurde eingestellt (grün, Text grau), z. B.: [Applied]    Scintilla Theme
applied() {
  COUNT_APPLIED=$((COUNT_APPLIED + 1))
  tag "$C_GREEN" Applied
  printf '%s%s%s\n' "$C_DIM" "$*" "$C_RESET"
}

# Etwas wird gerade installiert (gelb, Namen fett). Argumente: ein oder mehrere technische Namen.
# Ausgabe z. B.: [Installing] MangoHud, GOverlay
installing() {
  local id names=() joined
  for id in "$@"; do names+=("$(name_of "$id")"); done
  printf -v joined '%s, ' "${names[@]}"
  COUNT_INSTALLING=$((COUNT_INSTALLING + 1))
  tag "$C_YELLOW" Installing
  printf '%s%s%s\n' "$C_BOLD" "${joined%, }" "$C_RESET"
}

# Nächster Schritt für Lukas nach dem Lauf (Klammer orange), z. B.: [Next]       Run 'claude' to sign in.
next_step() { tag "$C_ORANGE" Next; printf '%s\n' "$*"; }

# Zählt den Lauf zusammen: "3 installed · 5 applied · 40 already set up". Zahlen über 0 farbig, sonst grau.
result_line() {
  local c_new=$C_DIM c_set=$C_DIM
  ((COUNT_INSTALLING == 0)) || c_new=$C_YELLOW
  ((COUNT_APPLIED == 0)) || c_set=$C_GREEN
  printf '%s%s installed%s · %s%s applied%s · %s%s already set up%s\n' \
    "$c_new" "$COUNT_INSTALLING" "$C_RESET" "$c_set" "$COUNT_APPLIED" "$C_RESET" "$C_DIM" "$COUNT_INSTALLED" "$C_RESET"
}

# Fehlermeldung auf stderr: [Error] rot, Text fett, danach Abbruch.
die() { { tag "$C_RED" Error; printf '%s%s%s\n' "$C_BOLD" "$*" "$C_RESET"; } >&2; exit 1; }

# Gibt die Einträge einer gsettings-Liste aus, einen pro Zeile.
# Aus "['a', 'b']" wird "a" und "b"; eine leere Liste ("@as []") ergibt nichts.
list_items() {
  local value
  value=$(gsettings get "$1" "$2")
  value=${value#@as }
  value=${value#[}
  value=${value%]}
  tr ',' '\n' <<<"$value" | sed -E "s/^ *'//; s/' *$//" | grep -v '^$' || true
}

# Fügt einen Eintrag zu einer gsettings-Liste hinzu (Schema, Schlüssel, Eintrag), wenn er fehlt.
list_add() {
  local items
  mapfile -t items < <(list_items "$1" "$2")
  printf '%s\n' "${items[@]}" | grep -qxF "$3" && return 0
  items+=("$3")
  list_write "$1" "$2" "${items[@]}"
}

# Entfernt einen Eintrag aus einer gsettings-Liste (Schema, Schlüssel, Eintrag).
list_remove() {
  local items keep=() item
  mapfile -t items < <(list_items "$1" "$2")
  for item in "${items[@]}"; do
    [[ "$item" == "$3" ]] || keep+=("$item")
  done
  list_write "$1" "$2" "${keep[@]}"
}

# Schreibt eine gsettings-Liste neu (Schema, Schlüssel, Einträge…).
list_write() {
  local schema=$1 key=$2 out='' item
  shift 2
  for item in "$@"; do out+="${out:+, }'$item'"; done
  if [[ -n "$out" ]]; then
    gsettings set "$schema" "$key" "[$out]"
  else
    gsettings set "$schema" "$key" '@as []'
  fi
}

# Installiert Inhalt von stdin als Systemdatei (Ziel, Rechte), nur wenn er abweicht. Name für die Ausgabe: $3.
install_if_changed() {
  local dest=$1 mode=$2 name=$3 tmp
  tmp=$(mktemp)
  cat >"$tmp"
  if [[ -f "$dest" ]] && cmp -s "$tmp" "$dest"; then
    installed "$name"
  else
    installing "$name"
    sudo install -D -m "$mode" "$tmp" "$dest"
  fi
  rm -f "$tmp"
}

# Eigene App-Symbole des Benutzers (SVG); GNOME findet sie dort über ihren Namen.
readonly USER_ICON_DIR="$HOME/.local/share/icons/hicolor/scalable/apps"

# Wie install_if_changed, aber für Dateien des Benutzers (ohne sudo). Argumente: Ziel, Name für die Ausgabe.
write_if_changed() {
  local dest=$1 name=$2 content
  content=$(cat)
  if [[ -f "$dest" && "$(<"$dest")" == "$content" ]]; then
    installed "$name"
    return
  fi
  installing "$name"
  mkdir -p "${dest%/*}"
  printf '%s\n' "$content" >"$dest"
}

# Löscht den Block zwischen zwei Markierungszeilen (Datei, Anfang, Ende). Fehlt die Endmarkierung, bleibt die
# Datei unverändert und die Funktion endet mit Fehler: sonst würde alles bis zum Dateiende gelöscht.
# awk vergleicht ganze Zeilen wörtlich (Markierungen sind kein Suchmuster); cat statt mv erhält die Dateirechte.
remove_marked_block() {
  local file=$1 begin=$2 end=$3 tmp
  grep -qxF -- "$begin" "$file" || return 0
  if ! grep -qxF -- "$end" "$file"; then
    log "Not changing $file: the line '$end' is missing below '$begin'. Fix it by hand."
    return 1
  fi
  tmp=$(mktemp)
  # Über ENVIRON statt -v, weil awk in -v-Werten Backslashes auswertet.
  B=$begin E=$end awk '$0 == ENVIRON["B"] { skip = 1 } !skip { print } skip && $0 == ENVIRON["E"] { skip = 0 }' "$file" >"$tmp"
  cat "$tmp" >"$file"
  rm -f "$tmp"
}

# Setzt eine Einstellung der Erweiterung Simple Taskbar (Schlüssel, Wert). Ihr Schema liegt im Erweiterungsordner,
# nicht im System; fehlt die Erweiterung, passiert nichts.
readonly TASKBAR_SCHEMA_DIR="$HOME/.local/share/gnome-shell/extensions/simple-taskbar@sultech/schemas"
taskbar_set() {
  [[ -f "$TASKBAR_SCHEMA_DIR/gschemas.compiled" ]] || return 0
  GSETTINGS_SCHEMA_DIR="$TASKBAR_SCHEMA_DIR" gsettings set org.gnome.shell.extensions.simple-taskbar "$1" "$2"
}

# Wahr, wenn das Paket installiert ist (pacman kennt auch Pakete aus dem AUR).
is_installed() { pacman -Q "$1" &>/dev/null; }

# Lädt die apt-Paketlisten, höchstens einmal pro Lauf. Nur noch für Bereiche, die noch nicht auf Arch portiert sind.
apt_update() {
  [[ "$APT_UPDATED" == true ]] && return 0
  sudo apt-get update
  APT_UPDATED=true
}

# Meldet vorhandene Pakete als installiert und installiert die fehlenden mit dem Befehl davor.
# Argumente: Installationsbefehl in Anführungszeichen, danach die Paketnamen.
install_missing() {
  local pkg missing=() cmd
  read -ra cmd <<<"$1"
  shift
  for pkg in "$@"; do
    if is_installed "$pkg"; then installed "$pkg"; else missing+=("$pkg"); fi
  done
  # Nichts fehlt: nichts zu tun.
  if ((${#missing[@]} == 0)); then
    return
  fi
  installing "${missing[@]}"
  "${cmd[@]}" "${missing[@]}"
}

# Installiert Pakete aus den offiziellen Arch-Quellen, die fehlen.
install_packages() { install_missing "sudo pacman -S --needed --noconfirm" "$@"; }

# Installiert Pakete aus dem AUR, die fehlen. paru läuft als normaler Benutzer und fragt selbst nach dem Passwort.
install_aur_packages() {
  command -v paru >/dev/null || die "paru is missing. Run first: bash install.sh base"
  install_missing "paru -S --needed --noconfirm" "$@"
}

# Installiert Snaps, die fehlen. Form: name oder name:classic (Snap ohne Sandbox).
install_snaps() {
  local entry name
  for entry in "$@"; do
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

# Legt eigene GNOME-Tastenkürzel an. Form je Eintrag: "Kennung|Tasten|Name|Befehl".
apply_shortcuts() {
  local entry id keys name command path
  for entry in "$@"; do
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
