#!/usr/bin/env bash
# Scintilla OS: Tests ohne echtes System; pacman und sudo sind Attrappen.
set -uo pipefail

# ── Einstellungen ────────────────────────────────────────────────────────────

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
readonly ROOT
readonly FIXTURES="$ROOT/tests/fixtures"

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

# Legt eine Attrappe als ausführbare Datei an (Ordner, Name; Inhalt von stdin).
stub() {
  mkdir -p "$1"
  cat >"$1/$2"
  chmod +x "$1/$2"
}

# ── Schritt 1: Markierte Blöcke in CLAUDE.md ─────────────────────────────────

# Testet marked_block und remove_marked_block mit und ohne Endmarkierung.
test_marked_block() {
  local f="$TMP/rc"
  printf 'mine1\n# >>> B >>>\nold\n# <<< B <<<\nmine2\n' >"$f"
  check "marked block: prints the block with its markers" "# >>> B >>>|old|# <<< B <<<|" \
    "$(. "$ROOT/lib/common.sh"; marked_block "$f" '# >>> B >>>' '# <<< B <<<' | tr '\n' '|')"
  (log() { :; }; . "$ROOT/lib/common.sh" >/dev/null 2>&1; remove_marked_block "$f" '# >>> B >>>' '# <<< B <<<')
  check "marked block: removes only the block" "mine1|mine2|" "$(tr '\n' '|' <"$f")"
  printf 'mine1\n# >>> B >>>\nold\nmine2\n' >"$f"
  (. "$ROOT/lib/common.sh" >/dev/null 2>&1; remove_marked_block "$f" '# >>> B >>>' '# <<< B <<<' >/dev/null)
  check "marked block: missing end keeps file" "1 mine1|# >>> B >>>|old|mine2|" "$? $(tr '\n' '|' <"$f")"
}

# Testet, dass die Claude-Notizen nur bei geändertem Inhalt neu geschrieben werden und wann neu anmelden nötig ist.
test_claude_notes() {
  local home="$TMP/claude-home" out
  # shellcheck disable=SC2016  # die Variablen sollen erst beim eval ausgewertet werden
  local load='HOME=$home SCRIPT_DIR=$ROOT; . "$ROOT/lib/common.sh"; . "$ROOT/steps/04-claude.sh"
    claude_notes() { printf "%s\n" "$NOTES_BEGIN" "$NOTES_DATE_PREFIX$day)" "- CPU: $cpu" "$NOTES_END"; }'
  mkdir -p "$home/.claude"
  printf 'mine\n' >"$home/.claude/CLAUDE.md"
  out=$(eval "$load"; day=2026-12-10 cpu=a; apply_claude_notes; day=2026-12-11; apply_claude_notes)
  check "claude notes: written once, a new date alone changes nothing" "1|1|mine||<!-- >>> scintilla-os >>> -->|## System (erkannt am 2026-12-10)|" \
    "$(grep -c '^\[Applied\]' <<<"$out")|$(grep -c '^\[Installed\]' <<<"$out")|$(head -n 4 "$home/.claude/CLAUDE.md" | tr '\n' '|')"
  out=$(eval "$load"; day=2026-12-11 cpu=b; apply_claude_notes)
  check "claude notes: changed content replaces the block" "1|1|- CPU: b" \
    "$(grep -c '^\[Applied\]' <<<"$out")|$(grep -c 'scintilla-os >>>' "$home/.claude/CLAUDE.md")|$(grep '^- CPU' "$home/.claude/CLAUDE.md")"

  out=$(eval "$load"; shopt -s lastpipe; kreadconfig6() { :; }; kwriteconfig6() { :; }
    apply_local_bin_path >/dev/null; apply_claude_shortcuts >/dev/null; echo "$CLAUDE_RELOGIN_NEEDED"
    CLAUDE_RELOGIN_NEEDED=0; kreadconfig6() { [[ "$*" == *Claude.desktop* ]] && echo Meta+C || echo Meta+Shift+C; }
    apply_local_bin_path >/dev/null; apply_claude_shortcuts >/dev/null; echo "$CLAUDE_RELOGIN_NEEDED")
  check "claude: log out hint only after a change" "1|0|" "$(tr '\n' '|' <<<"$out")"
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
  echo 0x038000 >"$pci/a/class"
  check "gpu: Intel display controller found" 0 "$(eval "$load"; has_intel_gpu "$pci"; echo $?)"

  printf 'I: Bus=0011 Vendor=0001 Product=0001\nN: Name="AT Keyboard"\n\nI: Bus=0018 Vendor=04f3 Product=3337\nN: Name="ELAN0A05:01 04F3:3337 Touchpad"\nH: Handlers=event14\n' >"$f"
  out=$(eval "$load"; kreadconfig6() { :; }; kwriteconfig6() { echo "kwriteconfig6 $*"; }; setup_touchpad "$f")
  has_line "touchpad: natural scrolling written" "$out" \
    "kwriteconfig6 --file kcminputrc --group Libinput --group 1267 --group 13111 --group ELAN0A05:01 04F3:3337 Touchpad --key NaturalScroll true"
  out=$(eval "$load"; kreadconfig6() { echo true; }; kwriteconfig6() { echo "kwriteconfig6 $*"; }; setup_touchpad "$f")
  has_line "touchpad: already set is reported" "$out" "[Installed]  Touchpad natural scrolling (ELAN0A05:01 04F3:3337 Touchpad)"
  out=$(eval "$load"; setup_touchpad /dev/null)
  has_line "touchpad: none found" "$out" "[Info]       No touchpad found, skipping natural scrolling"

  printf '#Color\nParallelDownloads = 5\n#[multilib-testing]\n#Include = /etc/pacman.d/mirrorlist\n\n#[multilib]\n#Include = /etc/pacman.d/mirrorlist\n' >"$f"
  out=$(eval "$load"; enable_multilib "$f"; tune_pacman "$f"; enable_multilib "$f"; tune_pacman "$f")
  check "pacman.conf: multilib, Color, ParallelDownloads" \
    'Color|ParallelDownloads = 10|#[multilib-testing]|#Include = /etc/pacman.d/mirrorlist||[multilib]|Include = /etc/pacman.d/mirrorlist|' "$(tr '\n' '|' <"$f")"
  check "pacman.conf: database refreshed once" 1 "$(grep -c '^pacman -Syu' <<<"$out")"

  printf 'MODULES=()\nHOOKS=(base systemd autodetect modconf kms keyboard block filesystems fsck)\n' >"$f"
  out=$(eval "$load"; remove_kms_hook "$f"; remove_kms_hook "$f")
  has_line "mkinitcpio: kms hook removed" "$(<"$f")" "HOOKS=(base systemd autodetect modconf keyboard block filesystems fsck)"
  check "mkinitcpio: rebuilt once" 1 "$(grep -c '^mkinitcpio -P' <<<"$out")"

  printf '# UUID=x / btrfs rw 0 0\nUUID=a\t/\tbtrfs\trw,subvol=/@\t0 0\nUUID=a\t/home\tbtrfs\trw,compress=zstd:3\t0 0\nUUID=b\t/boot/efi\tvfat\trw\t0 2\n' >"$f"
  out=$(eval "$load"; enable_btrfs_compression "$f"; enable_btrfs_compression "$f")
  check "fstab: compression added once, others untouched" \
    '# UUID=x / btrfs rw 0 0|UUID=a	/	btrfs	rw,subvol=/@,compress=zstd:1	0 0|UUID=a	/home	btrfs	rw,compress=zstd:3	0 0|UUID=b	/boot/efi	vfat	rw	0 2|' \
    "$(tr '\n' '|' <"$f")"
  check "fstab: second run changes nothing" 1 "$(grep -c 'btrfs compression$' <<<"$out")"

  printf '# UUID=x / btrfs rw,relatime 0 0\nUUID=a\t/\tbtrfs\trw,relatime,subvol=/@\t0 0\nUUID=a\t/home\tbtrfs\tsubvol=/@home\t0 0\nUUID=a\t/var/log\tbtrfs\trw,noatime\t0 0\nUUID=b\t/boot/efi\tvfat\trw,relatime\t0 2\n' >"$f"
  cp "$f" "$f.before"
  out=$(eval "$load"; findmnt() { echo "findmnt $*"; }; enable_btrfs_noatime "$f"; enable_btrfs_noatime "$f")
  check "fstab: noatime on btrfs lines only" \
    '# UUID=x / btrfs rw,relatime 0 0|UUID=a	/	btrfs	rw,noatime,subvol=/@	0 0|UUID=a	/home	btrfs	subvol=/@home,noatime	0 0|UUID=a	/var/log	btrfs	rw,noatime	0 0|UUID=b	/boot/efi	vfat	rw,relatime	0 2|' \
    "$(tr '\n' '|' <"$f")"
  check "fstab: noatime applied once, old file kept as backup" "1|1|same" \
    "$(grep -c '^\[Applied\]    btrfs noatime' <<<"$out")|$(grep -c '^\[Installed\]  btrfs noatime' <<<"$out")|$(cmp -s "$f.before" "$f.scintilla.bak" && echo same)"
  cp "$f.before" "$f"
  out=$(eval "$load"; findmnt() { return 1; }; enable_btrfs_noatime "$f"; echo "reboot=$SYSTEM_REBOOT_NEEDED")
  check "fstab: failed verify restores the old file" "same|reboot=0" "$(cmp -s "$f.before" "$f" && echo same)|$(tail -n 1 <<<"$out")"

  local root="$TMP/system-root" calls="$TMP/system-calls.log"
  mkdir -p "$root"/etc/{default,ufw,systemd,sysctl.d,xdg/reflector,pacman.d}
  # shellcheck disable=SC2016  # wird erst beim eval ausgewertet
  local tools='pacman() { [[ "$1" == -Q ]]; }; ufw() { echo "ufw $*" >>"$calls"; }
    sudo() { if [[ "$1" == install ]]; then command "$@"; else "$@"; fi; }
    systemctl() { [[ "$1" == is-enabled ]] && return "$unit_state"; echo "systemctl $*" >>"$calls"; }'
  printf 'DEFAULT_INPUT_POLICY="ACCEPT"\nDEFAULT_OUTPUT_POLICY="ACCEPT"\n' >"$root/etc/default/ufw"
  echo ENABLED=no >"$root/etc/ufw/ufw.conf"
  out=$(eval "$load"; eval "$tools"; unit_state=1; setup_firewall "$root")
  check "firewall: defaults set, enabled, unit started" \
    "ufw default deny incoming|ufw default allow outgoing|ufw --force enable|systemctl enable --now ufw.service" "$(paste -sd '|' "$calls")"
  rm -f "$calls"
  printf 'DEFAULT_INPUT_POLICY="DROP"\nDEFAULT_OUTPUT_POLICY="ACCEPT"\n' >"$root/etc/default/ufw"
  echo ENABLED=yes >"$root/etc/ufw/ufw.conf"
  out=$(eval "$load"; eval "$tools"; unit_state=0; setup_firewall "$root")
  check "firewall: second run changes nothing" "no|0" "$([[ -e "$calls" ]] && echo yes || echo no)|$(grep -c '^\[Applied\]' <<<"$out")"

  printf '[zram0]\ncompression-algorithm = zstd\n' >"$root/etc/systemd/zram-generator.conf"
  out=$(eval "$load"; eval "$tools"; shopt -s lastpipe; setup_zram "$root"; echo "reboot=$SYSTEM_REBOOT_NEEDED"; SYSTEM_REBOOT_NEEDED=0; setup_zram "$root"; echo "reboot=$SYSTEM_REBOOT_NEEDED")
  check "zram: size, algorithm and sysctl values written" "[zram0]|zram-size = ram / 2|compression-algorithm = zstd|vm.swappiness = 180|vm.page-cluster = 0|" \
    "$(cat "$root/etc/systemd/zram-generator.conf" "$root/etc/sysctl.d/99-scintilla-zram.conf" | tr '\n' '|')"
  check "zram: reboot hint only after a change" "reboot=1|reboot=0|1" "$(grep '^reboot=' <<<"$out" | paste -sd '|')|$(grep -c 'active after a reboot$' <<<"$out")"

  rm -f "$calls"
  printf '## Germany\nServer = https://example.org\n' >"$root/etc/pacman.d/mirrorlist"
  out=$(eval "$load"; eval "$tools"; unit_state=0; setup_mirrors "$root"; printf '# Arch Linux mirrorlist generated by Reflector #\n' >"$root/etc/pacman.d/mirrorlist"; setup_mirrors "$root")
  check "mirrors: list refreshed once, not again when it comes from reflector" "systemctl start reflector.service" "$(paste -sd '|' "$calls")"
  has_line "mirrors: reflector.conf written" "$(<"$root/etc/xdg/reflector/reflector.conf")" "--country Germany"
}

