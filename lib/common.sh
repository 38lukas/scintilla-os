# Scintilla OS: gemeinsame Hilfsfunktionen für alle Schritte.
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Einstellungen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Farben für die Konsole: die Scintilla-Palette (Claude-Orange, Grün, Gelb, Rot).
# Nur im Terminal: Wird die Ausgabe in eine Datei umgeleitet, bleiben die Steuerzeichen weg.
if [[ -t 1 ]]; then
  readonly C_ORANGE=$'\033[1;38;2;217;119;87m' C_GREEN=$'\033[1;38;2;169;188;133m'
  readonly C_YELLOW=$'\033[1;38;2;232;184;109m' C_RED=$'\033[1;38;2;224;108;117m'
  readonly C_DIM=$'\033[38;2;107;101;96m' C_BOLD=$'\033[1m' C_RESET=$'\033[0m'
else
  readonly C_ORANGE='' C_GREEN='' C_YELLOW='' C_RED='' C_DIM='' C_BOLD='' C_RESET=''
fi

# Breite der Trennlinien: Terminalbreite, höchstens 80; ohne Terminal 80.
RULE_WIDTH=80
if [[ -t 1 ]]; then RULE_WIDTH=$(tput cols 2>/dev/null || echo 80); ((RULE_WIDTH <= 80)) || RULE_WIDTH=80; fi

# Zähler für die Zeile unter "Result": neu installiert, eingestellt, schon vorhanden.
COUNT_INSTALLING=0 COUNT_APPLIED=0 COUNT_INSTALLED=0

# Lesbare Namen für Pakete (pacman, AUR) in der Ausgabe.
# Fehlt ein Eintrag, erscheint der technische Name.
declare -rA DISPLAY_NAMES=(
  [curl]=curl [git]=Git [base-devel]="Build tools" [paru]="paru (AUR helper)" [konsole]=Konsole
  [claude-desktop]="Claude Desktop" [claude-code]="Claude Code"
  [google-chrome]="Google Chrome" [kwallet]=KWallet [xdg-desktop-portal-kde]="KDE desktop portal" [discover]=Discover
  [linux-zen]="Zen kernel" [linux-zen-headers]="Zen kernel headers" [linux-headers]="Kernel headers"
  [intel-ucode]="Intel microcode" [linux-firmware]="Device firmware" [sof-firmware]="Sound firmware"
  [mesa]=Mesa [lib32-mesa]="Mesa (32-bit)" [vulkan-intel]="Vulkan for Intel" [lib32-vulkan-intel]="Vulkan for Intel (32-bit)"
  [intel-media-driver]="Intel video acceleration" [nvidia-open-dkms]="Nvidia driver (open, DKMS)"
  [nvidia-utils]="Nvidia libraries" [lib32-nvidia-utils]="Nvidia libraries (32-bit)" [nvidia-settings]="Nvidia settings"
  [nvidia-prime]="prime-run (Nvidia offload)" [scx-scheds]="sched_ext schedulers" [reflector]="Reflector (mirror list)"
  [os-prober]="os-prober (finds Windows)" [bluez]=Bluetooth [bluez-utils]="Bluetooth tools"
  [power-profiles-daemon]="Power profiles" [noto-fonts]="Noto fonts" [noto-fonts-emoji]="Noto emoji font"
  [noto-fonts-cjk]="Noto CJK fonts"
)

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Gibt den lesbaren Namen aus, z. B. google-chrome -> Google Chrome.
name_of() { printf '%s' "${DISPLAY_NAMES[$1]:-$1}"; }

# Klammer-Spalte jeder Statuszeile, 13 Zeichen breit (passt für "[Installing] "). Argumente: Farbe, Wort.
tag() { printf '%s%-13s%s' "$1" "[$2]" "$C_RESET"; }

# Statusmeldung: [Info] Text
log() { tag "$C_DIM" Info; printf '%s\n' "$*"; }

# Trennlinie "── Titel ───…─── Zusatz" über die ganze Breite. Argumente: Titel, grauer Zusatz (optional).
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

# Etwas ist schon da (grün, Text grau). Argumente: technischer Name, optional Art (z. B. "web app").
# Ausgabe z. B.: [Installed]  Google Chrome (google-chrome)  oder  [Installed]  Netflix (web app)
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

# Etwas wurde eingestellt (grün, Text grau), z. B.: [Applied]    Shortcut Meta+C: Claude
applied() {
  COUNT_APPLIED=$((COUNT_APPLIED + 1))
  tag "$C_GREEN" Applied
  printf '%s%s%s\n' "$C_DIM" "$*" "$C_RESET"
}

# Etwas wird gerade installiert (gelb, Namen fett). Argumente: ein oder mehrere technische Namen.
# Ausgabe z. B.: [Installing] Claude Desktop, Claude Code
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

# Schreibt Inhalt von stdin in eine Datei des Benutzers (ohne sudo), nur wenn er abweicht. Argumente: Ziel, Name für die Ausgabe.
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

# Setzt in einer Systemdatei die Zeile KEY=VALUE (über sudo), nur wenn sie abweicht. Eine vorhandene Zeile
# mit dem Schlüssel wird ersetzt, sonst kommt die Zeile ans Ende. Argumente: Datei, Schlüssel, Wert.
# Danach steht in CONF_CHANGED, ob die Datei geändert wurde (1) oder schon passte (0).
set_conf_value() {
  local file=$1 key=$2 value=$3 content
  CONF_CHANGED=0
  if grep -qxF -- "$key=$value" "$file"; then
    installed "$key=$value"
    return
  fi
  # Über ENVIRON statt -v, weil awk in -v-Werten Backslashes auswertet. Erst ganz lesen, dann schreiben;
  # tee statt mv erhält Besitzer und Rechte der Datei.
  content=$(K=$key V=$value awk '
    index($0, ENVIRON["K"] "=") == 1 { if (!done) print ENVIRON["K"] "=" ENVIRON["V"]; done = 1; next }
    { print }
    END { if (!done) print ENVIRON["K"] "=" ENVIRON["V"] }' "$file")
  printf '%s\n' "$content" | sudo tee "$file" >/dev/null
  CONF_CHANGED=1
  applied "$key=$value ($file)"
}

# Aktiviert eine systemd-Unit, falls sie es noch nicht ist. Argumente: Unit, optional --now (auch sofort starten).
enable_unit() {
  if systemctl is-enabled --quiet "$1" 2>/dev/null; then
    installed "$1" enabled
    return
  fi
  sudo systemctl enable ${2:+"$2"} "$1"
  applied "Enabled $1"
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

# Wahr, wenn das Paket installiert ist (pacman kennt auch Pakete aus dem AUR).
is_installed() { pacman -Q "$1" &>/dev/null; }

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
