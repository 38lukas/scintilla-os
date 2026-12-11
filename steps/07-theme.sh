# Scintilla OS, Schritt 9: Scintilla-Look für KDE Plasma anwenden (Bereich "theme").
# Look: warmes Fast-Schwarz mit Terrakotta-Orange. Palette unten anpassen und `bash install.sh theme` erneut starten.
# Zurück auf Breeze: bash install.sh reset-theme. Pakete entfernen: sudo pacman -Rns ttf-nunito ttf-jetbrains-mono fastfetch

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh theme" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly THEME_PACKAGES=(ttf-nunito ttf-jetbrains-mono fastfetch)

# Kopien der Farben, bei Änderungen mitziehen: lib/common.sh, bin/scintilla-*, assets/fastfetch/config.jsonc, tools/*.py.
readonly BASE='#121110' BG='#171615' SURFACE='#1E1C1B' OVERLAY='#33302D'
readonly FG='#E6E1D8' FG_MUTED='#B5ADA3' FG_DIM='#6B6560'
readonly ACCENT='#E2794E' ACCENT_BRIGHT='#EC9A78'
# Abgedunkelter Akzent (rund ein Drittel ACCENT auf BG) für Wechselhintergründe hinter hellem Text.
readonly ACCENT_DARK='#5A3626'
# YELLOW bewusst gelber als der Akzent, damit Warnungen sich vom Orange abheben.
readonly RED='#E06C75' GREEN='#A9BC85' YELLOW='#E6CB78' BLUE='#7FA3C8' MAGENTA='#C3A6E8' CYAN='#7FB8B0'
readonly RED_BRIGHT='#EB8C93' GREEN_BRIGHT='#BFD19C' YELLOW_BRIGHT='#F0DA9A' BLUE_BRIGHT='#9DBBD6'
readonly MAGENTA_BRIGHT='#D4BDF0' CYAN_BRIGHT='#9DCFC8' WHITE_BRIGHT='#F0EBE3'

readonly THEME_NAME=Scintilla
readonly DEFAULT_COLOR_SCHEME=BreezeDark
readonly COLOR_SCHEME_FILE="$HOME/.local/share/color-schemes/$THEME_NAME.colors"

readonly UI_FONT=Nunito MONO_FONT='JetBrains Mono'
# Qt-6-Schreibweise einer Schrift hinter "Familie,Größe": normale Breite und Stärke, keine Auszeichnung.
readonly FONT_SUFFIX=',-1,5,400,0,0,0,0,0,0,0,0,0,0,1'
# Schrift-Einträge in kdeglobals: Gruppe|Schlüssel|Familie|Größe.
readonly FONT_SETTINGS=(
  "General|font|$UI_FONT|10" "General|menuFont|$UI_FONT|10" "General|toolBarFont|$UI_FONT|10"
  "General|smallestReadableFont|$UI_FONT|8" "WM|activeFont|$UI_FONT|10" "General|fixed|$MONO_FONT|10"
)

readonly DEFAULT_CURSOR_THEME=breeze_cursors
readonly CURSOR_SRC="$SCRIPT_DIR/assets/cursors/$THEME_NAME"
# ~/.icons statt ~/.local/share/icons: Plasma unter Wayland sucht Mauszeiger nur dort und in /usr/share/icons.
readonly CURSOR_DIR="$HOME/.icons/$THEME_NAME"

readonly KONSOLE_DIR="$HOME/.local/share/konsole"
readonly KONSOLE_PROFILE="$THEME_NAME.profile"

# Eigene App-Icons: Starter|Icon (assets/icons/apps/<Icon>.png, 512 x 512).
readonly APP_ICONS=(
  "org.kde.dolphin|scintilla-dolphin" "org.kde.konsole|scintilla-konsole"
  "systemsettings|scintilla-systemsettings" "org.kde.plasma-systemmonitor|scintilla-systemmonitor"
)
readonly APP_ICON_SRC_DIR="$SCRIPT_DIR/assets/icons/apps"
readonly APP_ICON_DIR="${USER_ICON_DIR%/scalable/apps}/512x512/apps"
readonly APP_LAUNCHER_SRC_DIR=/usr/share/applications
readonly APP_LAUNCHER_DIR="$HOME/.local/share/applications"