# Testet den Bereich "debloat" mit einer pacman-Attrappe (Paketstand in Dateien unter $TMP/debloat).
test_debloat() {
  local db="$TMP/debloat" out
  # shellcheck disable=SC2016  # wird erst beim eval ausgewertet
  local load='. "$ROOT/lib/common.sh"; . "$ROOT/steps/03-debloat.sh"; sudo() { echo "sudo $*" >>"$db/calls"; "$@"; }
    pacman() {
      local op=$1 pkg; shift
      case $op in
        -Q) grep -qx "$1" "$db/installed" ;;
        -Qi) echo "Depends On      : kwin  discover  plasma-desktop>=6  oxygen" ;;
        -Qqd) grep -qx "$1" "$db/installed" && ! grep -qx "$1" "$db/explicit" ;;
        -Qdtq) echo cmake ;;
        -D) shift; printf "%s\n" "$@" >>"$db/explicit" ;;
        -R) [[ "$1" == --print ]] && return 0; sed -i "/^plasma-meta$/d" "$db/installed" ;;
        -Rs)
          # discover hängt an plasma-meta, vulkan-radeon an steam.
          for pkg in "$@"; do
            [[ "$pkg" != vulkan-radeon ]] || return 1
            [[ "$pkg" != discover ]] || ! grep -qx plasma-meta "$db/installed" || return 1
          done
          [[ "$2" == --print-format ]] && printf "%s\n" "${@:4}" libdep
          return 0 ;;
        -Rns) shift; for pkg in "$@"; do sed -i "/^$pkg\$/d" "$db/installed"; done ;;
      esac
    }'
  mkdir -p "$db"
  printf '%s\n' plasma-meta kwin discover plasma-desktop oxygen openssh vulkan-radeon kup >"$db/installed"
  printf '%s\n' plasma-meta vulkan-radeon >"$db/explicit"
  out=$(eval "$load"; keep_packages; remove_plasma_meta; remove_bloat; report_orphans)
  check "debloat: keeps marked, meta removed without -s, bloat removed" \
    "sudo pacman -D --asexplicit openssh kwin plasma-desktop|sudo pacman -R --noconfirm plasma-meta|sudo pacman -Rns --noconfirm discover oxygen kup" \
    "$(paste -sd '|' "$db/calls")"
  has_line "debloat: package another one needs stays" "$out" "[Info]       Keeping vulkan-radeon: another installed package depends on it"
  has_line "debloat: full list before removing" "$out" "[Info]       Removing bloat packages and their unused dependencies: discover kup libdep oxygen"
  has_line "debloat: orphans only reported" "$out" "[Info]       Orphaned packages, not removed: cmake"
  check "debloat: wanted packages stay installed" "kwin|plasma-desktop|openssh|vulkan-radeon" "$(paste -sd '|' "$db/installed")"

  rm -f "$db/calls"
  out=$(eval "$load"; keep_packages; remove_plasma_meta; remove_bloat)
  check "debloat: second run changes nothing" "no|1" "$([[ -e "$db/calls" ]] && echo yes || echo no)|$(grep -c '^\[Installed\]  Packages to keep' <<<"$out")"

  printf '%s\n' plasma-meta kwin >"$db/installed"
  out=$(eval "$load"; pacman() { [[ "$1" == -Q ]]; }; keep_packages 2>&1; echo not-reached)
  check "debloat: unreadable dependencies stop before anything is removed" "0|no" "$(grep -c not-reached <<<"$out")|$([[ -e "$db/calls" ]] && echo yes || echo no)"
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

# ── Schritt 5: Update-Übersicht scintilla-updates ────────────────────────────

# Startet scintilla-updates mit Attrappen (Modus: full, pull-ok oder none; danach Argumente, stdin geht weiter).
run_updates() {
  local mode=$1 bin="$TMP/updates-bin" repo="$TMP/updates-repo" log="$TMP/updates-calls.log"
  shift
  rm -rf "$bin" "$repo" "$log"
  mkdir -p "$repo"
  printf '#!/bin/sh\necho install.sh >>"%s"\n' "$log" >"$repo/install.sh"
  stub "$bin" sudo <<<"#!/bin/sh"$'\n'"echo \"sudo \$*\" >>\"$log\""
  stub "$bin" pacman <<<$'#!/bin/sh\nexit 1'
  if [[ "$mode" == none ]]; then
    stub "$bin" checkupdates <<<$'#!/bin/sh\nexit 2'
    stub "$bin" paru <<<$'#!/bin/sh\nexit 1'
    stub "$bin" fwupdmgr <<<$'#!/bin/sh\necho "No updatable devices" >&2\nexit 2'
    stub "$bin" git <<<$'#!/bin/sh\ncase "$*" in *rev-list*) echo 0 ;; esac'
  else
    stub "$bin" checkupdates <<<"#!/bin/sh"$'\n'"cat \"$FIXTURES/checkupdates.txt\""
    stub "$bin" paru <<<"#!/bin/sh"$'\n'"case \"\$*\" in -Qua) echo 'google-chrome 1 -> 2' ;; *) echo \"paru \$*\" >>\"$log\" ;; esac"
    stub "$bin" fwupdmgr <<<"#!/bin/sh"$'\n'"echo \"fwupdmgr \$*\" >>\"$log\"; cat \"$FIXTURES/fwupd-get-updates.json\""
    stub "$bin" git <<EOF
#!/bin/sh
case "\$*" in
  *" pull "*) echo "git pull" >>"$log"; [ "$mode" = pull-ok ] || { echo "fatal: Not possible to fast-forward" >&2; exit 1; } ;;
  *rev-list*) echo 3 ;;
  *abbrev-ref*) echo main ;;
esac
EOF
  fi
  sed "s|@REPO@|$repo|" "$ROOT/bin/scintilla-updates" >"$TMP/scintilla-updates"
  PATH="$bin:$PATH" bash "$TMP/scintilla-updates" "$@" 2>&1
}

# Testet Gruppen, Fragen und Installationsbefehle von scintilla-updates.
test_updates() {
  local out log="$TMP/updates-calls.log"
  out=$(run_updates full)
  check "updates: header with count" 1 "$(grep -cE '^── Updates (─)+ 7 pending$' <<<"$out")"
  has_line "updates: scintilla entry" "$out" "[Scintilla]    3 new commits on main  git pull && bash install.sh"
  has_line "updates: important with impact" "$out" "[Important]    linux-zen        7.3.8.zen1-1 → 7.3.9.zen1-1  reboot needed"
  has_line "updates: AUR entry" "$out" "[AUR]          google-chrome    1 → 2"
  has_line "updates: firmware entry" "$out" "[Firmware]     System Firmware  FB05 → FB07  fwupdmgr update"
  has_line "updates: other packages by name" "$out" "[Packages]     bash konsole"
  has_line "updates: install hint" "$out" "Install with: sudo pacman -Syu, paru -Sua"

  out=$(printf 'y\n' | run_updates full --app)
  has_line "updates app: question with a and l" "$out" "[?] Install updates now? [a/y/N/l] y"
  has_line "updates app: packages collapsed" "$out" "[Packages]     2 more packages"
  check "updates app: y installs packages only" "sudo pacman -Syu|paru -Sua" "$(grep -E '^(sudo|paru|git|install)' "$log" | paste -sd '|')"
  check "updates app: firmware never installed" "fwupdmgr get-updates --json" "$(grep '^fwupdmgr' "$log")"

  out=$(printf 'l\na\n' | run_updates pull-ok --app)
  check "updates app: exit code 10 after installing" 10 "$?"
  has_line "updates app: l shows the names" "$out" "[Packages]     bash konsole"
  check "updates app: a installs all in order" "sudo pacman -Syu|paru -Sua|git pull|install.sh" "$(grep -E '^(sudo|paru|git|install)' "$log" | paste -sd '|')"

  out=$(printf 'a\n' | run_updates full --app)
  check "updates app: failed pull skips install.sh" "sudo pacman -Syu|paru -Sua|git pull" "$(grep -E '^(sudo|paru|git|install)' "$log" | paste -sd '|')"

  out=$(printf 'n\n' | run_updates full --app)
  check "updates app: n changes nothing" "" "$(grep -E '^(sudo|paru|git|install)' "$log")"

  out=$(run_updates none)
  has_line "updates: up to date" "$out" "[OK]    Updates      system is up to date"
}

# ── Schritt 6: Gesundheitscheck scintilla-doctor ─────────────────────────────

