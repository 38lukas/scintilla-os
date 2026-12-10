#!/usr/bin/env bash
# Scintilla OS: Tests für Teile, die sich ohne echtes System prüfen lassen. Ändert nichts am System:
# curl, apt-get, sudo und timeshift sind durch Attrappen ersetzt, die Daten kommen aus tests/fixtures/.
# Aufruf: bash tests/run.sh   (Ausgabe pro Test "ok" oder "FAILED", Exit-Code 1 bei einem Fehler)
set -uo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
readonly ROOT
readonly FIXTURES="$ROOT/tests/fixtures"
readonly HEROIC_URL=https://github.com/Heroic-Games-Launcher/HeroicGamesLauncher/releases/download/v2.22.4/Heroic-2.22.4-linux-amd64.deb
readonly HEROIC_SHA=46aa36778f16d98a86823fc42fcb7ef47efab346ff19380165201aa373ebf70a

# Arbeitsordner für Attrappen und Kopien, wird am Ende gelöscht.
TMP=$(mktemp -d)
readonly TMP
trap 'rm -rf "$TMP"' EXIT
failed=0

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Vergleicht zwei Werte. Argumente: Testname, erwartet, tatsächlich.
check() {
  if [[ "$2" == "$3" ]]; then
    echo "ok      $1"
  else
    echo "FAILED  $1"
    printf '  expected: %s\n  got:      %s\n' "$2" "$3"
    failed=1
  fi
}

# Prüft, ob eine Zeile genau so in einem Text vorkommt. Argumente: Testname, Text, Zeile.
has_line() {
  if grep -qxF -- "$3" <<<"$2"; then
    echo "ok      $1"
  else
    echo "FAILED  $1"
    printf '  missing line: %s\n' "$3"
    failed=1
  fi
}

# Ruft heroic_latest_release mit einer curl-Attrappe auf, die die Datei $1 ausgibt (leer: curl schlägt fehl).
heroic_release() {
  local fixture=$1
  (
    . "$ROOT/lib/common.sh"
    . "$ROOT/steps/05-gaming.sh"
    if [[ -n "$fixture" ]]; then
      curl() { cat "$fixture"; }
    else
      curl() { return 22; }
    fi
    heroic_latest_release
  )
}

# Legt eine Attrappe als ausführbare Datei an. Argumente: Ordner, Name; Inhalt von stdin.
stub() {
  mkdir -p "$1"
  cat >"$1/$2"
  chmod +x "$1/$2"
}

# ── Schritt 1: Heroic-Release aus der GitHub-Antwort ─────────────────────────

test_heroic() {
  local expected="2.22.4 $HEROIC_URL $HEROIC_SHA"
  check "heroic: pretty JSON" "$expected" "$(heroic_release "$FIXTURES/heroic-release.json")"
  check "heroic: compact JSON" "$expected" "$(heroic_release "$FIXTURES/heroic-release-compact.json")"
  check "heroic: GitHub not reachable" "" "$(heroic_release '')"
}

# ── Schritt 2: Auswertung der apt-Simulation in scintilla-updates ────────────

# Startet scintilla-updates mit Attrappen für apt-get und sudo. Argument: Datei mit der Simulation.
run_updates() {
  local bin="$TMP/updates-bin"
  # apt-get: --print-uris gibt eine Datei mit 1 MiB aus, sonst die gespeicherte Simulation.
  stub "$bin" apt-get <<EOF
#!/bin/sh
case "\$*" in
  *--print-uris*) echo "'http://archive.ubuntu.com/a.deb' a.deb 1048576 SHA256:00" ;;
  *) cat "$1" ;;