readonly START_ICON_NAME=scintilla-start
readonly PANEL_PINS=(com.anthropic.Claude.desktop org.kde.konsole.desktop steam.desktop discord.desktop)
# Plasmas Standard-Pins: gelten, solange die Taskleiste noch keine eigene Liste gespeichert hat.
readonly PANEL_DEFAULT_PINS='applications:systemsettings.desktop,applications:org.kde.discover.desktop,preferred://filemanager,preferred://browser'

readonly BASHRC="$HOME/.bashrc"
readonly PROMPT_BEGIN='# >>> scintilla-os prompt >>>'
readonly PROMPT_END='# <<< scintilla-os prompt <<<'

readonly FASTFETCH_SRC="$SCRIPT_DIR/assets/fastfetch"
readonly FASTFETCH_DIR="$HOME/.config/fastfetch"
readonly FASTFETCH_MARKER='// managed by scintilla-os'

# Der Anmeldebildschirm übernimmt Farbschema und Mauszeiger nur aus den globalen Ordnern ("Plasma-Einstellungen anwenden").
readonly LOGIN_COLOR_SCHEME_FILE="/usr/share/color-schemes/$THEME_NAME.colors"
readonly LOGIN_CURSOR_DIR="/usr/share/icons/$THEME_NAME"

THEME_RELOGIN_NEEDED=0
LOGIN_THEME_CHANGED=0

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Wandelt eine Hex-Farbe in RGB-Zahlen mit Trennzeichen um: '#E2794E' ';' -> '226;121;78'.
rgb() { printf '%d%s%d%s%d' "0x${1:1:2}" "$2" "0x${1:3:2}" "$2" "0x${1:5:2}"; }

# Wahr, wenn die Schriftfamilie installiert ist.
font_exists() { [[ -n $(fc-list "$1" family) ]]; }

# Wahr, wenn die Plasma-Sitzung läuft und über D-Bus erreichbar ist.
plasma_running() { command -v qdbus6 >/dev/null && qdbus6 org.kde.plasmashell /PlasmaShell &>/dev/null; }

# Wahr, wenn die fastfetch-Konfiguration von Scintilla OS stammt.
fastfetch_is_ours() { [[ -f "$FASTFETCH_DIR/config.jsonc" && "$(head -n 1 "$FASTFETCH_DIR/config.jsonc")" == "$FASTFETCH_MARKER" ]]; }

# Gibt eine Farbgruppe des Farbschemas aus (Name, Hintergrund, Wechselhintergrund).
color_group() {
  cat <<EOF
[Colors:$1]
BackgroundAlternate=$(rgb "$3" ,)
BackgroundNormal=$(rgb "$2" ,)
DecorationFocus=$(rgb "$ACCENT" ,)
DecorationHover=$(rgb "$ACCENT" ,)
ForegroundActive=$(rgb "$ACCENT_BRIGHT" ,)
ForegroundInactive=$(rgb "$FG_MUTED" ,)
ForegroundLink=$(rgb "$BLUE" ,)
ForegroundNegative=$(rgb "$RED" ,)
ForegroundNeutral=$(rgb "$YELLOW" ,)
ForegroundNormal=$(rgb "$FG" ,)
ForegroundPositive=$(rgb "$GREEN" ,)
ForegroundVisited=$(rgb "$MAGENTA" ,)

EOF
}

