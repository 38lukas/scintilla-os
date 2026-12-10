#!/usr/bin/env bash
# Scintilla OS: Tests für Teile, die sich ohne echtes System prüfen lassen. Ändert nichts am System:
# curl, apt-get, sudo, timeshift und die Werkzeuge von scintilla-doctor sind durch Attrappen ersetzt, die Daten kommen aus tests/fixtures/.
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

# Startet scintilla-updates mit Attrappen für apt-get, sudo, snap, fwupdmgr und git. Argumente: Datei mit der
# Simulation; "extras" (je ein Snap- und Firmware-Update, Repo 3 Commits hinter GitHub, git pull schlägt fehl),
# "extras-pull-ok" (ebenso, pull klappt) oder "" (nichts davon, Platzhalter @REPO@ bleibt); danach Argumente für
# scintilla-updates; stdin geht weiter. Aufrufe von sudo, fwupdmgr, git pull und install.sh stehen in $TMP/updates-calls.log.
run_updates() {
  local bin="$TMP/updates-bin" extras=$TMP/updates-extras
  rm -rf "$extras" "$TMP/updates-calls.log"
  mkdir -p "$extras"
  local repo_sed=()
  if [[ "$2" == extras* ]]; then
    mkdir -p "$extras/repo"
    printf '#!/bin/sh\necho install.sh >>"%s"\n' "$TMP/updates-calls.log" >"$extras/repo/install.sh"
    echo 3 >"$extras/git-behind"
    [[ "$2" != *pull-ok ]] || touch "$extras/pull-ok"
    repo_sed=(-e "s|^readonly REPO=.*|readonly REPO=\"$extras/repo\"|")
    printf 'Name     Version  Rev   Tracking       Publisher  Notes\nfirefox  131.0-1  5000  latest/stable  mozilla**  -\n' >"$extras/snap-list"
    printf 'Name     Version  Rev   Size  Publisher  Notes\nfirefox  132.0-1  5100  90MB  mozilla**  -\n' >"$extras/snap-refresh"
    cp "$FIXTURES/fwupd-get-updates.json" "$extras/fwupd"
  fi
  # apt-get: --print-uris gibt eine Datei mit 1 MiB aus, sonst die gespeicherte Simulation.
  stub "$bin" apt-get <<EOF
#!/bin/sh
case "\$*" in
  *--print-uris*) echo "'http://archive.ubuntu.com/a.deb' a.deb 1048576 SHA256:00" ;;
  *) cat "$1" ;;
esac
EOF
  # sudo: schreibt nur ins Log, damit nie ein echtes apt-get update oder Upgrade läuft.
  stub "$bin" sudo <<<"#!/bin/sh"$'\n'"echo \"sudo \$*\" >>\"$TMP/updates-calls.log\""
  # snap und fwupdmgr: geben die vorbereiteten Dateien aus (ohne "extras" nichts), echte laufen nie.
  stub "$bin" snap <<EOF
#!/bin/sh
case "\$*" in
  list) cat "$extras/snap-list" 2>/dev/null ;;
  "refresh --list") cat "$extras/snap-refresh" 2>/dev/null || echo "All snaps up to date." >&2 ;;
esac
EOF
  # git: Repo ist da, fetch klappt, "3 Commits hinter upstream" nur mit extras; pull nach $extras/pull-ok.
  stub "$bin" git <<EOF
#!/bin/sh
echo "called git \$*" >>"$TMP/updates-calls.log"
case "\$*" in
  *" pull "*) echo "git pull" >>"$TMP/updates-calls.log"; [ -e "$extras/pull-ok" ] || { echo "fatal: Not possible to fast-forward" >&2; exit 1; } ;;
  *rev-list*) cat "$extras/git-behind" 2>/dev/null || echo 0 ;;
  *abbrev-ref*) echo main ;;
esac
EOF
  stub "$bin" fwupdmgr <<EOF