esac
EOF
  # sudo: tut nichts, damit nie ein echtes apt-get update läuft.
  stub "$bin" sudo <<<$'#!/bin/sh\nexit 0'
  # Frische Paketlisten in $TMP statt /var/lib/apt: Ohne sie bricht stat unter set -e ab.
  touch "$TMP/update-stamp"
  mkdir -p "$TMP/apt-lists"
  sed -e "s|^readonly UPDATE_STAMP=.*|readonly UPDATE_STAMP=$TMP/update-stamp|" \
    -e "s|^readonly LISTS_DIR=.*|readonly LISTS_DIR=$TMP/apt-lists|" "$ROOT/bin/scintilla-updates" >"$TMP/scintilla-updates"
  # Greifen die Ersetzungen nicht, liefe der Test gegen /var/lib/apt: dann abbrechen.
  grep -q "^readonly UPDATE_STAMP=$TMP/update-stamp\$" "$TMP/scintilla-updates" \
    && grep -q "^readonly LISTS_DIR=$TMP/apt-lists\$" "$TMP/scintilla-updates" \
    || { echo "FAILED  updates: could not prepare the helper copy"; failed=1; return 1; }
  PATH="$bin:$PATH" bash "$TMP/scintilla-updates" 2>&1
}

test_updates() {
  local out
  out=$(run_updates "$FIXTURES/apt-full-upgrade.txt")
  has_line "updates: total" "$out" "[Scintilla] Pending updates: 4"
  has_line "updates: security group" "$out" "Security (1)"
  has_line "updates: security entry" "$out" "  libc6  2.43-2ubuntu1 → 2.43-2ubuntu1.1"
  has_line "updates: bug fixes group" "$out" "Bug fixes (2)"
  has_line "updates: bug fixes names" "$out" "  libglib2.0-0t64 linux-generic"
  has_line "updates: third-party group" "$out" "Third-party (1)"
  has_line "updates: third-party entry" "$out" "  claude-code  2.1.40 → 2.1.45"
  has_line "updates: important group" "$out" "Important (2)"
  has_line "updates: new package" "$out" "[Scintilla] New packages: linux-image-7.0.0-50-generic"
  has_line "updates: removed package" "$out" "[Scintilla] Removed packages: linux-image-7.0.0-46-generic"
  has_line "updates: phasing" "$out" "[Scintilla] Phased, not offered yet: gir1.2-mutter-18 libmutter-18-0 localsearch mutter-common mutter-common-bin"
  has_line "updates: download size" "$out" "[Scintilla] Download size: 1.0MB"

  # Ohne Inst- und Remv-Zeilen: nichts zu tun, nur die zurückgehaltenen Updates.
  grep -vE '^(Inst|Remv|Conf) ' "$FIXTURES/apt-full-upgrade.txt" >"$TMP/apt-none.txt"
  out=$(run_updates "$TMP/apt-none.txt")
  has_line "updates: up to date" "$out" "[Scintilla] System is up to date."
  has_line "updates: up to date phasing" "$out" "[Scintilla] 5 phased updates are not offered yet: gir1.2-mutter-18 libmutter-18-0 localsearch mutter-common mutter-common-bin"
}

# ── Schritt 3: Aufräumen in scintilla-snapshot ───────────────────────────────