# Startet scintilla-doctor nur mit Attrappen im PATH (DOCTOR_STATE=sick oder healthy; Argumente und stdin gehen weiter).
run_doctor() {
  local bin="$TMP/doctor-bin" sys="$TMP/doctor-sys" log="$TMP/doctor-calls.log" tool state=${DOCTOR_STATE:-sick}
  rm -rf "$bin" "$sys" "$log"
  mkdir -p "$sys"/{proc/driver/nvidia,usr/lib/modules/{7.3.8-zen1-1-zen,7.3.8-arch1-1},sys/firmware/efi/efivars,sys/kernel/sched_ext/root} \
    "$sys"/{sys/class/drm/card2-eDP-1/device/device,boot/grub,etc/default,etc/pacman.d,etc/ufw,var/log,home/.cache/paru/clone}
  printf 'nvidia 12345 0 - Live 0x0\n' >"$sys/proc/modules"
  printf 'NVRM version: NVIDIA UNIX Open Kernel Module for x86_64  620.85.02  Release Build\n' >"$sys/proc/driver/nvidia/version"
  touch "$sys"/usr/lib/modules/{7.3.8-zen1-1-zen,7.3.8-arch1-1}/vmlinuz
  printf '[%s] [PACMAN] synchronizing package lists\n' "$(date +%Y-%m-%dT%H:%M:%S%z)" >"$sys/var/log/pacman.log"
  printf 'Filename Type Size Used Priority\n' >"$sys/proc/swaps"
  if [[ "$state" == sick ]]; then
    echo 0x10de >"$sys/sys/class/drm/card2-eDP-1/device/device/vendor"
    printf '\x06\x00\x00\x00\x01' >"$sys/sys/firmware/efi/efivars/SecureBoot-8be4df61"
    touch -d '2 days ago' "$sys/boot/grub/grub.cfg"
    touch "$sys/etc/default/grub" "$sys/etc/pacman.conf.pacnew"
    touch -d '20 days ago' "$sys/etc/pacman.d/mirrorlist"
  else
    echo 0x8086 >"$sys/sys/class/drm/card2-eDP-1/device/device/vendor"
    printf '\x06\x00\x00\x00\x00' >"$sys/sys/firmware/efi/efivars/SecureBoot-8be4df61"
    touch -d '2 days ago' "$sys/etc/default/grub"
    touch "$sys/boot/grub/grub.cfg" "$sys/etc/pacman.d/mirrorlist"
    echo lavd_1.1.5 >"$sys/sys/kernel/sched_ext/root/ops"
    printf '/dev/zram0 partition 4194300 0 100\n' >>"$sys/proc/swaps"
  fi
  for tool in grep sed head tail date awk paste sort fold numfmt cat od tr find stat timeout rm; do
    printf '#!%s\nexec %q "$@"\n' "$BASH" "$(command -v "$tool")" | stub "$bin" "$tool"
  done
  stub "$bin" uname <<<$'#!/bin/sh\necho 7.3.8-zen1-1-zen'
  stub "$bin" prime-run <<<$'#!/bin/sh'
  stub "$bin" id <<<$'#!/bin/sh\necho "lukas wheel"'
  stub "$bin" du <<<$'#!/bin/sh\necho "204800 x"'
  stub "$bin" sudo <<<"#!/bin/sh"$'\n'"echo \"sudo \$*\" >>\"$log\""
  printf '#!%s\nexec %q %q "$@"\n' "$BASH" "$BASH" "$ROOT/bin/scintilla-updates" | stub "$bin" scintilla-updates
  if [[ "$state" == sick ]]; then
    stub "$bin" dkms <<<$'#!/bin/sh\necho "nvidia/620.85.02, 7.3.8-zen1-1-zen, x86_64: installed"'
    stub "$bin" df <<'EOF'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
case "$*" in
  *" /home") echo "/dev/b 1000000000 500000000 500000000 50% /home" ;;
  *) echo "/dev/a 100000000 97000000 3000000 97% /" ;;
esac
EOF
    stub "$bin" findmnt <<<$'#!/bin/sh\ncase "$*" in *FSTYPE*) echo btrfs ;; *) echo "rw,relatime,ssd" ;; esac'
    stub "$bin" systemctl <<<$'#!/bin/sh\ncase "$*" in *--user*) ;; *) echo "foo.service loaded failed failed Foo" ;; esac'
    stub "$bin" checkupdates <<<"#!/bin/sh"$'\n'"cat \"$FIXTURES/checkupdates.txt\""
    stub "$bin" paru <<<"#!/bin/sh"$'\n'"case \"\$*\" in -Qua) echo 'google-chrome 1 -> 2' ;; *) echo \"paru \$*\" >>\"$log\" ;; esac"
    stub "$bin" paccache <<<$'#!/bin/sh\necho "==> finished dry run: 5 candidates (disk space saved: 300.00 MiB)"'
    stub "$bin" pacman <<'EOF'
#!/bin/sh
case "$*" in
  "-Q nvidia-utils") echo "nvidia-utils 620.90.01-1" ;;
  -Qdtq) printf 'liba\nlibb\n' ;;
  -Qi*) printf 'Installed Size  : 50.00 MiB\nInstalled Size  : 50.00 MiB\n' ;;
  *) exit 1 ;;
esac
EOF
    stub "$bin" journalctl <<'EOF'
#!/bin/sh
case "$*" in
  *--disk-usage*) echo "Archived and active journals take up 1.2G in the file system." ;;
  *--vacuum*) ;;
  *) printf 'e1\nACPI BIOS Error (bug): Failure creating named object\nACPI Error: AE_ALREADY_EXISTS\ne2\ne3\n' ;;
esac
EOF
  else
    stub "$bin" dkms <<<$'#!/bin/sh\necho "nvidia/620.85.02, 7.3.8-zen1-1-zen, x86_64: installed"\necho "nvidia/620.85.02, 7.3.8-arch1-1, x86_64: installed"'
    stub "$bin" df <<<$'#!/bin/sh\necho "/dev/a 1000000000 500000000 500000000 50% /"'
    stub "$bin" findmnt <<<$'#!/bin/sh\ncase "$*" in *FSTYPE*) echo btrfs ;; *) echo "rw,relatime,compress=zstd:1,ssd" ;; esac'
    stub "$bin" btrfs <<<$'#!/bin/sh\necho "[/dev/a].write_io_errs    0"\necho "[/dev/a].corruption_errs  0"'
    stub "$bin" ufw <<<$'#!/bin/sh'
    echo ENABLED=yes >"$sys/etc/ufw/ufw.conf"
    stub "$bin" systemctl <<<$'#!/bin/sh'
    stub "$bin" journalctl <<<$'#!/bin/sh'
    stub "$bin" snapper <<<"#!/bin/sh"$'\n'"printf 'number,date\n0,\n1,%s\n2,%s\n' '$(date -d '3 days ago' '+%Y-%m-%d %H:%M:%S')' '$(date '+%Y-%m-%d %H:%M:%S')'"
    stub "$bin" pacman <<'EOF'
#!/bin/sh
case "$*" in
  "-Q nvidia-utils") echo "nvidia-utils 620.85.02-1" ;;
  "-Q wireless-regdb") echo "wireless-regdb 2026.10.01-1" ;;
  *) exit 1 ;;
esac
EOF
  fi
  sed "s|^readonly SYSROOT=.*|readonly SYSROOT=$sys|" "$ROOT/bin/scintilla-doctor" >"$TMP/scintilla-doctor"
  # Greift die Ersetzung nicht, liefe der Test gegen echte Systemdateien: dann abbrechen.
  grep -q "^readonly SYSROOT=$sys\$" "$TMP/scintilla-doctor" || { echo "FAILED  doctor: could not prepare the helper copy"; failed=1; return 1; }
  HOME="$sys/home" XDG_CACHE_HOME='' PATH="$bin" "$BASH" "$TMP/scintilla-doctor" "$@" 2>&1
}

# Testet die Prüfungen, das Aufräumen und den App-Modus von scintilla-doctor.
test_doctor() {
  local out code log="$TMP/doctor-calls.log"
  out=$(run_doctor)
  code=$?
  check "doctor: exit code 1 on FAIL" 1 "$code"
  has_line "doctor: nvidia" "$out" "[OK]    Nvidia       module loaded, driver 620.85.02, prime-run available"
  has_line "doctor: dkms missing for a kernel" "$out" "[FAIL]  Nvidia DKMS  module not built for 7.3.8-arch1-1: sudo dkms autoinstall"
  has_line "doctor: display on Nvidia" "$out" "[NOTE]  Display      internal display on the Nvidia GPU: it stays awake, shorter battery life (BIOS MUX setting)"
  has_line "doctor: secure boot" "$out" "[OK]    Secure Boot  enabled"
  has_line "doctor: zen kernel" "$out" "[OK]    Kernel       Zen kernel 7.3.8-zen1-1-zen"
  has_line "doctor: reboot after driver update" "$out" "[WARN]  Reboot       required: Nvidia driver 620.85.02 is loaded, 620.90.01 is installed"
  has_line "doctor: stale grub.cfg" "$out" "[WARN]  Bootloader   grub.cfg is older than /etc/default/grub: sudo grub-mkconfig -o /boot/grub/grub.cfg"
  has_line "doctor: disk almost full" "$out" "[FAIL]  Storage      /: 2 GB free (3%), see Clean"
  has_line "doctor: disk ok" "$out" "[OK]    Storage      /home: 476 GB free (50%)"
  has_line "doctor: btrfs without compression" "$out" "[WARN]  Btrfs        no compress option on /: bash install.sh system, then reboot"
  has_line "doctor: no swap" "$out" "[WARN]  Swap         no swap or zram active"
  has_line "doctor: no scheduler" "$out" "[WARN]  Scheduler    no sched_ext scheduler active: systemctl status scx.service (bash install.sh system)"
  has_line "doctor: failed services" "$out" "[WARN]  Services     failed: foo.service"
  has_line "doctor: user units" "$out" "[OK]    User units   no failed units"
  has_line "doctor: no firewall" "$out" "[SKIP]  Firewall     not set up (ufw is not installed): bash install.sh system"
  has_line "doctor: snapper not set up" "$out" "[SKIP]  Snapshots    not set up (snapper is not installed)"
  has_line "doctor: updates" "$out" "[WARN]  Updates      pacman: 4 pending (checked now), AUR: 1 pending; install with: scintilla-doctor --app"
  has_line "doctor: old mirrorlist" "$out" "[WARN]  Mirrors      mirrorlist is 20 days old: is reflector.timer enabled? (bash install.sh system)"
  has_line "doctor: pacnew" "$out" "[WARN]  Pacnew       1 config file to merge (pacdiff): /etc/pacman.conf.pacnew"
  has_line "doctor: regdb missing" "$out" "[WARN]  WiFi         wireless-regdb missing (WiFi region rules): bash install.sh system"
  has_line "doctor: journal ignores ACPI lines" "$out" "[OK]    Journal      3 error lines since boot, 2 harmless ACPI firmware lines ignored"
  has_line "doctor: result" "$out" "10 warnings · 2 failures"
  check "doctor: clean header with sum" 1 "$(grep -cE '^── Clean (─)+ 600MB reclaimable$' <<<"$out")"
  has_line "doctor: clean pacman cache" "$out" "[pacman cache] 300MB    old package files (keeps the newest 2 versions)"
  has_line "doctor: clean orphans" "$out" "[Orphans]      100MB    2 packages nothing depends on: liba libb"
  has_line "doctor: clean journal" "$out" "[Journal]               logs older than 2 weeks (of 1.2GB in total)"
  has_line "doctor: clean user cache" "$out" "[User cache]   200MB    ~/.cache: paru/clone"
  has_line "doctor: clean hint without app" "$out" "Clean up with: scintilla-doctor --app"
  check "doctor: nothing changed without app" "no|yes" "$([[ -e "$log" ]] && echo yes || echo no)|$([[ -d "$TMP/doctor-sys/home/.cache/paru/clone" ]] && echo yes || echo no)"

  out=$(printf 'n\nn\n\n' | run_doctor --app)
  check "doctor app: update header" 1 "$(grep -cE '^── Updates (─)+ 5 pending$' <<<"$out")"
  has_line "doctor app: install question" "$out" "[?] Install updates now? [y/N/l] n"
  check "doctor app: no short updates line" 0 "$(grep -c '^\[WARN\]  Updates' <<<"$out")"
  has_line "doctor app: clean question" "$out" "[?] Clean up now? [y/N] n"
  check "doctor app: no answers, nothing changed" "no|yes|0" \
    "$([[ -e "$log" ]] && echo yes || echo no)|$([[ -d "$TMP/doctor-sys/home/.cache/paru/clone" ]] && echo yes || echo no)|$(grep -c '^── Re-check' <<<"$out")"
  has_line "doctor app: result" "$out" "9 warnings · 2 failures"
  has_line "doctor app: reaches the end" "$out" "[?] Press Enter to close. "

  out=$(printf 'y\ny\n\n' | run_doctor --app)
  check "doctor app: installs and cleans in order" \
    "sudo pacman -Syu|paru -Sua|sudo paccache -rk2|sudo pacman -Rns liba libb|sudo journalctl --vacuum-time=2weeks" "$(paste -sd '|' "$log" 2>/dev/null)"
  check "doctor app: user cache removed" no "$([[ -d "$TMP/doctor-sys/home/.cache/paru/clone" ]] && echo yes || echo no)"
  has_line "doctor app: clean freed" "$out" "Freed 0B on /"
  check "doctor app: re-check after installing" 1 "$(grep -c '^── Re-check' <<<"$out")"

  out=$(DOCTOR_STATE=healthy run_doctor)
  code=$?
  check "doctor healthy: exit code 0" 0 "$code"
  has_line "doctor healthy: dkms" "$out" "[OK]    Nvidia DKMS  module built for all 2 installed kernels"
  has_line "doctor healthy: display on Intel" "$out" "[OK]    Display      internal display on the Intel GPU, Nvidia only on demand"
  has_line "doctor healthy: secure boot" "$out" "[OK]    Secure Boot  disabled"
  has_line "doctor healthy: reboot" "$out" "[OK]    Reboot       not needed, running kernel is the installed one"
  has_line "doctor healthy: bootloader" "$out" "[OK]    Bootloader   GRUB, grub.cfg is up to date"
  has_line "doctor healthy: btrfs" "$out" "[OK]    Btrfs        no device errors, compress=zstd:1"
  has_line "doctor healthy: swap" "$out" "[OK]    Swap         zram0 4 GB"
  has_line "doctor healthy: scheduler" "$out" "[OK]    Scheduler    sched_ext: lavd_1.1.5"
  has_line "doctor healthy: firewall" "$out" "[OK]    Firewall     ufw enabled"
  has_line "doctor healthy: snapper" "$out" "[OK]    Snapshots    2, newest 0 days old"
  has_line "doctor healthy: updates without checkupdates" "$out" "[OK]    Updates      pacman: 0 pending (last sync 0h ago)"
  has_line "doctor healthy: nothing to clean" "$out" "[OK]    Clean        nothing to clean up"
  has_line "doctor healthy: result" "$out" "0 warnings · 0 failures"
}