#!/bin/sh
echo "fwupdmgr \$*" >>"$TMP/updates-calls.log"
cat "$extras/fwupd" 2>/dev/null || { echo "No updatable devices" >&2; exit 2; }
EOF
  # Frische Paketlisten in $TMP statt /var/lib/apt: Ohne sie bricht stat unter set -e ab.
  touch "$TMP/update-stamp"
  mkdir -p "$TMP/apt-lists"
  sed -e "s|^readonly UPDATE_STAMP=.*|readonly UPDATE_STAMP=$TMP/update-stamp|" "${repo_sed[@]}" \
    -e "s|^readonly LISTS_DIR=.*|readonly LISTS_DIR=$TMP/apt-lists|" "$ROOT/bin/scintilla-updates" >"$TMP/scintilla-updates"
  # Greifen die Ersetzungen nicht, liefe der Test gegen /var/lib/apt: dann abbrechen.
  grep -q "^readonly UPDATE_STAMP=$TMP/update-stamp\$" "$TMP/scintilla-updates" \
    && grep -q "^readonly LISTS_DIR=$TMP/apt-lists\$" "$TMP/scintilla-updates" \
    || { echo "FAILED  updates: could not prepare the helper copy"; failed=1; return 1; }
  PATH="$bin:$PATH" bash "$TMP/scintilla-updates" "${@:3}" 2>&1
}

test_updates() {
  local out
  out=$(run_updates "$FIXTURES/apt-full-upgrade.txt" extras)
  check "updates: header with count and size" 1 "$(grep -cE '^── Updates (─)+ 7 pending · 1\.0MB$' <<<"$out")"
  has_line "updates: scintilla entry" "$out" "[Scintilla]    3 new commits on main  git pull && bash install.sh"
  has_line "updates: security entry" "$out" "[Security]     libc6            2.43-2ubuntu1 → 2.43-2ubuntu1.1"
  has_line "updates: third-party entry" "$out" "[Third-party]  claude-code      2.1.40 → 2.1.45"
  has_line "updates: snap entry" "$out" "[Snap]         firefox          131.0-1 → 132.0-1"
  has_line "updates: firmware entry" "$out" "[Firmware]     System Firmware  FB05 → FB07  fwupdmgr update"
  has_line "updates: important entry" "$out" "[Important]    linux-generic    reboot needed"
  has_line "updates: bug fixes names" "$out" "[Bug fixes]    libglib2.0-0t64 linux-generic"
  has_line "updates: new package" "$out" "[New]          linux-image-7.0.0-50-generic"
  has_line "updates: removed package" "$out" "[Removed]      linux-image-7.0.0-46-generic"
  has_line "updates: phasing wrapped" "$out" "               mutter-common-bin"
  has_line "updates: install hint" "$out" "Install with: sudo apt full-upgrade, sudo snap refresh"

  # App, Antwort "y": nur Pakete (apt, Snaps), kein git pull; Firmware nie.
  out=$(printf 'y\n' | run_updates "$FIXTURES/apt-full-upgrade.txt" extras --app)
  has_line "updates app: question with a and l" "$out" "[?] Install updates now? [a/y/N/l] y"
  has_line "updates app: legend" "$out" "a = all incl. Scintilla, y = packages only"
  check "updates app: y installs packages only" "sudo apt full-upgrade|sudo snap refresh" \
    "$(grep -E '^(sudo|git|install)' "$TMP/updates-calls.log" | paste -sd '|')"
  check "updates app: firmware never installed" "fwupdmgr get-updates --json" "$(grep '^fwupdmgr' "$TMP/updates-calls.log")"
  # Antwort "a": Pakete, dann git pull, dann install.sh.
  out=$(printf 'a\n' | run_updates "$FIXTURES/apt-full-upgrade.txt" extras-pull-ok --app)
  check "updates app: a installs all in order" "sudo apt full-upgrade|sudo snap refresh|git pull|install.sh" \
    "$(grep -E '^(sudo|git|install)' "$TMP/updates-calls.log" | paste -sd '|')"
  # Antwort "a", pull schlägt fehl: Pakete sind erledigt, install.sh startet nicht.
  out=$(printf 'a\n' | run_updates "$FIXTURES/apt-full-upgrade.txt" extras --app)
  check "updates app: failed pull skips install.sh" "sudo apt full-upgrade|sudo snap refresh|git pull" \
    "$(grep -E '^(sudo|git|install)' "$TMP/updates-calls.log" | paste -sd '|')"
  has_line "updates app: failed pull message" "$out" \
    "[Scintilla] git pull failed (local commits or changes in $TMP/updates-extras/repo?). Nothing was discarded, install.sh was not started."
  # Antwort "n": nichts.
  out=$(printf 'n\n' | run_updates "$FIXTURES/apt-full-upgrade.txt" extras --app)
  check "updates app: n changes nothing" "" "$(grep -E '^(sudo|git|install)' "$TMP/updates-calls.log")"

  # Ohne Inst- und Remv-Zeilen: nichts zu tun, nur die zurückgehaltenen Updates.
  grep -vE '^(Inst|Remv|Conf) ' "$FIXTURES/apt-full-upgrade.txt" >"$TMP/apt-none.txt"
  out=$(run_updates "$TMP/apt-none.txt" "")
  has_line "updates: up to date" "$out" "[OK]    Updates      system is up to date"
  has_line "updates: up to date phasing" "$out" "[Phased]       gir1.2-mutter-18 libmutter-18-0 localsearch mutter-common"
  check "updates: placeholder not replaced, no git" "" "$(grep '^called git' "$TMP/updates-calls.log" 2>/dev/null)"
  check "updates: placeholder not replaced, no line" 0 "$(grep -c '^\[Scintilla\]  ' <<<"$out")"
}

