#!/usr/bin/env bash
# Scintilla OS: Tests für Teile, die sich ohne echtes System prüfen lassen. Ändert nichts am System:
# pacman und sudo sind durch Attrappen ersetzt.
# Aufruf: bash tests/run.sh   (Ausgabe pro Test "ok" oder "FAILED", Exit-Code 1 bei einem Fehler)
set -uo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
readonly ROOT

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

# ── Schritt 1: Markierte Blöcke in CLAUDE.md ─────────────────────────────────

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

# ── Schritt 2: Ausgabe von install.sh (lib/common.sh) ────────────────────────

test_output() {
  local out
  # Ohne Terminal: keine Farbcodes, Klammer-Spalte 13 Zeichen breit.
  out=$(
    . "$ROOT/lib/common.sh"
    installed google-chrome
    installed Netflix "web app"
    applied "Shortcut Meta+C: Claude"
    installing claude-desktop claude-code
    log "Hello"
    section Result
    result_line
  )
  has_line "output: installed" "$out" "[Installed]  Google Chrome (google-chrome)"
  has_line "output: installed with kind" "$out" "[Installed]  Netflix (web app)"
  has_line "output: applied" "$out" "[Applied]    Shortcut Meta+C: Claude"
  has_line "output: installing" "$out" "[Installing] Claude Desktop, Claude Code"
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

test_marked_block
test_output
exit "$failed"
