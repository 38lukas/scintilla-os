#!/usr/bin/env bash
# Scintilla OS: Tests ohne echtes System; pacman und sudo sind Attrappen.
set -uo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
readonly ROOT

TMP=$(mktemp -d)
readonly TMP
trap 'rm -rf "$TMP"' EXIT
failed=0

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Vergleicht zwei Werte (Testname, erwartet, tatsächlich).
check() {
  if [[ "$2" == "$3" ]]; then
    echo "ok      $1"
  else
    echo "FAILED  $1"
    printf '  expected: %s\n  got:      %s\n' "$2" "$3"
    failed=1
  fi
}

# Prüft, ob eine Zeile genau so im Text vorkommt (Testname, Text, Zeile).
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

# Testet remove_marked_block mit und ohne Endmarkierung.
test_marked_block() {
  local f="$TMP/rc"
  printf 'mine1\n# >>> B >>>\nold\n# <<< B <<<\nmine2\n' >"$f"
  (log() { :; }; . "$ROOT/lib/common.sh" >/dev/null 2>&1; remove_marked_block "$f" '# >>> B >>>' '# <<< B <<<')
  check "marked block: removes only the block" "mine1|mine2|" "$(tr '\n' '|' <"$f")"
  printf 'mine1\n# >>> B >>>\nold\nmine2\n' >"$f"
  (. "$ROOT/lib/common.sh" >/dev/null 2>&1; remove_marked_block "$f" '# >>> B >>>' '# <<< B <<<' >/dev/null)
  check "marked block: missing end keeps file" "1 mine1|# >>> B >>>|old|mine2|" "$? $(tr '\n' '|' <"$f")"
}

# ── Schritt 2: Ausgabe von install.sh (lib/common.sh) ────────────────────────

# Testet die Ausgabezeilen und install_packages.
test_output() {
  local out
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

# Testet die Helfer des Bereichs "system" mit Attrappen.
test_system() {
  local f="$TMP/conf" pci="$TMP/pci" out
  # eval statt Funktion: In einer Funktion wäre "declare -A" aus lib/common.sh nach deren Ende weg.
  # shellcheck disable=SC2016  # $ROOT und $@ sollen erst beim eval ausgewertet werden
  local load='. "$ROOT/lib/common.sh"; . "$ROOT/steps/02-system.sh"
    sudo() { "$@"; }; pacman() { echo "pacman $*"; }; mkinitcpio() { echo "mkinitcpio $*"; }'

  printf '#A=old\nA=1\nB="x"\n' >"$f"
  out=$(eval "$load"; set_conf_value "$f" A '"/boot/a"'; set_conf_value "$f" C false; set_conf_value "$f" C false; echo "changed=$CONF_CHANGED")
  check "conf value: replace and append" '#A=old|A="/boot/a"|B="x"|C=false|' "$(tr '\n' '|' <"$f")"
  has_line "conf value: second run reports unchanged" "$out" "changed=0"
  has_line "conf value: applied" "$out" "[Applied]    C=false ($f)"

  out=$(eval "$load"; systemctl() { [[ "$1" == is-enabled ]] && return 1; echo "systemctl $*"; }; enable_unit a.service --now)
  has_line "unit: enables a disabled unit" "$out" "systemctl enable --now a.service"
  out=$(eval "$load"; systemctl() { echo "systemctl $*"; }; enable_unit a.service)
  has_line "unit: enabled one is reported" "$out" "[Installed]  a.service (enabled)"

  mkdir -p "$pci"/{a,b}
  echo 0x8086 >"$pci/a/vendor"; echo 0x020000 >"$pci/a/class"
  echo 0x10de >"$pci/b/vendor"; echo 0x030200 >"$pci/b/class"
  out=$(eval "$load"; has_nvidia "$pci" && echo nvidia; has_intel_gpu "$pci" || echo no-intel)
  check "gpu: Nvidia found, Intel network card ignored" "nvidia|no-intel|" "$(tr '\n' '|' <<<"$out")"
  echo 0x030000 >"$pci/a/class"
  check "gpu: Intel VGA found" 0 "$(eval "$load"; has_intel_gpu "$pci"; echo $?)"

  printf '#Color\nParallelDownloads = 5\n#[multilib-testing]\n#Include = /etc/pacman.d/mirrorlist\n\n#[multilib]\n#Include = /etc/pacman.d/mirrorlist\n' >"$f"
  out=$(eval "$load"; enable_multilib "$f"; tune_pacman "$f"; enable_multilib "$f"; tune_pacman "$f")
  check "pacman.conf: multilib, Color, ParallelDownloads" \
    'Color|ParallelDownloads = 10|#[multilib-testing]|#Include = /etc/pacman.d/mirrorlist||[multilib]|Include = /etc/pacman.d/mirrorlist|' "$(tr '\n' '|' <"$f")"
  check "pacman.conf: database refreshed once" 1 "$(grep -c '^pacman -Syu' <<<"$out")"

  printf 'MODULES=()\nHOOKS=(base systemd autodetect modconf kms keyboard block filesystems fsck)\n' >"$f"
  out=$(eval "$load"; remove_kms_hook "$f"; remove_kms_hook "$f")
  has_line "mkinitcpio: kms hook removed" "$(<"$f")" "HOOKS=(base systemd autodetect modconf keyboard block filesystems fsck)"
  check "mkinitcpio: rebuilt once" 1 "$(grep -c '^mkinitcpio -P' <<<"$out")"
}

# ── Schritt 4: Nvidia-Starter des Bereichs "gaming" ──────────────────────────

# Testet, dass nvidia_launcher jede Exec-Zeile genau einmal mit prime-run versieht.
test_nvidia_launcher() {
  local src="$TMP/apps" home="$TMP/home" out
  mkdir -p "$src" "$home"
  printf '[Desktop Entry]\nName=Steam\nExec=/usr/bin/steam %%U\n\n[Desktop Action Store]\nExec=prime-run steam steam://store\n' >"$src/steam.desktop"
  out=$(
    HOME=$home
    . "$ROOT/lib/common.sh"; . "$ROOT/steps/02-system.sh"; . "$ROOT/steps/06-gaming.sh"
    has_nvidia() { true; }
    nvidia_launcher steam "$src"; nvidia_launcher steam "$src"; nvidia_launcher heroic "$src"
  )
  check "nvidia launcher: prefixes Exec once" \
    '[Desktop Entry]|Name=Steam|Exec=prime-run /usr/bin/steam %U||[Desktop Action Store]|Exec=prime-run steam steam://store|' \
    "$(tr '\n' '|' <"$home/.local/share/applications/steam.desktop")"
  has_line "nvidia launcher: second run reports unchanged" "$out" "[Installed]  Nvidia launcher: steam.desktop"
  has_line "nvidia launcher: missing source is skipped" "$out" "[Info]       No $src/heroic.desktop, skipping Nvidia launcher"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

test_marked_block
test_output
test_system
test_nvidia_launcher
exit "$failed"