# ── Schritt 3: Aufräumen in scintilla-snapshot ───────────────────────────────

# Startet scintilla-snapshot auf einer Kopie der Fixture-Schnappschüsse mit einer timeshift-Attrappe.
# Wie steps/02-snapshots.sh werden die Platzhalter ersetzt; dazu der Ordner und die root-Prüfung.
# Argumente: Name eines zusätzlichen eigenen Schnappschusses (leer: keiner), danach die Argumente für den Helfer.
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
  PATH="$bin:$PATH" bash "$TMP/scintilla-snapshot" "${@:2}" </dev/null 2>&1
}

test_snapshot() {
  local out deletes
  # Fixtures: eigene am 01., 03., 04., 05.; fremde am 02. (eigener Kommentar) und 06. (leer).
  # Nach dem neuen sind es 5 eigene, also fallen die beiden ältesten eigenen weg.
  out=$(run_snapshot "" "before apt") || return
  deletes=$(grep -- --delete "$TMP/timeshift.log" | sed -E 's/.*--snapshot ([^ ]+).*/\1/' | paste -sd ' ')
  check "snapshot: deletes only own oldest" "2026-11-01_10-00-00 2026-11-03_10-00-00" "$deletes"
  check "snapshot: creates one" 1 "$(grep -c -- '--create --scripted --comments before apt' "$TMP/timeshift.log")"
  has_line "snapshot: deleted line" "$out" "[Deleted]    2026-11-01_10-00-00 before apt"
  check "snapshot: created line" 1 "$(grep -cE '^\[Created\]    [0-9_-]{19} before apt$' <<<"$out")"
  check "snapshot: no header without --manual" 0 "$(grep -c '^──' <<<"$out")"

  # Ein eigener Schnappschuss von gerade eben zählt für den Mindestabstand mit.
  out=$(run_snapshot "$(date +%Y-%m-%d_%H-%M-%S)" "before apt") || return
  has_line "snapshot: minimum age counts foreign" "$(sed -E 's/is [0-9]+ minutes/is N minutes/' <<<"$out")" \
    "[Skipped]    last snapshot is N minutes old (minimum 60)"
  check "snapshot: no timeshift call when too young" false "$([[ -e "$TMP/timeshift.log" ]] && echo true || echo false)"

  # Von Hand: Kopfzeile, Liste neuester zuerst (eigene "Kept", fremde "Other") und Frage am Ende.
  out=$(run_snapshot "" --manual manual) || return
  has_line "snapshot manual: own kept" "$out" "[Kept]       2026-11-05_10-00-00 before apt"
  has_line "snapshot manual: foreign listed" "$out" "[Other]      2026-11-06_10-00-00 "
  has_line "snapshot manual: asks to close" "$out" "[?] Press Enter to close. "
  check "snapshot manual: newest first" manual "$(grep -m1 -E '^\[(Kept|Other)\]' <<<"$out" | awk '{print $NF}')"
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

# ── Schritt 7: Gesundheitscheck scintilla-doctor ─────────────────────────────

# Startet scintilla-doctor mit Attrappen; Argumente gehen an den Doctor, stdin auch. PATH enthält nur den
# Attrappen-Ordner, damit fehlende Werkzeuge (mokutil, snap, nvidia-smi, claude) auch auf einem echten Ubuntu
# fehlen; benötigte Standardwerkzeuge leiten weiter. sudo-Aufrufe stehen danach in $TMP/doctor-sudo.log.
# Aufräumen: DOCTOR_CLEAN=full (Standard: 3 .deb, 2 unbenutzte Pakete, 2 alte Snap-Revisionen je 100 MiB, also
# 600 MiB) oder none (nichts aufzuräumen).
run_doctor() {
  local bin="$TMP/doctor-bin" sys="$TMP/doctor-sys" tool clean=${DOCTOR_CLEAN:-full}
  mkdir -p "$sys/timeshift/snapshots/$(date +%Y-%m-%d_%H-%M-%S)" "$sys/apt-lists"
  printf 'nvidia 12345 0 - Live 0x0\n' >"$sys/modules"
  printf 'NVRM version: NVIDIA UNIX x86_64 Kernel Module  580.95.05  Release Build\n' >"$sys/nvidia-version"
  touch "$sys/reboot-required" "$sys/update-stamp"
  rm -f "$TMP/doctor-sudo.log"
  rm -rf "$sys/archives" "$sys/snaps" "$bin"
  mkdir -p "$sys/archives" "$sys/snaps"
  if [[ "$clean" == full ]]; then
    touch "$sys/archives/"{a,b,c}.deb "$sys/snaps/foo_10.snap" "$sys/snaps/foo_11.snap"
  fi
  for tool in grep sed head tail date awk paste sort fold numfmt cat; do
    command -v "$tool" >/dev/null || continue
    printf '#!%s\nexec %q "$@"\n' "$BASH" "$(command -v "$tool")" | stub "$bin" "$tool"
  done
  # stat: "-c %s" meldet je vorhandener Datei 100 MiB (ohne echte große Dateien), sonst das echte stat.
  stub "$bin" stat <<EOF2
#!$BASH
if [[ "\$1 \$2" == "-c %s" ]]; then
  shift 2
  for f in "\$@"; do [[ -e "\$f" ]] && echo 104857600; done
  exit 0
fi
exec $(command -v stat) "\$@"
EOF2
  # df: / fast voll (3 % frei), /home mit 50 % frei.
  stub "$bin" df <<'EOF2'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
case "$*" in
  *" /home") echo "/dev/b 1000000000 500000000 500000000 50% /home" ;;
  *) echo "/dev/a 100000000 97000000 3000000 97% /" ;;
