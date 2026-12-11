# Scintilla OS: gemeinsame Hilfsfunktionen für alle Schritte (wird von install.sh eingebunden).

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

if [[ -t 1 ]]; then
  readonly C_ACCENT=$'\033[1;38;2;226;121;78m' C_GREEN=$'\033[1;38;2;169;188;133m'
  readonly C_YELLOW=$'\033[1;38;2;230;203;120m' C_RED=$'\033[1;38;2;224;108;117m'
  readonly C_DIM=$'\033[38;2;107;101;96m' C_BOLD=$'\033[1m' C_RESET=$'\033[0m'
else
  readonly C_ACCENT='' C_GREEN='' C_YELLOW='' C_RED='' C_DIM='' C_BOLD='' C_RESET=''
fi

RULE_WIDTH=80
if [[ -t 1 ]]; then RULE_WIDTH=$(tput cols 2>/dev/null || echo 80); ((RULE_WIDTH <= 80)) || RULE_WIDTH=80; fi

COUNT_INSTALLING=0 COUNT_APPLIED=0 COUNT_INSTALLED=0

declare -rA DISPLAY_NAMES=(
  [curl]=curl [git]=Git [base-devel]="Build tools" [paru]="paru (AUR helper)" [konsole]=Konsole [dolphin]=Dolphin
  [claude-desktop]="Claude Desktop" [claude-code]="Claude Code"
  [google-chrome]="Google Chrome" [kwallet]=KWallet [xdg-desktop-portal-kde]="KDE desktop portal" [discover]=Discover
  [linux-zen]="Zen kernel" [linux-zen-headers]="Zen kernel headers" [linux-headers]="Kernel headers"
  [intel-ucode]="Intel microcode" [linux-firmware]="Device firmware" [sof-firmware]="Sound firmware" [wireless-regdb]="WiFi region rules"
  [mesa]=Mesa [lib32-mesa]="Mesa (32-bit)" [vulkan-intel]="Vulkan for Intel" [lib32-vulkan-intel]="Vulkan for Intel (32-bit)"
  [intel-media-driver]="Intel video acceleration" [nvidia-open-dkms]="Nvidia driver (open, DKMS)"
  [nvidia-utils]="Nvidia libraries" [lib32-nvidia-utils]="Nvidia libraries (32-bit)" [nvidia-settings]="Nvidia settings"
  [nvidia-prime]="prime-run (Nvidia offload)" [scx-scheds]="sched_ext schedulers" [reflector]="Reflector (mirror list)"
  [os-prober]="os-prober (finds Windows)" [bluez]=Bluetooth [bluez-utils]="Bluetooth tools"
  [power-profiles-daemon]="Power profiles" [python-gobject]="PyGObject (for powerprofilesctl)" [noto-fonts]="Noto fonts" [noto-fonts-emoji]="Noto emoji font"
  [noto-fonts-cjk]="Noto CJK fonts" [steam]=Steam [discord]=Discord [spotify-launcher]=Spotify
  [visual-studio-code-bin]="Visual Studio Code" [gamemode]=GameMode [lib32-gamemode]="GameMode (32-bit)"
  [mangohud]=MangoHud [lib32-mangohud]="MangoHud (32-bit)" [heroic-games-launcher-bin]="Heroic Games Launcher"
  [pacman-contrib]="pacman tools (checkupdates, paccache)" [pyside6]="PySide6 (Qt for Python)" [python-psutil]="psutil (system stats)"
  [snapper]=Snapper [snap-pac]="snap-pac (snapshots around pacman)" [grub-btrfs]="grub-btrfs (snapshots in the GRUB menu)"
  [inotify-tools]="inotify-tools (for grub-btrfsd)"
  [ufw]="ufw (firewall)" [efibootmgr]="efibootmgr (boot entries)" [zram-generator]="zram-generator (swap in compressed RAM)"
  [ttf-nunito]="Nunito font" [ttf-jetbrains-mono]="JetBrains Mono font" [fastfetch]=fastfetch
)

readonly USER_ICON_DIR="$HOME/.local/share/icons/hicolor/scalable/apps"

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Gibt den lesbaren Namen aus, z. B. google-chrome -> Google Chrome.
name_of() { printf '%s' "${DISPLAY_NAMES[$1]:-$1}"; }

# Gibt die Klammer-Spalte einer Statuszeile aus (Farbe, Wort).
tag() { printf '%s%-13s%s' "$1" "[$2]" "$C_RESET"; }

# Statusmeldung: [Info] Text
log() { tag "$C_DIM" Info; printf '%s\n' "$*"; }