# ── Schritt 7: Scintilla Install und Scintilla Orbit ─────────────────────────

# Testet scintilla-install (Pull-Frage, Start von install.sh) und das Installieren der Scintilla-Befehle.
test_scintilla_apps() {
  local bin="$TMP/install-bin" repo="$TMP/install-repo" home="$TMP/apps-home" out
  mkdir -p "$repo" "$home"
  printf 'echo "install.sh $*"\n' >"$repo/install.sh"
  stub "$bin" git <<<$'#!/bin/sh\ncase "$*" in *rev-list*) echo 2 ;; *" pull "*) echo "git pull" ;; esac'
  sed "s|@REPO@|$repo|" "$ROOT/bin/scintilla-install" >"$TMP/scintilla-install"
  out=$(printf 'y\n\n' | PATH="$bin:$PATH" bash "$TMP/scintilla-install" apps 2>&1)
  has_line "install app: offers to pull" "$out" "[?] 2 new commits on GitHub. Pull before installing? [y/N] y"
  check "install app: pulls, installs, waits for Enter" "git pull|install.sh apps|[?] Press Enter to close. |" "$(tail -n 3 <<<"$out" | tr '\n' '|')"
  out=$(bash "$ROOT/bin/scintilla-install" </dev/null 2>&1)
  check "install app: missing repository fails" 1 "$?"

  out=$(
    HOME=$home SCRIPT_DIR=$ROOT
    . "$ROOT/lib/common.sh"; . "$ROOT/steps/05-apps.sh"
    install_if_changed() { cat >"$TMP/apps-$3"; }
    install_scintilla_commands
  )
  has_line "apps: repository path filled in" "$(<"$TMP/apps-scintilla-install")" "readonly REPO=\"$ROOT\""
}

# Führt eine Funktion des Bereichs "apps" aus (Funktion; APPS_SCRIPT_DIR ersetzt den Repo-Ordner).
run_apps_step() {
  (
    HOME="$TMP/orbit-home" SCRIPT_DIR=${APPS_SCRIPT_DIR:-$ROOT} PATH="$TMP/orbit-bin:$PATH"
    . "$ROOT/lib/common.sh"; . "$ROOT/steps/05-apps.sh"
    install_if_changed() { cat >"$TMP/apps-$3"; }
    "$1"
  ) 2>&1
}

# Testet das Entfernen der alten App-Einträge und das Installieren von Scintilla Orbit aus orbit/.
test_orbit() {
  local home="$TMP/orbit-home" apps icons orbit out
  apps="$home/.local/share/applications" icons="$home/.local/share/icons/hicolor/scalable/apps" orbit="$TMP/orbit-root/orbit"
  mkdir -p "$apps" "$icons"
  printf '[Desktop Entry]\nExec=konsole -e /usr/local/bin/scintilla-doctor --app\n' >"$apps/scintilla-doctor.desktop"
  printf '[Desktop Entry]\nExec=my-own-install\n' >"$apps/scintilla-install.desktop"
  touch "$icons/scintilla-doctor.svg" "$icons/scintilla-install.svg"
  out=$(run_apps_step remove_old_scintilla_launchers)
  has_line "orbit: old Scintilla entry removed" "$out" \
    "[Applied]    Removed the old app 'Scintilla Doctor' (Scintilla Orbit replaces it, the command scintilla-doctor stays)"
  check "orbit: old entry and icon gone" "" "$(ls "$apps/scintilla-doctor.desktop" "$icons/scintilla-doctor.svg" 2>/dev/null)"
  has_line "orbit: foreign entry kept" "$out" "[Info]       Keeping $apps/scintilla-install.desktop: not created by Scintilla"
  check "orbit: foreign entry and icon stay" 0 "$(ls "$apps/scintilla-install.desktop" "$icons/scintilla-install.svg" >/dev/null; echo $?)"
  rm "$apps/scintilla-install.desktop"
  check "orbit: second run removes nothing" "" "$(run_apps_step remove_old_scintilla_launchers)"

  check "orbit: uses the folder in this repository" "$ROOT/orbit" "$(SCRIPT_DIR=$ROOT; . "$ROOT/lib/common.sh"; . "$ROOT/steps/05-apps.sh"; echo "$ORBIT_DIR")"
  check "orbit: folder has its installer" 0 "$([[ -f "$ROOT/orbit/install.sh" ]]; echo $?)"

  mkdir -p "$orbit"
  export APPS_SCRIPT_DIR="$TMP/orbit-root"
  printf '%s\n' 'printf "── Scintilla Orbit ──\n[Installed]  Icon\n[Unchanged]  App menu entry\n[Info]       $HOME/.local/bin is not in PATH; x\n[Info]       psutil is missing\n[Done]       Start it\n"' >"$orbit/install.sh"
  out=$(run_apps_step run_orbit_install)
  check "orbit: install.sh output in installer style" \
    "[Installing] Scintilla Orbit: Icon|[Installed]  Scintilla Orbit: App menu entry|[Info]       Scintilla Orbit: psutil is missing|" \
    "$(tr '\n' '|' <<<"$out")"
  printf 'echo "[Error]      PySide6 is missing" >&2; exit 1\n' >"$orbit/install.sh"
  out=$(run_apps_step run_orbit_install)
  has_line "orbit: failed install.sh only warns" "$out" "[Info]       Scintilla Orbit was not installed (see above). Fix it, then run: bash install.sh apps"
  has_line "orbit: install.sh error shown" "$out" "[Info]       Scintilla Orbit: PySide6 is missing"
  unset APPS_SCRIPT_DIR

  (
    HOME=$home SCRIPT_DIR=$ROOT
    . "$ROOT/lib/common.sh"; . "$ROOT/steps/05-apps.sh"
    install_if_changed() { cat >"$TMP/apps-$3"; }
    install_packages() { :; }; run_orbit_install() { :; }
    install_orbit
  )
  has_line "orbit: command starts the user's launcher" "$(<"$TMP/apps-scintilla-orbit")" 'exec "$HOME/.local/bin/scintilla-orbit" "$@"'
}

# ── Schritt 8: Look des Bereichs "theme" ─────────────────────────────────────

# Legt die Attrappen für KDE-Werkzeuge an; Einstellungen landen als Dateien in einem Ordner, Aufrufe in einem Protokoll.
theme_stubs() {
  local bin=$1 store=$2 log=$3 tool
  mkdir -p "$store"
  for tool in kreadconfig6 kwriteconfig6; do
    stub "$bin" "$tool" <<EOF
#!/usr/bin/env bash
id='' delete=0 value=''
while ((\$#)); do
  case \$1 in
    --file | --group | --key) id+="\$2|"; shift 2 ;;
    --delete) delete=1; shift ;;
    *) value=\$1; shift ;;
  esac
done
file="$store/\${id// /_}"
if [[ \$0 == *kreadconfig6 ]]; then
  [[ ! -f "\$file" ]] || cat "\$file"
  exit 0
fi
echo "kwriteconfig6 \$id" >>"$log"
if ((delete)); then rm -f "\$file"; else printf '%s\n' "\$value" >"\$file"; fi
EOF
  done
  stub "$bin" plasma-apply-colorscheme <<EOF
#!/bin/sh
echo "plasma-apply-colorscheme \$*" >>"$log"
case "\$1" in
  --accent-color) echo 226,121,78 >"$store/kdeglobals|General|AccentColor|" ;;
  *) echo "\$1" >"$store/kdeglobals|General|ColorScheme|" ;;
esac
EOF
  stub "$bin" plasma-apply-cursortheme <<<"#!/bin/sh"$'\n'"echo \"plasma-apply-cursortheme \$*\" >>\"$log\"; echo \"\$1\" >\"$store/kcminputrc|Mouse|cursorTheme|\""
  # Die Leiste meldet beim ersten Skript eine Änderung, danach keine mehr.
  stub "$bin" qdbus6 <<EOF
#!/bin/sh
[ "\$3" = org.kde.PlasmaShell.evaluateScript ] || exit 0
printf '%s\n' "\$4" >"$store/panel.js"
if [ -e "$store/panel-done" ]; then echo "scintilla-panel: unchanged"; else echo "scintilla-panel: start icon, pinned apps"; fi
touch "$store/panel-done"
EOF
  stub "$bin" fc-list <<<$'#!/bin/sh\necho "$1"'
}