# Gibt das Plasma-Farbschema aus (Aufbau wie /usr/share/color-schemes/BreezeDark.colors).
color_scheme() {
  cat <<EOF
[ColorEffects:Disabled]
Color=56,56,56
ColorAmount=0
ColorEffect=0
ContrastAmount=0.65
ContrastEffect=1
IntensityAmount=0.1
IntensityEffect=2

[ColorEffects:Inactive]
ChangeSelectionColor=true
Color=112,111,110
ColorAmount=0.025
ColorEffect=2
ContrastAmount=0.1
ContrastEffect=2
Enable=false
IntensityAmount=0
IntensityEffect=0

EOF
  color_group Button "$SURFACE" "$ACCENT_DARK"
  color_group Complementary "$BASE" "$ACCENT_DARK"
  color_group Header "$BASE" "$BG"
  color_group 'Header][Inactive' "$BASE" "$BG"
  # Auswahl: voller Akzent mit dunklem Text (Kontrast 6,3:1), auch im Wechselhintergrund; heller Text wäre dort kaum lesbar.
  cat <<EOF
[Colors:Selection]
BackgroundAlternate=$(rgb "$ACCENT" ,)
BackgroundNormal=$(rgb "$ACCENT" ,)
DecorationFocus=$(rgb "$ACCENT" ,)
DecorationHover=$(rgb "$ACCENT" ,)
ForegroundActive=$(rgb "$BASE" ,)
ForegroundInactive=$(rgb "$OVERLAY" ,)
ForegroundLink=$(rgb "$BASE" ,)
ForegroundNegative=$(rgb "$BASE" ,)
ForegroundNeutral=$(rgb "$BASE" ,)
ForegroundNormal=$(rgb "$BASE" ,)
ForegroundPositive=$(rgb "$BASE" ,)
ForegroundVisited=$(rgb "$BASE" ,)

EOF
  color_group Tooltip "$SURFACE" "$BASE"
  color_group View "$BASE" "$BG"
  color_group Window "$BG" "$SURFACE"
  cat <<EOF
[General]
ColorScheme=$THEME_NAME
Name=$THEME_NAME
shadeSortColumn=true

[KDE]
contrast=4

[WM]
activeBackground=$(rgb "$BASE" ,)
activeBlend=$(rgb "$FG" ,)
activeForeground=$(rgb "$FG" ,)
inactiveBackground=$(rgb "$BASE" ,)
inactiveBlend=$(rgb "$FG_DIM" ,)
inactiveForeground=$(rgb "$FG_DIM" ,)
EOF
}

# Gibt das Farbschema für Konsole aus: 8 Farben normal, 8 hell, dazu Vorder- und Hintergrund.
konsole_color_scheme() {
  local i normal=("$OVERLAY" "$RED" "$GREEN" "$YELLOW" "$BLUE" "$MAGENTA" "$CYAN" "$FG_MUTED")
  local bright=("$FG_DIM" "$RED_BRIGHT" "$GREEN_BRIGHT" "$YELLOW_BRIGHT" "$BLUE_BRIGHT" "$MAGENTA_BRIGHT" "$CYAN_BRIGHT" "$WHITE_BRIGHT")
  printf '[Background]\nColor=%s\n\n[BackgroundIntense]\nColor=%s\n\n' "$(rgb "$BG" ,)" "$(rgb "$BG" ,)"
  for i in "${!normal[@]}"; do
    printf '[Color%s]\nColor=%s\n\n[Color%sIntense]\nColor=%s\n\n' "$i" "$(rgb "${normal[i]}" ,)" "$i" "$(rgb "${bright[i]}" ,)"
  done
  printf '[Foreground]\nColor=%s\n\n[ForegroundIntense]\nColor=%s\n\n' "$(rgb "$FG" ,)" "$(rgb "$WHITE_BRIGHT" ,)"
  printf '[General]\nDescription=%s\nOpacity=1\nWallpaper=\n' "$THEME_NAME"
}

# Gibt das Konsole-Profil aus; die Schrift nur, wenn sie installiert ist.
konsole_profile() {
  printf '[Appearance]\nColorScheme=%s\n' "$THEME_NAME"
  if font_exists "$MONO_FONT"; then printf 'Font=%s,10%s\n' "$MONO_FONT" "$FONT_SUFFIX"; fi
  printf '\n[Cursor Options]\nCustomCursorColor=%s\nUseCustomCursorColor=true\n' "$(rgb "$ACCENT" ,)"
  printf '\n[General]\nName=%s\nParent=FALLBACK/\n' "$THEME_NAME"
}