esac
EOF2
  stub "$bin" prime-select <<<$'#!/bin/sh\necho on-demand'
  stub "$bin" systemctl <<<$'#!/bin/sh\ncase "$*" in *--user*) ;; *) echo "foo.service loaded failed failed Foo" ;; esac'
  stub "$bin" apt <<<$'#!/bin/sh\necho "Listing..."\necho "a/now 2 amd64 [upgradable from: 1]"\necho "b/now 2 amd64 [upgradable from: 1]"'
  stub "$bin" id <<<$'#!/bin/sh\necho "lukas adm sudo"'
  stub "$bin" journalctl <<'EOF2'
#!/bin/sh
case "$*" in
  *--disk-usage*) echo "Archived and active journals take up 1.2G in the file system." ;;
  *--vacuum*) ;;
  *) printf "e1\ne2\ne3\n" ;;
esac
EOF2
  stub "$bin" dpkg-query <<'EOF2'
#!/bin/sh
case "$*" in
  *Installed-Size*) shift 2; for p in "$@"; do echo 51200; done ;;
  *) exit 1 ;;
esac
EOF2
  if [[ "$clean" == full ]]; then
    stub "$bin" snap <<'EOF2'
#!/bin/sh
case "$*" in
  "list --all") printf 'Name  Version  Rev  Tracking       Publisher  Notes\nfoo   1.0      10   latest/stable  me         disabled\nfoo   1.1      11   latest/stable  me         disabled\nfoo   1.2      12   latest/stable  me         -\n' ;;
  list) printf 'Name  Version  Rev  Tracking       Publisher  Notes\nfoo   1.2      12   latest/stable  me         -\n' ;;
  *) echo "All snaps up to date." >&2 ;;
esac
EOF2
  else
    stub "$bin" snap <<<$'#!/bin/sh\necho "All snaps up to date." >&2'
  fi
  # Für --app: scintilla-updates mit der Simulation aus Schritt 2 (4 Updates), sudo schreibt nur ins Log.
  stub "$bin" apt-get <<EOF2
#!/bin/sh
case "\$*" in
  *--print-uris*) echo "'http://archive.ubuntu.com/a.deb' a.deb 1048576 SHA256:00" ;;
  *autoremove*) [ "$clean" = full ] && printf 'Remv linux-headers-old [1]\nRemv linux-image-old [1]\n' ;;
  *) cat "$FIXTURES/apt-full-upgrade.txt" ;;