# Testet Farbschema, zweiten Lauf, Prompt, Konsole-Profil, Leisten-Skript und reset-theme.
test_theme() {
  local bin="$TMP/theme-bin" store="$TMP/theme-store" log="$TMP/theme-calls.log" home="$TMP/theme-home" src="$TMP/theme-apps" out calls
  # shellcheck disable=SC2016  # die Variablen sollen erst beim eval ausgewertet werden
  local load='HOME=$home SCRIPT_DIR=$ROOT PATH="$bin:$PATH"; . "$ROOT/lib/common.sh"; . "$ROOT/steps/07-theme.sh"'
  mkdir -p "$home" "$src"
  theme_stubs "$bin" "$store" "$log"
  printf 'mine\n' >"$home/.bashrc"

  out=$(eval "$load"; apply_theme; echo "relogin=$THEME_RELOGIN_NEEDED")
  has_line "theme: first run asks to log out" "$out" "relogin=1"
  has_line "theme: color scheme has the accent" "$(<"$home/.local/share/color-schemes/Scintilla.colors")" "BackgroundNormal=226,121,78"
  has_line "theme: color scheme is named" "$(<"$home/.local/share/color-schemes/Scintilla.colors")" "ColorScheme=Scintilla"
  has_line "theme: color scheme selected" "$(<"$log")" "plasma-apply-colorscheme Scintilla"
  has_line "theme: unset accent color is set" "$(<"$log")" "plasma-apply-colorscheme --accent-color #E2794E"
  has_line "theme: UI font" "$(<"$store/kdeglobals|General|font|")" "Nunito,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  has_line "theme: monospace font" "$(<"$store/kdeglobals|General|fixed|")" "JetBrains Mono,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  has_line "theme: cursor inherits Breeze" "$(<"$home/.icons/Scintilla/index.theme")" "Inherits=breeze_cursors"
  has_line "theme: cursor selected" "$(<"$log")" "plasma-apply-cursortheme Scintilla"
  has_line "theme: Konsole colors" "$(<"$home/.local/share/konsole/Scintilla.colorscheme")" "Color=23,22,21"
  has_line "theme: Konsole profile uses the scheme" "$(<"$home/.local/share/konsole/Scintilla.profile")" "ColorScheme=Scintilla"
  has_line "theme: Konsole default profile set when empty" "$(<"$store/konsolerc|Desktop_Entry|DefaultProfile|")" "Scintilla.profile"
  check "theme: app icon copied" 0 "$(cmp "$ROOT/assets/icons/apps/scintilla-dolphin.png" "$home/.local/share/icons/hicolor/512x512/apps/scintilla-dolphin.png"; echo $?)"
  check "theme: prompt block keeps own lines" "mine||# >>> scintilla-os prompt >>>" "$(head -n 3 "$home/.bashrc" | paste -sd '|')"
  has_line "theme: prompt greets in the first shell only" "$(<"$home/.bashrc")" 'if [[ $SHLVL -eq 1 ]] && command -v fastfetch >/dev/null; then fastfetch; fi'
  check "theme: prompt has the accent user" 1 "$(grep -c '^PS1=.*38;2;236;154;120m' "$home/.bashrc")"
  has_line "theme: fastfetch config has the marker" "$(head -n 1 "$home/.config/fastfetch/config.jsonc")" "// managed by scintilla-os"
  has_line "theme: panel reported" "$out" "[Applied]    Panel: start icon, pinned apps"
  check "theme: panel script never rebuilds or removes" 0 "$(grep -cE 'new Panel|loadTemplate|loadSerializedLayout|remove\(|resetLayout|lookandfeel' "$store/panel.js")"

  calls=$(wc -l <"$log")
  out=$(eval "$load"; apply_theme; echo "relogin=$THEME_RELOGIN_NEEDED")
  check "theme: second run changes nothing" "0|0|1|1" \
    "$(grep -cE '^\[(Applied|Installing)\]' <<<"$out")|$(($(wc -l <"$log") - calls))|$(grep -c '^# >>> scintilla-os prompt >>>$' "$home/.bashrc")|$(grep -cx 'relogin=0' <<<"$out")"

  # Altes Schema und alte Zeiger (z. B. nach einem Farbwechsel): beides muss neu geladen werden.
  calls=$(wc -l <"$log")
  echo old >>"$home/.local/share/color-schemes/Scintilla.colors"
  echo old >>"$home/.icons/Scintilla/index.theme"
  out=$(eval "$load"; apply_color_scheme; apply_cursor)
  check "theme: changed scheme and cursors are reloaded" \
    "plasma-apply-colorscheme BreezeDark|plasma-apply-colorscheme Scintilla|plasma-apply-cursortheme breeze_cursors|plasma-apply-cursortheme Scintilla" \
    "$(tail -n +$((calls + 1)) "$log" | paste -sd '|')"
  has_line "theme: reload is reported" "$out" "[Applied]    Color scheme: Scintilla (reloaded)"
  check "theme: reload restores the files" "0|0" \
    "$(grep -cx old "$home/.local/share/color-schemes/Scintilla.colors")|$(grep -cx old "$home/.icons/Scintilla/index.theme")"
  calls=$(wc -l <"$log")
  out=$(eval "$load"; apply_color_scheme; apply_cursor)
  check "theme: no reload without a change" 0 "$(($(wc -l <"$log") - calls))"

  out=$(eval "$load"; panel_script applications:a.desktop applications:b.desktop)
  has_line "panel script: pins as a list" "$out" 'var pins = ["applications:a.desktop", "applications:b.desktop"];'
  check "panel script: appends to the current pins" 1 "$(grep -cF 'current.concat(missing)' <<<"$out")"

  printf '[Desktop Entry]\nName=Dolphin\nIcon=org.kde.dolphin\n\n[Desktop Action new]\nIcon=window-new\n' >"$src/org.kde.dolphin.desktop"
  printf '[Desktop Entry]\nName=Mine\nIcon=mine\n' >"$home/.local/share/applications/systemsettings.desktop"
  cp "$home/.local/share/applications/systemsettings.desktop" "$src/systemsettings.desktop"
  out=$(eval "$load"; icon_launcher org.kde.dolphin scintilla-dolphin "$src"; icon_launcher systemsettings scintilla-systemsettings "$src")
  check "icon launcher: replaces only the app icon" "[Desktop Entry]|Name=Dolphin|Icon=scintilla-dolphin||[Desktop Action new]|Icon=window-new|" \
    "$(tr '\n' '|' <"$home/.local/share/applications/org.kde.dolphin.desktop")"
  has_line "icon launcher: foreign copy is kept" "$(<"$home/.local/share/applications/systemsettings.desktop")" "Icon=mine"

  echo Other.profile >"$store/konsolerc|Desktop_Entry|DefaultProfile|"
  echo 61,174,233 >"$store/kdeglobals|General|AccentColor|"
  out=$(eval "$load"; apply_konsole; apply_color_scheme)
  has_line "theme: foreign Konsole default profile is kept" "$(<"$store/konsolerc|Desktop_Entry|DefaultProfile|")" "Other.profile"
  has_line "theme: foreign accent color is replaced" "$(<"$log")" "plasma-apply-colorscheme --accent-color #E2794E"

  out=$(eval "$load"; reset_theme; reset_theme)
  check "reset: scheme, cursor, fonts" "BreezeDark|breeze_cursors|no|no" \
    "$(<"$store/kdeglobals|General|ColorScheme|")|$(<"$store/kcminputrc|Mouse|cursorTheme|")|$([[ -e "$store/kdeglobals|General|font|" ]] && echo yes || echo no)|$([[ -e "$store/kdeglobals|General|AccentColor|" ]] && echo yes || echo no)"
  check "reset: foreign Konsole profile and launcher stay, ours go" "Other.profile|yes|no" \
    "$(<"$store/konsolerc|Desktop_Entry|DefaultProfile|")|$([[ -e "$home/.local/share/applications/systemsettings.desktop" ]] && echo yes || echo no)|$([[ -e "$home/.local/share/applications/org.kde.dolphin.desktop" ]] && echo yes || echo no)"
  check "reset: prompt and fastfetch removed" "mine||no" "$(tr '\n' '|' <"$home/.bashrc")$([[ -e "$home/.config/fastfetch/config.jsonc" ]] && echo yes || echo no)"
  check "reset: second run changes nothing" 1 "$(grep -c '^\[Applied\]    Removed prompt' <<<"$out")"

  echo Scintilla.profile >"$store/konsolerc|Desktop_Entry|DefaultProfile|"
  printf '// mine\n' >"$home/.config/fastfetch/config.jsonc"
  out=$(eval "$load"; reset_theme; apply_fastfetch)
  check "reset: own Konsole profile cleared, foreign fastfetch kept" "no|// mine" \
    "$([[ -e "$store/konsolerc|Desktop_Entry|DefaultProfile|" ]] && echo yes || echo no)|$(<"$home/.config/fastfetch/config.jsonc")"

  rm "$bin/qdbus6"
  stub "$bin" qdbus6 <<<$'#!/bin/sh\nexit 1'
  calls=$(wc -l <"$log")
  out=$(eval "$load"; apply_color_scheme; apply_cursor; apply_panel)
  check "theme: without Plasma nothing is applied" "0|3" "$(($(wc -l <"$log") - calls))|$(grep -c '^\[Info\]       Plasma is not running' <<<"$out")"
}

# ── Schritt 9: Schnappschüsse des Bereichs "snapshots" ───────────────────────

# Attrappen für den Bereich "snapshots": Aufrufe landen in $r/calls, der Zustand in Dateien unter $r.
snapshot_stubs() {
  sudo() { "$@"; }
  pacman() { case $1 in -Q) grep -qxF "$2" "$r/pkgs" 2>/dev/null ;; *) echo "pacman $*" >>"$r/calls"; printf '%s\n' "${@:4}" >>"$r/pkgs" ;; esac; }
  findmnt() {
    case "$*" in
      "-no FSROOT -M /") echo "${ROOT_FSROOT:-/@}" ;;
      "-no FSROOT -M /.snapshots") [[ -f "$r/mounted" ]] && cat "$r/mounted" ;;
      "-no UUID /") echo abc-123 ;;
      "-no SOURCE /") echo "/dev/vda2[/@]" ;;
    esac
  }
  snapper() {
    local setting
    echo "snapper $*" >>"$r/calls"
    case "$*" in
      *create-config*) mkdir -p "$r/.snapshots" "$r/etc/snapper/configs"; printf 'TIMELINE_CREATE="yes"\nNUMBER_LIMIT="50"\n' >"$r/etc/snapper/configs/root" ;;
      *set-config*) for setting in "${@:4}"; do sed -i "/^${setting%%=*}=/d" "$r/etc/snapper/configs/root"; echo "${setting%%=*}=\"${setting#*=}\"" >>"$r/etc/snapper/configs/root"; done ;;
      *"list --columns description") cat "$r/list" 2>/dev/null; true ;;
      *"list --columns number,date") printf 'number,date\n0,\n'; [[ ! -f "$r/list" ]] || printf '1,%s\n' "${NEWEST:-$(date '+%Y-%m-%d %H:%M:%S')}" ;;
      *" create "*) echo "${*: -1}" >>"$r/list" ;;
    esac
  }
  mount() { echo "mount $*" >>"$r/calls"; [[ "$*" != /.snapshots ]] || echo /@snapshots >"$r/mounted"; }
  umount() { echo "umount" >>"$r/calls"; }
  mountpoint() { true; }
  btrfs() { echo "btrfs $*" | sed 's|[^ ]*/tmp\.[^/]*|TOP|' >>"$r/calls"; }
  mkinitcpio() { echo "mkinitcpio $*" >>"$r/calls"; }
  systemctl() {
    case $1 in
      is-enabled) grep -qxF "$3" "$r/units" 2>/dev/null ;;
      *) echo "systemctl $*" >>"$r/calls"; [[ $1 != enable ]] || echo "${*: -1}" >>"$r/units" ;;
    esac
  }
  install_if_changed() { if [[ -f "$r/dropin" ]]; then installed "$3"; else installing "$3"; cat >"$r/dropin"; fi; }
}