# Startet scintilla-snapshot auf einer Kopie der Fixture-Schnappschüsse mit einer timeshift-Attrappe.
# Wie steps/02-snapshots.sh werden die Platzhalter ersetzt; dazu der Ordner und die root-Prüfung.
# Gibt die Ausgabe aus; die timeshift-Aufrufe stehen danach in $TMP/timeshift.log.
run_snapshot() {
  local dir="$TMP/snapshots" bin="$TMP/snapshot-bin"
  rm -rf "$dir" "$TMP/timeshift.log"
  cp -r "$FIXTURES/snapshots" "$dir"
  sed -e 's/@KEEP@/3/' -e 's/@MIN_MINUTES@/60/' -e 's/^\[\[ \$EUID -eq 0 \]\]/[[ 0 -eq 0 ]]/' \
    -e "s|^readonly SNAPSHOT_DIR=.*|readonly SNAPSHOT_DIR=$dir|" "$ROOT/bin/scintilla-snapshot" >"$TMP/scintilla-snapshot"
  # Greifen die Ersetzungen nicht, liefe der Test gegen /timeshift: dann abbrechen.
  grep -q "^readonly SNAPSHOT_DIR=$dir\$" "$TMP/scintilla-snapshot" && ! grep -q EUID "$TMP/scintilla-snapshot" \
    || { echo "FAILED  snapshot: could not prepare the helper copy"; failed=1; return 1; }
  # timeshift: schreibt jeden Aufruf ins Log; --create legt einen Schnappschuss mit dem Kommentar an.
  stub "$bin" timeshift <<EOF
#!/bin/bash
echo "\$*" >>"$TMP/timeshift.log"
if [[ "\$1" == --create ]]; then
  new="$dir/\$(date +%Y-%m-%d_%H-%M-%S)"
  mkdir -p "\$new"
  printf '{\n  "comments" : "%s",\n  "tags" : "O"\n}\n' "\$4" >"\$new/info.json"
fi
EOF
  if [[ -n "${1:-}" ]]; then
    mkdir -p "$dir/$1"
    printf '{\n  "comments" : "My own",\n  "tags" : "O"\n}\n' >"$dir/$1/info.json"
  fi
  PATH="$bin:$PATH" bash "$TMP/scintilla-snapshot" "before apt" 2>&1
}

test_snapshot() {
  local out deletes
  # Fixtures: eigene am 01., 03., 04., 05.; fremde am 02. (eigener Kommentar) und 06. (leer).
  # Nach dem neuen sind es 5 eigene, also fallen die beiden ältesten eigenen weg.
  out=$(run_snapshot) || return
  deletes=$(grep -- --delete "$TMP/timeshift.log" | sed -E 's/.*--snapshot ([^ ]+).*/\1/' | paste -sd ' ')
  check "snapshot: deletes only own oldest" "2026-11-01_10-00-00 2026-11-03_10-00-00" "$deletes"
  check "snapshot: creates one" 1 "$(grep -c -- '--create --scripted --comments before apt' "$TMP/timeshift.log")"

  # Ein eigener Schnappschuss von gerade eben zählt für den Mindestabstand mit.
  out=$(run_snapshot "$(date +%Y-%m-%d_%H-%M-%S)") || return
  has_line "snapshot: minimum age counts foreign" "$(sed -E 's/snapshot [^ ]+ is/snapshot X is/' <<<"$out")" \
    "[Scintilla] Last snapshot X is younger than 60 minutes, skipping"
  check "snapshot: no timeshift call when too young" false "$([[ -e "$TMP/timeshift.log" ]] && echo true || echo false)"
}

# ── Schritt 4: Markierte Blöcke in .bashrc und CLAUDE.md ─────────────────────

test_marked_block() {
  local f="$TMP/rc"
  # Mit Endmarkierung: nur der Block verschwindet, eigene Zeilen davor und danach bleiben.
  printf 'mine1\n# >>> B >>>\nold\n# <<< B <<<\nmine2\n' >"$f"
  (log() { :; }; . "$ROOT/lib/common.sh" >/dev/null 2>&1; remove_marked_block "$f" '# >>> B >>>' '# <<< B <<<')
  check "marked block: removes only the block" "mine1|mine2|" "$(tr '\n' '|' <"$f")"
  # Ohne Endmarkierung: Datei bleibt unverändert, Fehler-Rückgabe.
  printf 'mine1\n# >>> B >>>\nold\nmine2\n' >"$f"
  (. "$ROOT/lib/common.sh" >/dev/null 2>&1; remove_marked_block "$f" '# >>> B >>>' '# <<< B <<<' >/dev/null)
  check "marked block: missing end keeps file" "1 mine1|# >>> B >>>|old|mine2|" "$? $(tr '\n' '|' <"$f")"
}