# Gibt das Plasma-Skript aus, das nur Startknopf-Icon und fehlende Pins ergänzt (Pins als Argumente); es baut nie eine Leiste neu.
panel_script() {
  local pins=''
  if (($# > 0)); then
    printf -v pins '"%s", ' "$@"
    pins=${pins%, }
  fi
  cat <<EOF
var pins = [$pins];
var defaults = "$PANEL_DEFAULT_PINS";
var changes = [];
panels().forEach(function (panel) {
  panel.widgets().forEach(function (widget) {
    widget.currentConfigGroup = ["General"];
    if (widget.type === "org.kde.plasma.kickoff" && String(widget.readConfig("icon", "") || "") !== "$START_ICON_NAME") {
      widget.writeConfig("icon", "$START_ICON_NAME");
      widget.reloadConfig();
      changes.push("start icon");
    }
    if (widget.type === "org.kde.plasma.icontasks" || widget.type === "org.kde.plasma.taskmanager") {
      var current = (String(widget.readConfig("launchers", "") || "") || defaults).split(",").filter(Boolean);
      var missing = pins.filter(function (pin) { return current.indexOf(pin) < 0; });
      if (missing.length > 0) {
        widget.writeConfig("launchers", current.concat(missing).join(","));
        widget.reloadConfig();
        changes.push("pinned apps");
      }
    }
  });
});
print("scintilla-panel: " + (changes.length > 0 ? changes.join(", ") : "unchanged"));
EOF
}

# Gibt den Prompt-Block für ~/.bashrc aus: user@host im hellen Akzent, Pfad in Cyan, fastfetch nur in der ersten Shell eines Terminals.
prompt_block() {
  printf '%s\n' "$PROMPT_BEGIN"
  printf 'PS1='\''\\[\\e]0;\\u@\\h: \\w\\a\\]\\[\\e[1;38;2;%sm\\]\\u@\\h\\[\\e[0m\\]:\\[\\e[38;2;%sm\\]\\w\\[\\e[0m\\]\\$ '\''\n' "$(rgb "$ACCENT_BRIGHT" ';')" "$(rgb "$CYAN" ';')"
  # shellcheck disable=SC2016  # $SHLVL soll erst in der .bashrc ausgewertet werden
  printf '%s\n' 'if [[ $SHLVL -eq 1 ]] && command -v fastfetch >/dev/null; then fastfetch; fi' "$PROMPT_END"
}

# Legt eine Benutzerkopie des Starters mit eigenem Icon an (Starter, Icon; Ordner nur für Tests).
icon_launcher() {
  local id=$1 icon=$2 src="${3:-$APP_LAUNCHER_SRC_DIR}/$1.desktop" dest="$APP_LAUNCHER_DIR/$1.desktop"
  if [[ ! -f "$src" ]]; then
    log "No $src, skipping its icon"
    return
  fi
  if [[ -f "$dest" ]] && ! grep -qxF "Icon=$icon" "$dest"; then
    log "Keeping existing $dest: it was not created by Scintilla OS"
    return
  fi
  # Nur das erste Icon= ersetzen: das der App, nicht die ihrer Aktionen.
  sed -E "0,/^Icon=/ s/^Icon=.*/Icon=$icon/" "$src" | write_if_changed "$dest" "Icon launcher: $id.desktop"
}

# ── Schritt 9: Pakete installieren ───────────────────────────────────────────

# Installiert die Schriften Nunito und JetBrains Mono und fastfetch.
install_theme_packages() {
  install_packages "${THEME_PACKAGES[@]}"
}

# ── Schritt 9.1: Farbschema ──────────────────────────────────────────────────

# Legt das Farbschema Scintilla an, wählt es aus und setzt die Akzentfarbe (orange Breeze-Ordner).
apply_color_scheme() {
  local accent changed=0
  [[ -f "$COLOR_SCHEME_FILE" && "$(<"$COLOR_SCHEME_FILE")" == "$(color_scheme)" ]] || changed=1
  color_scheme | write_if_changed "$COLOR_SCHEME_FILE" "$THEME_NAME color scheme"
  if ! plasma_running; then
    log "Plasma is not running, not selecting the color scheme. Run again inside Plasma: bash install.sh theme"
    return
  fi
  if [[ "$(kreadconfig6 --file kdeglobals --group General --key ColorScheme)" != "$THEME_NAME" ]]; then
    plasma-apply-colorscheme "$THEME_NAME" >/dev/null
    applied "Color scheme: $THEME_NAME"
  elif ((changed)); then
    # Plasma lädt die geänderte Datei eines schon gewählten Schemas nicht neu: kurz auf den Standard wechseln.
    plasma-apply-colorscheme "$DEFAULT_COLOR_SCHEME" >/dev/null
    plasma-apply-colorscheme "$THEME_NAME" >/dev/null
    applied "Color scheme: $THEME_NAME (reloaded)"
  else
    installed "Color scheme: $THEME_NAME"
  fi
  # Akzentfarbe ausdrücklich setzen: Breeze-Ordner und -Bedienelemente folgen ihr, eine fremde würde den Akzent überdecken.
  accent=$(kreadconfig6 --file kdeglobals --group General --key AccentColor)
  if [[ "$accent" != "$(rgb "$ACCENT" ,)" ]]; then
    plasma-apply-colorscheme --accent-color "$ACCENT" >/dev/null
    applied "Accent color: $ACCENT"
  fi
}

# ── Schritt 9.2: Schriften ───────────────────────────────────────────────────

# Stellt Nunito für die Oberfläche und JetBrains Mono als Festbreitenschrift ein, wenn sie installiert sind.
apply_fonts() {
  local entry group key family size value
  for entry in "${FONT_SETTINGS[@]}"; do
    IFS='|' read -r group key family size <<<"$entry"
    if ! font_exists "$family"; then
      log "Font $family is not installed, keeping the current $key"
      continue
    fi
    value="$family,$size$FONT_SUFFIX"
    if [[ "$(kreadconfig6 --file kdeglobals --group "$group" --key "$key")" == "$value" ]]; then
      installed "Font $key: $family $size"
      continue
    fi
    kwriteconfig6 --file kdeglobals --group "$group" --key "$key" "$value"
    applied "Font $key: $family $size"
  done
}

# ── Schritt 9.3: Mauszeiger ──────────────────────────────────────────────────

# Kopiert das Zeiger-Theme in den Benutzerordner und wählt es aus.
apply_cursor() {
  local changed=0
  if diff -rq --no-dereference "$CURSOR_SRC" "$CURSOR_DIR" &>/dev/null; then
    installed "$THEME_NAME cursor theme"
  else
    installing "$THEME_NAME cursor theme"
    changed=1
    rm -rf "${CURSOR_DIR:?}"
    mkdir -p "${CURSOR_DIR%/*}"
    # -a erhält die Verknüpfungen: viele Zeiger haben mehrere Namen für dieselbe Datei.
    cp -a "$CURSOR_SRC" "$CURSOR_DIR"
  fi
  if ! plasma_running; then
    log "Plasma is not running, not selecting the cursor theme. Run again inside Plasma: bash install.sh theme"
    return
  fi
  if [[ "$(kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme)" == "$THEME_NAME" ]]; then
    if ((!changed)); then
      installed "Cursor theme: $THEME_NAME"
      return
    fi
    # Plasma lädt geänderte Zeiger eines schon gewählten Themes nicht neu: kurz auf den Standard wechseln.
    plasma-apply-cursortheme "$DEFAULT_CURSOR_THEME" >/dev/null
  fi
  if ! plasma-apply-cursortheme "$THEME_NAME" >/dev/null; then
    log "Plasma did not accept the cursor theme $THEME_NAME, keeping the current one"
    return
  fi
  applied "Cursor theme: $THEME_NAME"
}

# ── Schritt 9.4: Konsole ─────────────────────────────────────────────────────

# Legt Farbschema und Profil für Konsole an; als Standard nur, wenn noch kein anderes Profil gewählt ist.
apply_konsole() {
  local current
  konsole_color_scheme | write_if_changed "$KONSOLE_DIR/$THEME_NAME.colorscheme" "Konsole color scheme"
  konsole_profile | write_if_changed "$KONSOLE_DIR/$KONSOLE_PROFILE" "Konsole profile"
  current=$(kreadconfig6 --file konsolerc --group 'Desktop Entry' --key DefaultProfile)
  if [[ "$current" == "$KONSOLE_PROFILE" ]]; then
    installed "Konsole default profile: $THEME_NAME"
  elif [[ -z "$current" ]]; then
    kwriteconfig6 --file konsolerc --group 'Desktop Entry' --key DefaultProfile "$KONSOLE_PROFILE"
    applied "Konsole default profile: $THEME_NAME"
  else
    log "Keeping the Konsole default profile $current. Choose $THEME_NAME under Settings > Manage Profiles"
  fi
}

# ── Schritt 9.5: App-Icons ───────────────────────────────────────────────────

# Legt die eigenen Icons für Dolphin, Konsole, Systemeinstellungen und Systemmonitor samt Startern an.
apply_app_icons() {
  local entry id icon src dest
  for entry in "${APP_ICONS[@]}"; do
    IFS='|' read -r id icon <<<"$entry"
    src="$APP_ICON_SRC_DIR/$icon.png" dest="$APP_ICON_DIR/$icon.png"
    # PNG ist binär: vergleichen und kopieren statt write_if_changed (das arbeitet mit Text).
    if cmp -s "$src" "$dest"; then
      installed "$icon.png" icon
    else
      installing "$icon.png"
      install -D -m 644 "$src" "$dest"
    fi
    icon_launcher "$id" "$icon"
  done
}

# ── Schritt 9.6: Leiste ──────────────────────────────────────────────────────

# Setzt den Scintilla-Funken auf den Startknopf und hängt fehlende Pins an; die Leiste selbst bleibt, wie sie ist.
apply_panel() {
  local app pins=() out
  write_if_changed "$USER_ICON_DIR/$START_ICON_NAME.svg" "Start button icon" <"$SCRIPT_DIR/assets/icons/$START_ICON_NAME.svg"
  if ! plasma_running; then
    log "Plasma is not running, skipping the panel. Run again inside Plasma: bash install.sh theme"
    return
  fi
  # Nur installierte Apps anheften, sonst bliebe ein leerer Platz in der Leiste.
  for app in "${PANEL_PINS[@]}"; do
    if [[ -f "$APP_LAUNCHER_SRC_DIR/$app" || -f "$APP_LAUNCHER_DIR/$app" ]]; then pins+=("applications:$app"); fi
  done
  out=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$(panel_script "${pins[@]}")" 2>&1) || true
  case $out in
    *"scintilla-panel: unchanged"*) installed "Panel: start button icon and pinned apps" ;;
    *"scintilla-panel: "*) applied "Panel: ${out##*scintilla-panel: }" ;;
    *) log "Panel not changed, Plasma answered: ${out:-nothing}" ;;
  esac
}

# ── Schritt 9.7: Prompt und fastfetch ────────────────────────────────────────

# Schreibt den Prompt-Block nach ~/.bashrc und ersetzt dabei einen alten Block.
apply_prompt() {
  local block current
  block=$(prompt_block)
  touch "$BASHRC"
  current=$(marked_block "$BASHRC" "$PROMPT_BEGIN" "$PROMPT_END")
  if [[ "$current" == "$block" ]]; then
    installed "Prompt (~/.bashrc)"
    return
  fi
  remove_marked_block "$BASHRC" "$PROMPT_BEGIN" "$PROMPT_END" || return 0
  if [[ -n "$(tail -n 1 "$BASHRC")" ]]; then printf '\n' >>"$BASHRC"; fi
  printf '%s\n' "$block" >>"$BASHRC"
  applied "Prompt and fastfetch greeting (~/.bashrc)"
}

# Kopiert Logo und Konfiguration für fastfetch; eine fremde Konfiguration bleibt.
apply_fastfetch() {
  if [[ -f "$FASTFETCH_DIR/config.jsonc" ]] && ! fastfetch_is_ours; then
    log "Keeping existing fastfetch config: it was not created by Scintilla OS"
    return
  fi
  write_if_changed "$FASTFETCH_DIR/config.jsonc" "fastfetch config" <"$FASTFETCH_SRC/config.jsonc"
  write_if_changed "$FASTFETCH_DIR/scintilla-logo.txt" "fastfetch logo" <"$FASTFETCH_SRC/logo.txt"
}

# ── Schritt 9.8: Anmeldebildschirm (Plasma Login Manager) ────────────────────

# Legt Farbschema und Mauszeiger global ab, damit der Anmeldebildschirm sie übernehmen kann (Wurzelordner nur für Tests).
install_login_theme_files() {
  local root=${1:-} before=$COUNT_INSTALLING
  color_scheme | install_if_changed "$root$LOGIN_COLOR_SCHEME_FILE" 644 "$THEME_NAME color scheme (login screen)"
  if ((COUNT_INSTALLING != before)); then LOGIN_THEME_CHANGED=1; fi
  if diff -rq --no-dereference "$CURSOR_SRC" "$root$LOGIN_CURSOR_DIR" &>/dev/null; then
    installed "$THEME_NAME cursor theme (login screen)"
    return
  fi
  installing "$THEME_NAME cursor theme (login screen)"
  LOGIN_THEME_CHANGED=1
  sudo rm -rf "$root${LOGIN_CURSOR_DIR:?}"
  sudo mkdir -p "$root${LOGIN_CURSOR_DIR%/*}"
  sudo cp -a --no-preserve=ownership "$CURSOR_SRC" "$root$LOGIN_CURSOR_DIR"
}

# Entfernt die globalen Kopien von Farbschema und Mauszeiger, wenn sie von Scintilla OS stammen (Wurzelordner nur für Tests).
remove_login_theme_files() {
  local root=${1:-}
  if [[ -f "$root$LOGIN_COLOR_SCHEME_FILE" ]] && grep -qxF "Name=$THEME_NAME" "$root$LOGIN_COLOR_SCHEME_FILE"; then
    sudo rm "$root$LOGIN_COLOR_SCHEME_FILE"
    applied "Removed $LOGIN_COLOR_SCHEME_FILE"
  fi
  if cmp -s "$CURSOR_SRC/index.theme" "$root$LOGIN_CURSOR_DIR/index.theme"; then
    sudo rm -rf "$root${LOGIN_CURSOR_DIR:?}"
    applied "Removed $LOGIN_CURSOR_DIR"
  fi
}

# ── Schritt 9.9: Zurücksetzen (`bash install.sh reset-theme`) ────────────────

# Stellt Plasmas Standard-Look wieder her; Pakete, Pins und die abgelegten Theme-Dateien bleiben.
reset_theme() {
  local entry group key family size id icon dest
  if plasma_running; then
    if [[ "$(kreadconfig6 --file kdeglobals --group General --key AccentColor)" == "$(rgb "$ACCENT" ,)" ]]; then
      kwriteconfig6 --file kdeglobals --group General --key AccentColor --delete
    fi
    if [[ "$(kreadconfig6 --file kdeglobals --group General --key ColorScheme)" == "$THEME_NAME" ]]; then
      plasma-apply-colorscheme "$DEFAULT_COLOR_SCHEME" >/dev/null
      applied "Color scheme: $DEFAULT_COLOR_SCHEME"
    fi
    if [[ "$(kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme)" == "$THEME_NAME" ]]; then
      plasma-apply-cursortheme "$DEFAULT_CURSOR_THEME" >/dev/null
      applied "Cursor theme: $DEFAULT_CURSOR_THEME"
    fi
  else
    log "Plasma is not running, keeping color scheme and cursor theme. Run again inside Plasma: bash install.sh reset-theme"
  fi
  # Ohne Eintrag nimmt Plasma wieder seine Standardschriften (Noto Sans, Hack).
  for entry in "${FONT_SETTINGS[@]}"; do
    IFS='|' read -r group key family size <<<"$entry"
    if [[ "$(kreadconfig6 --file kdeglobals --group "$group" --key "$key")" == "$family,"* ]]; then
      kwriteconfig6 --file kdeglobals --group "$group" --key "$key" --delete
      applied "Font $key: Plasma default"
    fi
  done
  if [[ "$(kreadconfig6 --file konsolerc --group 'Desktop Entry' --key DefaultProfile)" == "$KONSOLE_PROFILE" ]]; then
    kwriteconfig6 --file konsolerc --group 'Desktop Entry' --key DefaultProfile --delete
    applied "Konsole default profile: built-in"
  fi
  for entry in "${APP_ICONS[@]}"; do
    IFS='|' read -r id icon <<<"$entry"
    dest="$APP_LAUNCHER_DIR/$id.desktop"
    if [[ -f "$dest" ]] && grep -qxF "Icon=$icon" "$dest"; then
      rm "$dest"
      applied "Removed icon launcher: $id.desktop"
    fi
  done
  if [[ -f "$BASHRC" ]] && grep -qxF -- "$PROMPT_BEGIN" "$BASHRC" && remove_marked_block "$BASHRC" "$PROMPT_BEGIN" "$PROMPT_END"; then
    applied "Removed prompt (~/.bashrc)"
  fi
  if fastfetch_is_ours; then
    rm -f "$FASTFETCH_DIR/config.jsonc" "$FASTFETCH_DIR/scintilla-logo.txt"
    applied "Removed fastfetch config"
  fi
}

# ── Ablauf des Bereichs ──────────────────────────────────────────────────────

# Wendet den Scintilla-Look an und merkt sich, ob sich dabei etwas geändert hat.
apply_theme() {
  local before=$((COUNT_INSTALLING + COUNT_APPLIED))
  apply_color_scheme
  apply_fonts
  apply_cursor
  apply_konsole
  apply_app_icons
  apply_panel
  apply_prompt
  apply_fastfetch
  if ((COUNT_INSTALLING + COUNT_APPLIED != before)); then THEME_RELOGIN_NEEDED=1; fi
}