# Legt den Wurzelordner mit fstab und mkinitcpio.conf für einen Test neu an.
snapshot_root() {
  rm -rf "$r"
  mkdir -p "$r/etc"
  printf 'UUID=abc-123\t/\tbtrfs\trw,relatime,subvol=/@,compress=zstd:1\t0 0\nUUID=abc-123\t/home\tbtrfs\trw,subvol=/@home\t0 0\n' >"$r/etc/fstab"
  printf 'HOOKS=(base udev block filesystems fsck)\n' >"$r/etc/mkinitcpio.conf"
}

# Startet scintilla-snapshot mit Attrappen; die Aufrufe mit sudo landen in $TMP/snap-helper/calls (Argumente und stdin gehen weiter).
run_snapshot_helper() {
  local bin="$TMP/snap-helper/bin" sys="$TMP/snap-helper/sys" log="$TMP/snap-helper/calls"
  rm -rf "$TMP/snap-helper"
  mkdir -p "$sys/proc" "$TMP/snap-helper/tmp"
  echo "BOOT_IMAGE=/@/boot/vmlinuz-linux-zen root=UUID=abc-123 rw rootflags=subvol=@snapshots/3/snapshot quiet" >"$sys/proc/cmdline"
  stub "$bin" sudo <<<"#!/bin/sh"$'\n'"echo \"\$*\" >>\"$log\""$'\n'"exec \"\$@\""
  # mount legt die Subvolumes der obersten Ebene als Ordner an, umount räumt sie wieder weg.
  stub "$bin" mount <<<$'#!/bin/sh\nfor dir; do :; done\nmkdir -p "$dir/@/etc" "$dir/@snapshots/3/snapshot"\ntouch "$dir/mounted"'
  stub "$bin" umount <<<$'#!/bin/sh\nrm -rf "$1"/* "$1"/.[!.]*'
  stub "$bin" mountpoint <<<$'#!/bin/sh\n[ -e "$2/mounted" ]'
  stub "$bin" btrfs <<<$'#!/bin/sh\n[ -z "$BTRFS_FAILS" ] || exit 1\nfor dir; do :; done\nmkdir "$dir"'
  stub "$bin" snapper <<<$'#!/bin/sh\ncase "$*" in *" create "*) echo 7 ;; *) echo "snapper $*" ;; esac'
  sed "s|^readonly SYSROOT=.*|readonly SYSROOT=$sys|" "$ROOT/bin/scintilla-snapshot" >"$TMP/scintilla-snapshot"
  grep -q "^readonly SYSROOT=$sys\$" "$TMP/scintilla-snapshot" || { echo "FAILED  snapshot helper: could not prepare the helper copy"; failed=1; return 1; }
  TMPDIR="$TMP/snap-helper/tmp" PATH="$bin:$PATH" "$BASH" "$TMP/scintilla-snapshot" "$@" 2>&1
}

# Gibt die sudo-Aufrufe von scintilla-snapshot mit festen Namen für Ordner und Datum aus.
snapshot_helper_calls() {
  sed -E 's|[^ ]*/tmp\.[^/ ]*|TOP|g; s|@old-[0-9-]+|@old-DATE|g' "$TMP/snap-helper/calls" 2>/dev/null | tr '\n' '|'
}

# Testet den Bereich "snapshots" und scintilla-snapshot mit Attrappen.
test_snapshots() {
  local r="$TMP/snap" out
  # shellcheck disable=SC2016  # $ROOT soll erst beim eval ausgewertet werden
  local load='. "$ROOT/lib/common.sh"; . "$ROOT/steps/02-system.sh"; . "$ROOT/steps/08-snapshots.sh"; snapshot_stubs'

  snapshot_root
  out=$(eval "$load"; setup_snapshots "$r"; echo "ok=$SNAPSHOT_LAYOUT_OK reboot=$SYSTEM_REBOOT_NEEDED"; setup_snapshots "$r"; echo "ok=$SNAPSHOT_LAYOUT_OK")
  check "snapshots: both runs finish" "ok=1 reboot=1|ok=1|" "$(grep '^ok=' <<<"$out" | tr '\n' '|')"
  check "snapshots: commands of the first run, none in the second" \
    "pacman -S --needed --noconfirm snapper snap-pac grub-btrfs inotify-tools|snapper -c root create-config /|mount -o subvolid=5 /dev/vda2 TOP|btrfs subvolume create TOP/@snapshots|umount|mount /.snapshots|snapper -c root set-config TIMELINE_CLEANUP=yes TIMELINE_LIMIT_HOURLY=0 TIMELINE_LIMIT_DAILY=3 TIMELINE_LIMIT_WEEKLY=0 TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_QUARTERLY=0 TIMELINE_LIMIT_YEARLY=0 NUMBER_CLEANUP=yes NUMBER_LIMIT=10 NUMBER_LIMIT_IMPORTANT=5 SYNC_ACL=yes ALLOW_GROUPS=wheel|mkinitcpio -P|systemctl daemon-reload|systemctl enable --now snapper-timeline.timer|systemctl enable --now snapper-cleanup.timer|systemctl enable --now grub-btrfsd.service|snapper -c root --csvout list --columns description|snapper -c root create --description Scintilla baseline|snapper -c root --csvout list --columns description|" \
    "$(sed 's|[^ ]*/tmp\.[^/ ]*|TOP|' "$r/calls" | tr '\n' '|')"
  check "snapshots: fstab line added once, options of /" \
    "UUID=abc-123	/.snapshots	btrfs	rw,relatime,compress=zstd:1,subvol=/@snapshots	0 0|" "$(grep '/\.snapshots' "$r/etc/fstab" | tr '\n' '|')"
  check "snapshots: other fstab lines untouched" 3 "$(grep -c . "$r/etc/fstab")"
  check "snapshots: hook added once" "HOOKS=(base udev block filesystems fsck grub-btrfs-overlayfs)" "$(<"$r/etc/mkinitcpio.conf")"
  check "snapshots: permissions 750" 750 "$(stat -c %a "$r/.snapshots")"
  has_line "snapshots: second run reports the layout" "$out" "[Installed]  /.snapshots (subvolume @snapshots)"
  has_line "snapshots: second run reports the settings" "$out" "[Installed]  Snapper settings"
  has_line "snapshots: second run reports the baseline" "$out" "[Installed]  Snapshot 'Scintilla baseline'"

  snapshot_root
  mkdir -p "$r/.snapshots/1" "$r/etc/snapper/configs"
  touch "$r/.snapshots/1/info.xml" "$r/etc/snapper/configs/root"
  out=$(eval "$load"; setup_snapshots "$r"; echo "ok=$SNAPSHOT_LAYOUT_OK")
  has_line "snapshots: existing snapshots stop the setup" "$out" "ok=0"
  has_line "snapshots: existing snapshots are reported" "$out" \
    "[Info]       Skipping snapshots: /.snapshots is not empty (existing snapshots?). Nothing was deleted, move them to @snapshots by hand."
  check "snapshots: existing snapshots are kept, nothing else runs" "1 1 0|pacman -S --needed --noconfirm snapper snap-pac grub-btrfs inotify-tools|" \
    "$(ls "$r/.snapshots/1" | wc -l) $(grep -c . "$r/etc/mkinitcpio.conf") $(grep -c '\.snapshots' "$r/etc/fstab")|$(tr '\n' '|' <"$r/calls")"

  snapshot_root
  mkdir "$r/.snapshots"
  out=$(eval "$load"; setup_snapshots "$r"; echo "ok=$SNAPSHOT_LAYOUT_OK")
  has_line "snapshots: folder without config stops the setup" "$out" "ok=0"
  check "snapshots: folder without config is kept" "yes 0" "$([[ -d "$r/.snapshots" ]] && echo yes) $(grep -c '^snapper' "$r/calls")"

  snapshot_root
  out=$(eval "$load"; echo /@other >"$r/mounted"; setup_snapshots "$r"; echo "ok=$SNAPSHOT_LAYOUT_OK")
  has_line "snapshots: foreign mount stops the setup" "$out" "ok=0"
  snapshot_root
  out=$(eval "$load"; ROOT_FSROOT=/@snapshots/3/snapshot; setup_snapshots "$r"; [[ -e "$r/calls" ]] || echo "no calls")
  has_line "snapshots: booted from a snapshot does nothing" "$out" "no calls"

  snapshot_root
  out=$(eval "$load"; setup_snapshots "$r" >/dev/null
    NEWEST=$(date -d '2 hours ago' '+%Y-%m-%d %H:%M:%S'); snapshot_before_install "$r"
    NEWEST=''; snapshot_before_install "$r")
  check "snapshots: one before install, none within the hour" \
    "[Info]       Snapshot 'Before Scintilla install' created|[Info]       No snapshot before this run: the newest one is less than 60 minutes old|" "$(tr '\n' '|' <<<"$out")"
  has_line "snapshots: before install uses number cleanup" "$(<"$r/calls")" \
    "snapper -c root create --type single --cleanup-algorithm number --description Before Scintilla install"
  out=$(eval "$load"; rm "$r/mounted"; snapshot_before_install "$r"; echo "rc=$?")
  check "snapshots: no snapshot before install without the setup" "rc=0" "$out"

  printf 'menuentry Arch\n' >"$r/grub.cfg"
  out=$(eval "$load"; request_snapshot_menu "$r/grub.cfg"; echo "$GRUB_CHANGED"; GRUB_CHANGED=0
    echo 'configfile "${prefix}/grub-btrfs.cfg"' >>"$r/grub.cfg"; request_snapshot_menu "$r/grub.cfg"; echo "$GRUB_CHANGED")
  check "snapshots: GRUB menu requested only while the submenu is missing" "1|0|" "$(tr '\n' '|' <<<"$out")"

  out=$(run_snapshot_helper)
  check "snapshot helper: lists by default" "snapper -c root list|" "$(tr '\n' '|' <<<"$out")"
  out=$(run_snapshot_helper create before update </dev/null)
  check "snapshot helper: creates with the description" "Snapshot 7 created: before update|" "$(tr '\n' '|' <<<"$out")"
  out=$(run_snapshot_helper restore 3 <<<n)
  has_line "snapshot helper: restore says no" "$out" "Nothing changed."
  check "snapshot helper: restore does nothing on no" "" "$(snapshot_helper_calls)"
  out=$(run_snapshot_helper restore 3 <<<y)
  check "snapshot helper: restore command sequence" \
    "mount -o subvolid=5 UUID=abc-123 TOP|test -d TOP/@snapshots/3/snapshot|test -d TOP/@|test ! -e TOP/@old-DATE|mv -T TOP/@ TOP/@old-DATE|btrfs subvolume snapshot TOP/@snapshots/3/snapshot TOP/@|umount TOP|" \
    "$(snapshot_helper_calls)"
  has_line "snapshot helper: restore asks for a reboot" "$out" "Done. Reboot now: the system then starts from the copy of snapshot 3."
  check "snapshot helper: temporary folder removed" 0 "$(find "$TMP/snap-helper/tmp" -mindepth 1 | wc -l)"
  out=$(run_snapshot_helper restore 9 <<<y)
  check "snapshot helper: unknown snapshot changes nothing" "1 mount -o subvolid=5 UUID=abc-123 TOP|test -d TOP/@snapshots/9/snapshot|umount TOP|" "$? $(snapshot_helper_calls)"
  out=$(BTRFS_FAILS=1 run_snapshot_helper restore 3 <<<y)
  has_line "snapshot helper: failed copy moves @ back" "$(snapshot_helper_calls | tr '|' '\n')" "mv -T TOP/@old-DATE TOP/@"
  out=$(run_snapshot_helper restore abc </dev/null)
  check "snapshot helper: restore needs a number" "1 " "$? $(snapshot_helper_calls)"

  out=$(
    HOME="$TMP/snap-home" SCRIPT_DIR=$ROOT
    . "$ROOT/lib/common.sh"; . "$ROOT/steps/05-apps.sh"; . "$ROOT/steps/08-snapshots.sh"
    install_if_changed() { cat >"$TMP/snap-installed"; }
    install_snapshot_command
  )
  check "snapshots: command installed unchanged" 0 "$(cmp "$ROOT/bin/scintilla-snapshot" "$TMP/snap-installed"; echo $?)"
}

