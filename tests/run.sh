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

# ── Schritt 3: Helfer des Bereichs "system" ──────────────────────────────────

test_system() {
  local f="$TMP/conf" pci="$TMP/pci" out
  # Lädt lib und Schritt mit Attrappen: sudo führt direkt aus, pacman und mkinitcpio melden nur ihren Aufruf.
  # Über eval statt als Funktion: In einer Funktion wäre "declare -A" aus lib/common.sh nach deren Ende weg.
  # shellcheck disable=SC2016  # $ROOT und $@ sollen erst beim eval ausgewertet werden
  local load='. "$ROOT/lib/common.sh"; . "$ROOT/steps/02-system.sh"
    sudo() { "$@"; }; pacman() { echo "pacman $*"; }; mkinitcpio() { echo "mkinitcpio $*"; }'

  # set_conf_value: vorhandene Zeile ersetzen, fehlende anhängen, Kommentare bleiben, zweiter Lauf ändert nichts.
  printf '#A=old\nA=1\nB="x"\n' >"$f"
  out=$(eval "$load"; set_conf_value "$f" A '"/boot/a"'; set_conf_value "$f" C false; set_conf_value "$f" C false; echo "changed=$CONF_CHANGED")
  check "conf value: replace and append" '#A=old|A="/boot/a"|B="x"|C=false|' "$(tr '\n' '|' <"$f")"
  has_line "conf value: second run reports unchanged" "$out" "changed=0"
  has_line "conf value: applied" "$out" "[Applied]    C=false ($f)"

  # enable_unit: aktive Unit nur melden, sonst über sudo aktivieren.
  out=$(eval "$load"; systemctl() { [[ "$1" == is-enabled ]] && return 1; echo "systemctl $*"; }; enable_unit a.service --now)
  has_line "unit: enables a disabled unit" "$out" "systemctl enable --now a.service"
  out=$(eval "$load"; systemctl() { echo "systemctl $*"; }; enable_unit a.service)
  has_line "unit: enabled one is reported" "$out" "[Installed]  a.service (enabled)"

  # Hardware-Erkennung: Nvidia als 3D-Controller (0302), Intel als VGA (0300), Intel-Netzwerkkarte zählt nicht.
  mkdir -p "$pci"/{a,b}
  echo 0x8086 >"$pci/a/vendor"; echo 0x020000 >"$pci/a/class"
  echo 0x10de >"$pci/b/vendor"; echo 0x030200 >"$pci/b/class"
  out=$(eval "$load"; has_nvidia "$pci" && echo nvidia; has_intel_gpu "$pci" || echo no-intel)
  check "gpu: Nvidia found, Intel network card ignored" "nvidia|no-intel|" "$(tr '\n' '|' <<<"$out")"
  echo 0x030000 >"$pci/a/class"
  check "gpu: Intel VGA found" 0 "$(eval "$load"; has_intel_gpu "$pci"; echo $?)"

  # pacman.conf: nur [multilib] wird einkommentiert, nicht [multilib-testing]; Color und ParallelDownloads gesetzt.
  printf '#Color\nParallelDownloads = 5\n#[multilib-testing]\n#Include = /etc/pacman.d/mirrorlist\n\n#[multilib]\n#Include = /etc/pacman.d/mirrorlist\n' >"$f"
  out=$(eval "$load"; enable_multilib "$f"; tune_pacman "$f"; enable_multilib "$f"; tune_pacman "$f")
  check "pacman.conf: multilib, Color, ParallelDownloads" \
    'Color|ParallelDownloads = 10|#[multilib-testing]|#Include = /etc/pacman.d/mirrorlist||[multilib]|Include = /etc/pacman.d/mirrorlist|' "$(tr '\n' '|' <"$f")"
  check "pacman.conf: database refreshed once" 1 "$(grep -c '^pacman -Syu' <<<"$out")"

  # mkinitcpio: kms verschwindet aus HOOKS, initramfs wird nur dann neu gebaut.
  printf 'MODULES=()\nHOOKS=(base systemd autodetect modconf kms keyboard block filesystems fsck)\n' >"$f"
  out=$(eval "$load"; remove_kms_hook "$f"; remove_kms_hook "$f")
  has_line "mkinitcpio: kms hook removed" "$(<"$f")" "HOOKS=(base systemd autodetect modconf keyboard block filesystems fsck)"
  check "mkinitcpio: rebuilt once" 1 "$(grep -c '^mkinitcpio -P' <<<"$out")"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

test_marked_block
test_output
test_system
exit "$failed"
