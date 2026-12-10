# Scintilla OS: gemeinsame Hilfsfunktionen für alle Schritte.
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Einstellungen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Erwarteter Fingerabdruck des Signaturschlüssels von Anthropic (für Desktop-App und Claude Code gleich).
readonly CLAUDE_KEY_FPR=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE

# Hier legt GNOME eigene Tastenkürzel ab: eine Liste von Pfaden, darunter je Name, Tasten und Befehl.
readonly MEDIA_KEYS=org.gnome.settings-daemon.plugins.media-keys
readonly SHORTCUT_SCHEMA=org.gnome.settings-daemon.plugins.media-keys.custom-keybinding
readonly SHORTCUT_DIR=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings

# Wird true nach dem ersten apt-get update eines Laufs (siehe apt_update). Eine neue Paketquelle setzt es zurück.
APT_UPDATED=false

# Farben für die Konsole, dieselben wie im Theme (Orange, Grün, Rot aus steps/07-theme.sh).
# Nur im Terminal: Wird die Ausgabe in eine Datei umgeleitet, bleiben die Steuerzeichen weg.
if [[ -t 1 ]]; then
  readonly C_ORANGE=$'\033[1;38;2;217;119;87m' C_GREEN=$'\033[1;38;2;169;188;133m'
  readonly C_YELLOW=$'\033[1;38;2;232;184;109m' C_RED=$'\033[1;38;2;224;108;117m'
  readonly C_DIM=$'\033[38;2;107;101;96m' C_RESET=$'\033[0m'
else
  readonly C_ORANGE='' C_GREEN='' C_YELLOW='' C_RED='' C_DIM='' C_RESET=''
fi

# Lesbare Namen für Pakete, Snaps und Erweiterungen in der Ausgabe.
# Fehlt ein Eintrag, erscheint der technische Name.
declare -rA DISPLAY_NAMES=(
  [curl]=curl [git]=Git [gnupg]=GnuPG
  [claude-desktop]="Claude Desktop" [claude-code]="Claude Code"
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

# Gemeinsamer Anfang jeder Zeile: [Scintilla] in Orange.
prefix() { printf '%s[Scintilla]%s ' "$C_ORANGE" "$C_RESET"; }

# Statusmeldung: [Scintilla] Text
log() { prefix; printf '%s\n' "$*"; }

# Überschrift für einen Bereich, mit Leerzeile davor: [Scintilla] ━━ Gaming ━━━━━━
# Die Linie wird so lang, dass alle Überschriften gleich breit sind.
section() {
  local line
  printf -v line '%*s' $((40 - ${#1})) ''
  printf '\n'; prefix
  printf '%s━━ %s %s%s\n' "$C_ORANGE" "$1" "${line// /━}" "$C_RESET"
}

# Etwas ist schon da (grün). Argumente: technischer Name, optional Art (snap, extension).
# Ausgabe z. B.: [Installed]  Steam (steam-installer)  oder  [Installed]  Discord (snap)
installed() {
  local id=$1 kind=${2:-} name detail=''
  name=$(name_of "$id")
  # Den technischen Namen nur zeigen, wenn er sich vom lesbaren unterscheidet (Groß-/Kleinschreibung egal).
  [[ "${name,,}" == "${id,,}" ]] || detail=$id
  [[ -z "$kind" ]] || detail="$kind${detail:+: $detail}"
  prefix
  printf '%s[Installed]%s  %s' "$C_GREEN" "$C_RESET" "$name"
  [[ -z "$detail" ]] || printf ' %s(%s)%s' "$C_DIM" "$detail" "$C_RESET"
  printf '\n'
}

# Etwas wurde eingestellt (grün), z. B.: [Applied]    Scintilla Theme
applied() { prefix; printf '%s[Applied]%s    %s\n' "$C_GREEN" "$C_RESET" "$*"; }

# Etwas wird gerade installiert (gelb). Argumente: ein oder mehrere technische Namen.
# Ausgabe z. B.: [Installing] MangoHud, GOverlay
installing() {
  local id names=()
  for id in "$@"; do names+=("$(name_of "$id")"); done
  prefix
  printf '%s[Installing]%s ' "$C_YELLOW" "$C_RESET"
  (IFS=','; printf '%s\n' "${names[*]}" | sed 's/,/, /g')
}

# Fehlermeldung: [Scintilla] [Error] Text (rot), danach Abbruch.
die() { prefix >&2; printf '%s[Error]%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }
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

# Wahr, wenn das Paket vollständig installiert ist.
is_installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'; }

# Lädt die Paketlisten, höchstens einmal pro Lauf: Danach ändern sich die Quellen nur durch
# add_anthropic_repo oder eine neue Architektur, und die setzen APT_UPDATED zurück.
apt_update() {
  [[ "$APT_UPDATED" == true ]] && return 0
  sudo apt-get update
  APT_UPDATED=true
}

# Installiert apt-Pakete, die fehlen. Vorhandene werden als installiert gemeldet.
install_packages() {
  local pkg missing=()
  for pkg in "$@"; do
    if is_installed "$pkg"; then installed "$pkg"; else missing+=("$pkg"); fi
  done
  # Nichts fehlt: nichts zu tun.
  if ((${#missing[@]} == 0)); then
    return
  fi
  installing "${missing[@]}"
  apt_update
  sudo apt-get install -y "${missing[@]}"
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

# Trägt eine apt-Paketquelle von Anthropic ein.
# Argumente: Schlüssel-URL, Ablageort des Schlüssels, Listendatei, Quelle ("<url> <suite> <component>").
add_anthropic_repo() {
  local key_url=$1 keyring=$2 list=$3 source=$4 key fpr

  # Schlüssel in eine temporäre Datei laden.
  key=$(mktemp)
  curl -fsSL "$key_url" -o "$key"

  # Vertrauensgrenze: Der Schlüssel wird nur installiert, wenn er genau einen
  # Hauptschlüssel mit dem veröffentlichten Fingerabdruck von Anthropic enthält.
  fpr=$(gpg --show-keys --with-colons "$key" | awk -F: '$1 == "pub" {p = 1; next} p && $1 == "fpr" {print $10; p = 0}')
  [[ "$fpr" == "$CLAUDE_KEY_FPR" ]] || { rm -f "$key"; die "Anthropic signing key has the wrong fingerprint: ${fpr:-none}"; }

  # Schlüssel ins System kopieren, temporäre Datei löschen.
  sudo install -d -m 755 "${keyring%/*}"
  sudo install -m 644 "$key" "$keyring"
  rm -f "$key"

  # Paketquelle eintragen; apt akzeptiert daraus nur Pakete mit diesem Schlüssel.
  echo "deb [arch=amd64,arm64 signed-by=$keyring] $source" | sudo tee "$list" >/dev/null
  # Neue Quelle: Die Paketlisten müssen neu geladen werden.
  APT_UPDATED=false
}