# ── Schritt 10: Leistungsmodus scintilla-power ───────────────────────────────

# Legt Attrappen und einen Wurzelordner mit /sys und /proc für scintilla-power an.
power_root() {
  local dir="$TMP/power" bin="$TMP/power/bin" sys="$TMP/power/sys" cpu pci
  rm -rf "$dir"
  for cpu in 0 1; do
    mkdir -p "$sys/sys/devices/system/cpu/cpu$cpu/cpufreq"
    echo balance_performance >"$sys/sys/devices/system/cpu/cpu$cpu/cpufreq/energy_performance_preference"
  done
  # 01:00.0 und 01:00.1 gehören zur Nvidia-Karte, 00:02.0 ist die Intel-Grafik.
  for pci in 0000:00:02.0=0x8086=0x030000 0000:01:00.0=0x10de=0x030000 0000:01:00.1=0x10de=0x040300; do
    IFS='=' read -r cpu vendor class <<<"$pci"
    mkdir -p "$sys/sys/bus/pci/devices/$cpu/power"
    echo "$vendor" >"$sys/sys/bus/pci/devices/$cpu/vendor"
    echo "$class" >"$sys/sys/bus/pci/devices/$cpu/class"
    echo auto >"$sys/sys/bus/pci/devices/$cpu/power/control"
    echo suspended >"$sys/sys/bus/pci/devices/$cpu/power/runtime_status"
  done
  mkdir -p "$sys/sys/kernel/mm/transparent_hugepage" "$sys/sys/kernel/sched_ext/root" "$sys/proc/sys/kernel" "$sys/proc/sys/vm" "$sys/etc/default" "$sys/run"
  echo '[always] madvise never' >"$sys/sys/kernel/mm/transparent_hugepage/enabled"
  echo lavd_1.1.5 >"$sys/sys/kernel/sched_ext/root/ops"
  echo 1 >"$sys/proc/sys/kernel/split_lock_mitigate"
  echo 1048576 >"$sys/proc/sys/vm/max_map_count"
  echo 60 >"$sys/proc/sys/vm/swappiness"
  printf 'SCX_SCHEDULER=scx_lavd\n# SCX_FLAGS=x\n' >"$sys/etc/default/scx"
  echo balanced >"$dir/profile"
  stub "$bin" id <<<$'#!/bin/sh\necho "${POWER_UID:-0}"'
  stub "$bin" sleep <<<$'#!/bin/sh\n:'
  stub "$bin" powerprofilesctl <<<"#!/bin/sh"$'\n'"case \$1 in get) cat \"$dir/profile\" ;; set) echo \"powerprofilesctl \$*\" >>\"$dir/calls\"; echo \"\$2\" >\"$dir/profile\" ;; esac"
  stub "$bin" systemctl <<<"#!/bin/sh"$'\n'"echo \"systemctl \$*\" >>\"$dir/calls\""
  # Die echte Unit hält das Profil "performance", die Attrappe setzt es gleich.
  stub "$bin" systemd-run <<<"#!/bin/sh"$'\n'"echo \"systemd-run \$*\" >>\"$dir/calls\""$'\n'"echo performance >\"$dir/profile\""
  stub "$bin" efibootmgr <<<"#!/bin/sh"$'\n'"if [ \$# -gt 0 ]; then echo \"efibootmgr \$*\" >>\"$dir/calls\"; exit 0; fi"$'\n'"cat \"$dir/efi\""
  printf 'BootCurrent: 0004\nBootOrder: 0004,0003,0000\nBoot0003* Arch Linux\tHD(1,GPT)/\\EFI\\Linux\\arch-linux.efi\nBoot001A* Windows Boot Manager\tHD(1,GPT)/\\EFI\\Microsoft\\Boot\\bootmgfw.efi\nBoot0004* GRUB\tHD(1,GPT)/\\EFI\\GRUB\\grubx64.efi\n' >"$dir/efi"
  sed "s|^readonly SYSROOT=.*|readonly SYSROOT=$sys|; s|^readonly SAFE_PATH=.*|readonly SAFE_PATH=$bin:/usr/bin|" "$ROOT/bin/scintilla-power" >"$dir/scintilla-power"
  grep -q "^readonly SYSROOT=$sys\$" "$dir/scintilla-power" && grep -q "^readonly SAFE_PATH=$bin:" "$dir/scintilla-power" ||
    { echo "FAILED  power: could not prepare the helper copy"; failed=1; return 1; }
}

# Startet die vorbereitete Kopie von scintilla-power.
run_power() { "$BASH" "$TMP/power/scintilla-power" "$@" 2>&1; }

# Gibt die veränderlichen Werte des Wurzelordners in einer Zeile aus.
power_values() {
  local sys="$TMP/power/sys"
  printf '%s|' "$(<"$sys/proc/sys/kernel/split_lock_mitigate")" "$(<"$sys/proc/sys/vm/max_map_count")" "$(<"$sys/proc/sys/vm/swappiness")" \
    "$(<"$sys/sys/kernel/mm/transparent_hugepage/enabled")" "$(<"$sys/sys/bus/pci/devices/0000:01:00.0/power/control")" \
    "$(<"$sys/sys/bus/pci/devices/0000:01:00.1/power/control")" "$(<"$sys/sys/bus/pci/devices/0000:00:02.0/power/control")" \
    "$(<"$sys/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference")" "$(<"$sys/sys/devices/system/cpu/cpu1/cpufreq/energy_performance_preference")"
}

# Testet scintilla-power: Status, Moduswechsel, Sichern und Wiederherstellen, Neustart nach Windows, falsche Argumente.
test_power() {
  local dir="$TMP/power" sys="$TMP/power/sys" out dropin
  dropin="$sys/run/systemd/system/scx.service.d/scintilla-power.conf"
  power_root || return
  check "power: status" "mode=balanced|gaming=no|ppd=balanced|epp=balance_performance|scx=lavd_1.1.5|scx_flags=|nvidia_pm=auto|nvidia_status=suspended|" \
    "$(run_power status | tr '\n' '|')"
  check "power: status needs no root" "mode=balanced" "$(POWER_UID=1000 run_power status | head -n 1)"

  out=$(run_power set power-saver)
  check "power: power-saver" "0 [Info]  Mode: power-saver|power|power|powerprofilesctl set power-saver|" \
    "$? $out|$(power_values | cut -d'|' -f8,9)|$(tr '\n' '|' <"$dir/calls")"
  check "power: plain modes save nothing" 1 "$([[ -e "$sys/run/scintilla-power" ]]; echo $?)"

  # Der Kernel zeigt THP als Liste mit Klammern; die Attrappe behält, was geschrieben wurde.
  : >"$dir/calls"
  out=$(run_power set gaming)
  check "power: gaming exits cleanly" "0 [Info]  Mode: gaming" "$? $out"
  check "power: gaming values" "0|2147483642|10|madvise|on|on|auto|performance|performance|" "$(power_values)"
  check "power: gaming saves the old values" "1|1048576|60|always|auto|auto|" \
    "$(cd "$sys/run/scintilla-power" && cat sysctl.kernel.split_lock_mitigate sysctl.vm.max_map_count sysctl.vm.swappiness thp pci.0000:01:00.0 pci.0000:01:00.1 | tr '\n' '|')"
  check "power: Intel GPU is not saved" 1 "$([[ -e "$sys/run/scintilla-power/pci.0000:00:02.0" ]]; echo $?)"
  has_line "power: scheduler drop-in" "$(<"$dropin")" "Environment=SCX_FLAGS_OVERRIDE=--performance"
  check "power: gaming calls" \
    "systemctl daemon-reload|systemctl is-active --quiet scx.service|systemctl restart scx.service|systemctl stop scintilla-power-gaming.service|powerprofilesctl set balanced|systemd-run --quiet --collect --unit=scintilla-power-gaming.service --description=Scintilla gaming mode: hold the performance profile powerprofilesctl launch -p performance -r Scintilla gaming mode -i scintilla-power sleep infinity|" \
    "$(tr '\n' '|' <"$dir/calls")"
  check "power: gaming status" "mode=gaming|gaming=yes|ppd=performance|epp=performance|scx=lavd_1.1.5|scx_flags=--performance|nvidia_pm=on|" \
    "$(run_power status | head -n 7 | tr '\n' '|')"

  # Zweiter Aufruf: Die gesicherten alten Werte bleiben, der Scheduler startet nicht noch einmal neu.
  : >"$dir/calls"
  run_power set gaming >/dev/null
  check "power: second gaming run keeps the saved values" "1|60|always|auto|" \
    "$(cd "$sys/run/scintilla-power" && cat sysctl.kernel.split_lock_mitigate sysctl.vm.swappiness thp pci.0000:01:00.0 | tr '\n' '|')"
  check "power: second gaming run does not restart the scheduler" "" "$(grep scx.service "$dir/calls")"

  : >"$dir/calls"
  out=$(run_power set balanced)
  check "power: leaving gaming restores the values" "0 1|1048576|60|always|auto|auto|auto|balance_performance|balance_performance|" "$? $(power_values)"
  check "power: leaving gaming removes drop-in and state" "" "$(ls "$dropin" "$sys/run/scintilla-power" 2>/dev/null)"
  check "power: leaving gaming calls" \
    "systemctl daemon-reload|systemctl is-active --quiet scx.service|systemctl restart scx.service|systemctl stop scintilla-power-gaming.service|powerprofilesctl set balanced|" \
    "$(tr '\n' '|' <"$dir/calls")"
  check "power: status after gaming" "mode=balanced|gaming=no|" "$(run_power status | head -n 2 | tr '\n' '|')"

  : >"$dir/calls"
  out=$(run_power reboot-windows)
  check "power: reboot-windows finds the entry by label" "0 efibootmgr --bootnext 001A|systemctl reboot|" "$? $(tr '\n' '|' <"$dir/calls")"
  has_line "power: reboot-windows says what happens" "$out" "[Info]  Next boot: Windows Boot Manager (Boot001A), once. Rebooting."
  : >"$dir/calls"
  sed -i '/Windows Boot Manager/d' "$dir/efi"
  out=$(run_power reboot-windows)
  check "power: no Windows entry, no reboot" "1 [Error] No boot entry 'Windows Boot Manager' found. Not rebooting.|" "$? $out|$(<"$dir/calls")"

  out=$(POWER_UID=1000 run_power set gaming)
  check "power: set needs root" "1 [Error] This needs root. Run: pkexec /usr/local/bin/scintilla-power set gaming" "$? $out"
  out=$(POWER_UID=1000 run_power reboot-windows)
  check "power: reboot-windows needs root" 1 "$?"
  for out in "" "set" "set turbo" "set gaming extra" "set balanced;reboot" "status x" "reboot-windows now" "--help"; do
    # shellcheck disable=SC2086
    run_power $out >/dev/null
    check "power: rejects '$out'" 1 "$?"
  done
  check "power: wrong arguments change nothing" "" "$(<"$dir/calls")"

  out=$(
    SCRIPT_DIR=$ROOT
    . "$ROOT/lib/common.sh"; . "$ROOT/steps/05-apps.sh"
    install_if_changed() { echo "$1 $2"; cat >"$TMP/apps-${1##*/}"; }
    install_power_helper
  )
  check "power: helper and polkit action installed" \
    "/usr/local/bin/scintilla-power 755|/usr/share/polkit-1/actions/org.scintilla.power.policy 644|" "$(tr '\n' '|' <<<"$out")"
  check "power: helper installed unchanged" 0 "$(cmp -s "$ROOT/bin/scintilla-power" "$TMP/apps-scintilla-power"; echo $?)"
  has_line "power: polkit action points at the helper" "$(<"$TMP/apps-org.scintilla.power.policy")" \
    '    <annotate key="org.freedesktop.policykit.exec.path">/usr/local/bin/scintilla-power</annotate>'
  has_line "power: active local user needs no password" "$(<"$TMP/apps-org.scintilla.power.policy")" "      <allow_active>yes</allow_active>"
}