# Gibt eine Trennlinie mit Titel und optionalem Zusatz aus.
rule() {
  local LC_ALL=C.UTF-8 extra=${2:+ $2} line fill
  fill=$((RULE_WIDTH - ${#1} - 4 - ${#extra}))
  ((fill >= 3)) || fill=3
  printf -v line '%*s' "$fill" ''
  printf '%s── %s %s%s%s%s\n' "$C_ACCENT" "$1" "${line// /─}" "$C_DIM" "$extra" "$C_RESET"
}

# Gibt die Überschrift eines Bereichs aus.
section() { printf '\n'; rule "$@"; }

# Meldet etwas als schon vorhanden (technischer Name, optional Art).
installed() {
  local id=$1 kind=${2:-} name detail=''
  name=$(name_of "$id")
  [[ "${name,,}" == "${id,,}" ]] || detail=$id
  [[ -z "$kind" ]] || detail="$kind${detail:+: $detail}"
  COUNT_INSTALLED=$((COUNT_INSTALLED + 1))
  tag "$C_GREEN" Installed
  printf '%s%s%s%s\n' "$C_DIM" "$name" "${detail:+ ($detail)}" "$C_RESET"
}

# Meldet eine vorgenommene Einstellung.
applied() {
  COUNT_APPLIED=$((COUNT_APPLIED + 1))
  tag "$C_GREEN" Applied
  printf '%s%s%s\n' "$C_DIM" "$*" "$C_RESET"
}

# Meldet, was gerade installiert wird (ein oder mehrere technische Namen).
installing() {
  local id names=() joined
  for id in "$@"; do names+=("$(name_of "$id")"); done
  printf -v joined '%s, ' "${names[@]}"
  COUNT_INSTALLING=$((COUNT_INSTALLING + 1))
  tag "$C_YELLOW" Installing
  printf '%s%s%s\n' "$C_BOLD" "${joined%, }" "$C_RESET"
}

# Gibt einen nächsten Schritt für nach dem Lauf aus.
next_step() { tag "$C_ACCENT" Next; printf '%s\n' "$*"; }

# Gibt die Zähler des Laufs als Ergebniszeile aus.
result_line() {
  local c_new=$C_DIM c_set=$C_DIM
  ((COUNT_INSTALLING == 0)) || c_new=$C_YELLOW
  ((COUNT_APPLIED == 0)) || c_set=$C_GREEN
  printf '%s%s installed%s · %s%s applied%s · %s%s already set up%s\n' \
    "$c_new" "$COUNT_INSTALLING" "$C_RESET" "$c_set" "$COUNT_APPLIED" "$C_RESET" "$C_DIM" "$COUNT_INSTALLED" "$C_RESET"
}

# Gibt eine Fehlermeldung aus und bricht ab.
die() { { tag "$C_RED" Error; printf '%s%s%s\n' "$C_BOLD" "$*" "$C_RESET"; } >&2; exit 1; }

# Schreibt stdin in eine Benutzerdatei, nur wenn der Inhalt abweicht.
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

# Installiert stdin als Systemdatei (Ziel, Rechte, Name), nur wenn der Inhalt abweicht.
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

# Setzt KEY=VALUE in einer Systemdatei und merkt sich in CONF_CHANGED, ob sie geändert wurde.
set_conf_value() {
  local file=$1 key=$2 value=$3 content
  CONF_CHANGED=0
  if grep -qxF -- "$key=$value" "$file"; then
    installed "$key=$value"
    return
  fi
  content=$(K=$key V=$value awk '
    index($0, ENVIRON["K"] "=") == 1 { if (!done) print ENVIRON["K"] "=" ENVIRON["V"]; done = 1; next }
    { print }
    END { if (!done) print ENVIRON["K"] "=" ENVIRON["V"] }' "$file")
  printf '%s\n' "$content" | sudo tee "$file" >/dev/null
  CONF_CHANGED=1
  applied "$key=$value ($file)"
}

# Aktiviert eine systemd-Unit, falls sie es noch nicht ist.
enable_unit() {
  if systemctl is-enabled --quiet "$1" 2>/dev/null; then
    installed "$1" enabled
    return
  fi
  sudo systemctl enable ${2:+"$2"} "$1"
  applied "Enabled $1"
}

# Gibt den Block zwischen zwei Markierungszeilen samt Markierungen aus (leer, wenn er fehlt).
marked_block() {
  B=$2 E=$3 awk '$0 == ENVIRON["B"] { on = 1 } on { print } $0 == ENVIRON["E"] { on = 0 }' "$1"
}

# Löscht den Block zwischen zwei Markierungszeilen; fehlt das Ende, bleibt die Datei unverändert.
remove_marked_block() {
  local file=$1 begin=$2 end=$3 tmp
  grep -qxF -- "$begin" "$file" || return 0
  if ! grep -qxF -- "$end" "$file"; then
    log "Not changing $file: the line '$end' is missing below '$begin'. Fix it by hand."
    return 1
  fi
  tmp=$(mktemp)
  B=$begin E=$end awk '$0 == ENVIRON["B"] { skip = 1 } !skip { print } skip && $0 == ENVIRON["E"] { skip = 0 }' "$file" >"$tmp"
  cat "$tmp" >"$file"
  rm -f "$tmp"
}

# Wahr, wenn das Paket installiert ist.
is_installed() { pacman -Q "$1" &>/dev/null; }

# Installiert die fehlenden Pakete mit dem angegebenen Befehl.
install_missing() {
  local pkg missing=() cmd
  read -ra cmd <<<"$1"
  shift
  for pkg in "$@"; do
    if is_installed "$pkg"; then installed "$pkg"; else missing+=("$pkg"); fi
  done
  if ((${#missing[@]} == 0)); then
    return
  fi
  installing "${missing[@]}"
  "${cmd[@]}" "${missing[@]}"
}

# Installiert Pakete aus den offiziellen Arch-Quellen, die fehlen.
install_packages() { install_missing "sudo pacman -S --needed --noconfirm" "$@"; }

# Installiert Pakete aus dem AUR, die fehlen.
install_aur_packages() {
  command -v paru >/dev/null || die "paru is missing. Run first: bash install.sh base"
  install_missing "paru -S --needed --noconfirm" "$@"
}