# ── Schritt 5: Eigene Icons für System-Apps ──────────────────────────────────

test_app_icons() {
  local home="$TMP/home" apps="$TMP/launchers" src="$TMP/icon-src" out
  mkdir -p "$apps" "$src"
  printf '[Desktop Entry]\nName=Settings\nIcon=org.gnome.Settings\nExec=gnome-control-center\n' >"$apps/org.gnome.Settings.desktop"
  printf 'PNG' >"$src/org.gnome.Settings.png"
  printf 'PNG' >"$src/not.installed.png"
  sed -e "s|^readonly APP_LAUNCHER_DIRS=.*|readonly APP_LAUNCHER_DIRS=($apps)|" \
    -e "s|^readonly APP_ICON_SRC_DIR=.*|readonly APP_ICON_SRC_DIR=$src|" "$ROOT/steps/09-icons.sh" >"$TMP/09-icons.sh"
  out=$(HOME="$home" bash -c '. "$1"; . "$2"; apply_app_icons; apply_app_icons' _ "$ROOT/lib/common.sh" "$TMP/09-icons.sh" 2>&1)
  check "icons: launcher points to own icon" "Icon=$home/.local/share/icons/scintilla/org.gnome.Settings.png" \
    "$(grep '^Icon=' "$home/.local/share/applications/org.gnome.Settings.desktop" 2>/dev/null)"
  check "icons: icon copied" PNG "$(cat "$home/.local/share/icons/scintilla/org.gnome.Settings.png" 2>/dev/null)"
  check "icons: missing app skipped" false "$([[ -e "$home/.local/share/applications/not.installed.desktop" ]] && echo true || echo false)"
  check "icons: second run unchanged" 1 "$(grep -c 'Installed.*Icon: org.gnome.Settings' <<<"$out")"
}

# ── Schritt 6: Ordnerfarbe ───────────────────────────────────────────────────

test_folder_color() {
  local src="$TMP/papirus" home="$TMP/home-folders" out
  mkdir -p "$src/48x48/places"
  printf '<svg fill="#5294e2" stroke="#4877B1"/>' >"$src/48x48/places/folder-blue.svg"
  printf '<svg fill="#ee923a"/>' >"$src/48x48/places/folder-orange.svg"
  ln -s folder-blue.svg "$src/48x48/places/folder.svg"
  ln -s folder.svg "$src/48x48/places/inode-directory.svg"
  ln -s folder-orange.svg "$src/48x48/places/folder-other.svg"
  ln -s 48x48 "$src/48x48@2x"
  ln -s 16x16 "$src/16x16@2x"
  sed -e "s|^readonly PAPIRUS_SRC=.*|readonly PAPIRUS_SRC=$src|" "$ROOT/steps/09-icons.sh" >"$TMP/09-folders.sh"
  out=$(HOME="$home" bash -c '. "$1"; . "$2"; apply_folder_color; apply_folder_color' _ "$ROOT/lib/common.sh" "$TMP/09-folders.sh" 2>&1)
  local o="$home/.local/share/icons/Papirus-Dark"
  check "folders: blue folder recolored" '<svg fill="#D97757" stroke="#B5603F"/>' "$(cat "$o/48x48/places/folder.svg" 2>/dev/null)"
  check "folders: link chain recolored" '<svg fill="#D97757" stroke="#B5603F"/>' "$(cat "$o/48x48/places/inode-directory.svg" 2>/dev/null)"
  check "folders: other colors untouched" false "$([[ -e "$o/48x48/places/folder-other.svg" ]] && echo true || echo false)"
  check "folders: @2x stays a link" 48x48 "$(readlink "$o/48x48@2x")"
  check "folders: second run unchanged" 1 "$(grep -c 'Installed.*Folder color' <<<"$out")"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

test_heroic
test_updates
test_snapshot
test_marked_block
test_app_icons
test_folder_color
exit "$failed"
