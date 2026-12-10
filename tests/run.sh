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
  echo 0x038000 >"$pci/a/class"
  check "gpu: Intel display controller found" 0 "$(eval "$load"; has_intel_gpu "$pci"; echo $?)"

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
    "$sys"/{sys/class/drm/card2-eDP-1/device/device,boot/grub,etc/default,etc/pacman.d,var/log,home/.cache/paru/clone}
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
  has_line "doctor healthy: snapper" "$out" "[OK]    Snapshots    2, newest 0 days old"
  has_line "doctor healthy: updates without checkupdates" "$out" "[OK]    Updates      pacman: 0 pending (last sync 0h ago)"
  has_line "doctor healthy: nothing to clean" "$out" "[OK]    Clean        nothing to clean up"
  has_line "doctor healthy: result" "$out" "0 warnings · 0 failures"
}

# ── Schritt 7: Scintilla Install und App-Einträge ────────────────────────────

# Testet scintilla-install (Pull-Frage, Start von install.sh) und die App-Einträge des Bereichs "apps".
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
    install_scintilla_launcher scintilla-doctor "Scintilla Doctor" "Check" --app
    install_scintilla_launcher scintilla-install "Scintilla Install" "Run"
    install_scintilla_launcher scintilla-install "Scintilla Install" "Run"
  )
  has_line "apps: repository path filled in" "$(<"$TMP/apps-scintilla-install")" "readonly REPO=\"$ROOT\""
  has_line "apps: doctor starts in Konsole" "$(<"$home/.local/share/applications/scintilla-doctor.desktop")" "Exec=konsole -e /usr/local/bin/scintilla-doctor --app"
  has_line "apps: install starts in Konsole" "$(<"$home/.local/share/applications/scintilla-install.desktop")" "Exec=konsole -e /usr/local/bin/scintilla-install"
  check "apps: icons copied" 0 "$(cmp "$ROOT/assets/icons/scintilla-doctor.svg" "$home/.local/share/icons/hicolor/scalable/apps/scintilla-doctor.svg"; echo $?)"
  has_line "apps: second run reports unchanged" "$out" "[Installed]  Scintilla Install app"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

test_marked_block
test_output
test_system
test_nvidia_launcher
test_updates
test_doctor
test_scintilla_apps
exit "$failed"
