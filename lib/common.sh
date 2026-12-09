# Scintilla OS: gemeinsame Hilfsfunktionen für alle Schritte.
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Einstellungen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Erwarteter Fingerabdruck des Signaturschlüssels von Anthropic (für Desktop-App und Claude Code gleich).
readonly CLAUDE_KEY_FPR=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE

# Farben für die Konsole, dieselben wie im Theme (Orange, Grün, Rot aus steps/06-theme.sh).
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

# Wahr, wenn das Paket vollständig installiert ist.
is_installed() { dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'; }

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
}