esac
EOF2
  stub "$bin" sudo <<<"#!/bin/sh"$'\n'"echo \"\$*\" >>\"$TMP/doctor-sudo.log\""
  sed -e "s|^readonly UPDATE_STAMP=.*|readonly UPDATE_STAMP=$sys/update-stamp|" \
    "$ROOT/bin/scintilla-updates" >"$TMP/doctor-updates"
  printf '#!%s\nexec %q %q "$@"\n' "$BASH" "$BASH" "$TMP/doctor-updates" | stub "$bin" scintilla-updates
  sed -e "s|^readonly SNAPSHOT_DIR=.*|readonly SNAPSHOT_DIR=$sys/timeshift/snapshots|" \
    -e "s|^readonly MODULES_FILE=.*|readonly MODULES_FILE=$sys/modules|" \
    -e "s|^readonly NVIDIA_VERSION_FILE=.*|readonly NVIDIA_VERSION_FILE=$sys/nvidia-version|" \
    -e "s|^readonly REBOOT_FILE=.*|readonly REBOOT_FILE=$sys/reboot-required|" \
    -e "s|^readonly UPDATE_STAMP=.*|readonly UPDATE_STAMP=$sys/update-stamp|" \
    -e "s|^readonly LISTS_DIR=.*|readonly LISTS_DIR=$sys/apt-lists|" \
    -e "s|^readonly APT_ARCHIVES=.*|readonly APT_ARCHIVES=$sys/archives|" \
    -e "s|^readonly SNAPS_DIR=.*|readonly SNAPS_DIR=$sys/snaps|" "$ROOT/bin/scintilla-doctor" >"$TMP/scintilla-doctor"
  # Greifen die Ersetzungen nicht, liefe der Test gegen echte Systemdateien: dann abbrechen.
  [[ $(grep -c "^readonly [A-Z_]*=$sys/" "$TMP/scintilla-doctor") == 8 ]] \
    && grep -q "^readonly UPDATE_STAMP=$sys/" "$TMP/doctor-updates" \
    || { echo "FAILED  doctor: could not prepare the helper copy"; failed=1; return 1; }
  PATH="$bin" "$BASH" "$TMP/scintilla-doctor" "$@" 2>&1
}