# ── Schritt 11: Anmeldebildschirm ("theme") ──────────────────────────────────

# Testet die globalen Kopien von Farbschema und Mauszeiger für den Anmeldebildschirm und deren Entfernen.
test_login_screen() {
  local bin="$TMP/ls-bin" store="$TMP/ls-store" log="$TMP/ls-calls.log" home="$TMP/ls-home" root="$TMP/ls-root" out
  # shellcheck disable=SC2016  # die Variablen sollen erst beim eval ausgewertet werden
  local load='HOME=$home SCRIPT_DIR=$ROOT PATH="$bin:$PATH"; . "$ROOT/lib/common.sh"; . "$ROOT/steps/07-theme.sh"'
  mkdir -p "$home"
  theme_stubs "$bin" "$store" "$log"

  out=$(eval "$load"; shopt -s lastpipe; sudo() { "$@"; }; install_login_theme_files "$root"; echo "changed=$LOGIN_THEME_CHANGED"
    LOGIN_THEME_CHANGED=0; install_login_theme_files "$root"; echo "changed=$LOGIN_THEME_CHANGED")
  check "login screen: hint only after a change" "changed=1|changed=0|" "$(grep '^changed=' <<<"$out" | tr '\n' '|')"
  check "login screen: color scheme and cursor copied" "1|yes" \
    "$(grep -cx 'Name=Scintilla' "$root/usr/share/color-schemes/Scintilla.colors")|$([[ -f "$root/usr/share/icons/Scintilla/index.theme" ]] && echo yes || echo no)"
  check "login screen: second run changes nothing" 2 "$(grep -c '^\[Installed\].*(login screen)' <<<"$out")"
  out=$(eval "$load"; sudo() { "$@"; }; remove_login_theme_files "$root"; remove_login_theme_files "$root")
  check "login screen: reset removes both once" "2|no|no" \
    "$(grep -c '^\[Applied\]    Removed' <<<"$out")|$([[ -e "$root/usr/share/color-schemes/Scintilla.colors" ]] && echo yes || echo no)|$([[ -e "$root/usr/share/icons/Scintilla" ]] && echo yes || echo no)"
}

# ── Schritt 12: Proton-GE (scintilla-proton, Bereich "gaming") ───────────────

# Legt Attrappen für curl, sha512sum, tar und pgrep an; die Datei net-off schaltet das Netz ab, hash die Prüfsumme.
proton_stubs() {
  local dir="$TMP/proton" url=https://github.com/GloriousEggroll/proton-ge-custom/releases/download/GE-Proton11-17
  rm -rf "$dir"
  mkdir -p "$dir/home"
  printf '%s' "$(printf 'a%.0s' {1..128})" >"$dir/hash"
  cat >"$dir/release.json" <<EOF
{"tag_name": "GE-Proton11-17", "assets": [
  {"browser_download_url": "$url/GE-Proton11-17-x86_64.sha512sum"},
  {"browser_download_url": "$url/GE-Proton11-17-x86_64.tar.gz"}]}
EOF
  stub "$dir/bin" curl <<EOF
#!/bin/sh
[ ! -e "$dir/net-off" ] || exit 6
out='' url=''
while [ \$# -gt 0 ]; do
  case \$1 in -o) out=\$2; shift 2 ;; -H | --max-time | --connect-timeout | --retry) shift 2 ;; -*) shift ;; *) url=\$1; shift ;; esac
done
echo "curl \$url" >>"$dir/calls"
case \$url in
  *api.github.com*) cat "$dir/release.json" ;;
  *.sha512sum) printf '%s  %s\n' "\$(printf '%0128d' 0 | tr 0 a)" "\${url##*/}" >"\$out" ;;
  *) echo tarball >"\$out" ;;
esac
EOF
  stub "$dir/bin" sha512sum <<<"#!/bin/sh"$'\n'"printf '%s  %s\n' \"\$(cat \"$dir/hash\")\" \"\$1\""
  stub "$dir/bin" tar <<<$'#!/bin/sh\nname=$(basename "$2" .tar.gz)\nmkdir -p "$4/$name"\ntouch "$4/$name/compatibilitytool.vdf"'
  stub "$dir/bin" pgrep <<<$'#!/bin/sh\nexit 1'
}

# Startet scintilla-proton mit den Attrappen.
run_proton() { HOME="$TMP/proton/home" PATH="$TMP/proton/bin:$PATH" bash "$ROOT/bin/scintilla-proton" "$@" 2>&1; }

# Testet Status, Installieren, Aufräumen alter Versionen, falsche Prüfsumme, fehlendes Netz, Argumente und den Schritt in "gaming".
test_proton() {
  local compat="$TMP/proton/home/.local/share/Steam/compatibilitytools.d" out
  proton_stubs
  check "proton: status" "installed=|latest=GE-Proton11-17|steam_running=no" "$(run_proton status | paste -sd '|')"
  touch "$TMP/proton/net-off"
  check "proton: status without network" "installed=|latest=|steam_running=no" "$(run_proton status | paste -sd '|')"
  out=$(run_proton install)
  check "proton: install without network fails" "1|no" "$?|$([[ -d "$compat" ]] && echo yes || echo no)"
  rm "$TMP/proton/net-off"

  mkdir -p "$compat/GE-Proton9-27" "$compat/GE-Proton10-25" "$compat/my-proton"
  out=$(run_proton install)
  check "proton: install keeps the newest two, foreign tools stay" "0|GE-Proton10-25,GE-Proton11-17-x86_64|my-proton" \
    "$?|$(run_proton status | sed -n 's/^installed=//p')|$(ls "$compat" | grep -v GE-Proton)"
  has_line "proton: restart hint" "$out" 'Restart Steam, then choose "GE-Proton11-17" in a game'\''s Properties > Compatibility.'
  check "proton: no temporary folder left" 0 "$(find "$compat" -maxdepth 1 -name '.scintilla-proton.*' | wc -l)"
  out=$(run_proton install)
  has_line "proton: second install changes nothing" "$out" "GE-Proton11-17 is already installed."

  rm -rf "$compat/GE-Proton11-17-x86_64"
  echo bad >"$TMP/proton/hash"
  out=$(run_proton install)
  check "proton: checksum mismatch aborts and cleans up" "1|no|0" \
    "$?|$([[ -e "$compat/GE-Proton11-17-x86_64" ]] && echo yes || echo no)|$(find "$compat" -maxdepth 1 -name '.scintilla-proton.*' | wc -l)"
  has_line "proton: checksum message" "$out" "[Error] Checksum mismatch for GE-Proton11-17-x86_64.tar.gz. The download was deleted, nothing was installed."

  check "proton: wrong arguments fail" "1|1|1" "$(run_proton >/dev/null; echo $?)|$(run_proton status x >/dev/null; echo $?)|$(run_proton remove >/dev/null; echo $?)"

  out=$(
    HOME="$TMP/proton/home" SCRIPT_DIR=$ROOT PATH="$TMP/proton/bin:$PATH"
    . "$ROOT/lib/common.sh"; . "$ROOT/steps/05-apps.sh"; . "$ROOT/steps/06-gaming.sh"
    install_if_changed() { cat >/dev/null; }
    install_proton_ge
  )
  has_line "gaming: existing GE-Proton is kept" "$out" "[Installed]  GE-Proton (GE-Proton10-25)"
  rm -rf "$compat"
  touch "$TMP/proton/net-off"
  out=$(
    HOME="$TMP/proton/home" SCRIPT_DIR=$ROOT PATH="$TMP/proton/bin:$PATH"
    . "$ROOT/lib/common.sh"; . "$ROOT/steps/05-apps.sh"; . "$ROOT/steps/06-gaming.sh"
    install_if_changed() { cat >/dev/null; }
    install_proton_ge 2>&1
  )
  has_line "gaming: no network is only a hint" "$out" "[Info]       GE-Proton was not installed (no network?). Try again later: scintilla-proton install"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

test_marked_block
test_claude_notes
test_output
test_system
test_debloat
test_nvidia_launcher
test_updates
test_doctor
test_scintilla_apps
test_orbit
test_theme
test_snapshots
test_login_screen
test_proton
test_power
exit "$failed"