test_doctor() {
  local out code
  out=$(run_doctor)
  code=$?
  check "doctor: exit code 1 on FAIL" 1 "$code"
  has_line "doctor: disk almost full" "$out" "[FAIL]  Storage      /: 2 GB free (3%), see Clean"
  has_line "doctor: disk ok" "$out" "[OK]    Storage      /home: 476 GB free (50%)"
  has_line "doctor: missing tool skipped" "$out" "[SKIP]  Secure Boot  mokutil not found"
  has_line "doctor: nvidia" "$out" "[OK]    Nvidia       module loaded, driver 580.95.05, PRIME on-demand"
  has_line "doctor: failed services" "$out" "[WARN]  Services     failed: foo.service"
  has_line "doctor: snapshots" "$out" "[OK]    Snapshots    1, newest 0 days old"
  has_line "doctor: updates" "$out" "[WARN]  Updates      apt: 2 pending (lists 0h old), snap: 0 pending; install with: scintilla-doctor --app"
  has_line "doctor: reboot" "$out" "[WARN]  Reboot       required (after updates)"
  has_line "doctor: journal below limit" "$out" "[OK]    Journal      3 error lines since boot"
  has_line "doctor: result plural and singular" "$out" "3 warnings · 1 failure"
  check "doctor: clean header with sum" 1 "$(grep -cE '^── Clean (─)+ 600MB reclaimable$' <<<"$out")"
  has_line "doctor: clean apt cache" "$out" "[apt cache]    300MB    downloaded package files"
  has_line "doctor: clean unused" "$out" "[Unused]       100MB    2 packages: linux-headers-old linux-image-old"
  has_line "doctor: clean journal" "$out" "[Journal]               logs older than 2 weeks (of 1.2GB in total)"
  has_line "doctor: clean snaps" "$out" "[Snap]         200MB    2 disabled revisions"
  has_line "doctor: clean hint without app" "$out" "Clean up with: scintilla-doctor --app"
  check "doctor: no clean question without app" 0 "$(grep -c 'Clean up now' <<<"$out")"

  # App: offene Updates, Antwort "n" (dann Enter zum Schließen) installiert nichts und läuft bis zum Ende.
  out=$(printf 'n\nn\n\n' | run_doctor --app)
  code=$?
  check "doctor app: exit code 1 on FAIL" 1 "$code"
  check "doctor app: update header" 1 "$(grep -cE '^── Updates (─)+ 4 pending' <<<"$out")"
  has_line "doctor app: bug fixes collapsed" "$out" "[Bug fixes]    2 more packages"
  has_line "doctor app: install question" "$out" "[?] Install updates now? [y/N/l] n"
  check "doctor app: no short updates line" 0 "$(grep -c '^\[WARN\]  Updates' <<<"$out")"
  check "doctor app: nothing installed" false "$([[ -e "$TMP/doctor-sudo.log" ]] && echo true || echo false)"
  check "doctor app: no re-check" 0 "$(grep -c '^── Re-check' <<<"$out")"
  has_line "doctor app: clean question" "$out" "[?] Clean up now? [y/N] n"
  has_line "doctor app: result" "$out" "2 warnings · 1 failure"
  has_line "doctor app: reaches the end" "$out" "[?] Press Enter to close. "

  # Antwort "l": Bug-fixes-Namen zeigen und erneut fragen, dann "n".
  out=$(printf 'l\nn\nn\n\n' | run_doctor --app)
  has_line "doctor app: l shows bug fixes" "$out" "[Bug fixes]    libglib2.0-0t64 linux-generic"
  has_line "doctor app: l asks again" "$out" "[?] Install updates now? [y/N] n"
  check "doctor app: l installs nothing" false "$([[ -e "$TMP/doctor-sudo.log" ]] && echo true || echo false)"

  # Aufräumen mit "y": die vier Schritte mit den richtigen Argumenten, danach der frei gewordene Platz.
  out=$(printf 'n\ny\n\n' | run_doctor --app)
  check "doctor app: clean runs all steps" \
    "apt-get clean|apt-get autoremove --purge -y|journalctl --vacuum-time=2weeks|snap remove foo --revision=10|snap remove foo --revision=11" \
    "$(paste -sd '|' "$TMP/doctor-sudo.log" 2>/dev/null)"
  has_line "doctor app: clean freed" "$out" "Freed 0B on /"

  # Unter der Schwelle: nur die OK-Zeile, keine Frage.
  out=$(printf 'n\n\n' | DOCTOR_CLEAN=none run_doctor --app)
  has_line "doctor app: nothing to clean" "$out" "[OK]    Clean        nothing to clean up"
  check "doctor app: no clean question below limit" 0 "$(grep -c 'Clean up now' <<<"$out")"
}

# ── Schritt 8: Ausgabe von install.sh (lib/common.sh) ─────────────────────────

test_output() {
  local out
  # Ohne Terminal: keine Farbcodes, Klammer-Spalte 13 Zeichen breit.
  out=$(
    . "$ROOT/lib/common.sh"
    installed steam-installer
    installed discord snap
    applied "Scintilla Theme"
    installing mangohud goverlay
    log "Hello"
    section Result
    result_line
  )
  has_line "output: installed" "$out" "[Installed]  Steam (steam-installer)"
  has_line "output: installed snap" "$out" "[Installed]  Discord (snap)"
  has_line "output: applied" "$out" "[Applied]    Scintilla Theme"
  has_line "output: installing" "$out" "[Installing] MangoHud, GOverlay"
  has_line "output: info" "$out" "[Info]       Hello"
  has_line "output: result counts" "$out" "1 installed · 1 applied · 2 already set up"
  check "output: no color codes" 0 "$(grep -c $'\033' <<<"$out")"
  # install_packages: Vorhandenes nur melden, Fehlendes an pacman geben (pacman und sudo sind Attrappen).
  out=$(
    . "$ROOT/lib/common.sh"
    pacman() { [[ "$1 $2" == "-Q curl" ]]; }
    sudo() { echo "sudo $*"; }
    install_packages curl konsole
  )
  has_line "packages: present one is reported" "$out" "[Installed]  curl"
  has_line "packages: only the missing one is installed" "$out" "sudo pacman -S --needed --noconfirm konsole"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

test_heroic
test_updates
test_snapshot
test_marked_block
test_app_icons
test_folder_color
test_doctor
test_output
exit "$failed"
