# Scintilla OS, Schritt 10: Schnappschüsse von / mit Snapper, snap-pac und grub-btrfs (Bereich "snapshots").
# Zurückspielen: scintilla-snapshot restore <Nummer>, oder im GRUB-Menü unter "Arch Linux snapshots" einen Schnappschuss starten.
# Entfernen: sudo systemctl disable --now snapper-timeline.timer snapper-cleanup.timer grub-btrfsd.service,
# sudo pacman -Rns snap-pac grub-btrfs, "grub-btrfs-overlayfs" aus HOOKS in /etc/mkinitcpio.conf nehmen, sudo mkinitcpio -P.

[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh snapshots" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

readonly SNAPSHOT_PACKAGES=(snapper snap-pac grub-btrfs inotify-tools)

readonly SNAPPER_CONFIG=root
readonly SNAPPER_CONFIG_FILE=/etc/snapper/configs/$SNAPPER_CONFIG
readonly SNAPSHOT_DIR=/.snapshots
readonly ROOT_SUBVOL=@
readonly SNAPSHOT_SUBVOL=@snapshots

# Zeitgesteuert bleibt einer pro Tag für 3 Tage, dazu die 10 neuesten rund um pacman (snap-pac) und install.sh.
# ALLOW_GROUPS und SYNC_ACL: Mitglieder von wheel lesen die Liste ohne sudo (scintilla-doctor).
readonly SNAPPER_SETTINGS=(
  TIMELINE_CREATE=yes TIMELINE_CLEANUP=yes
  TIMELINE_LIMIT_HOURLY=0 TIMELINE_LIMIT_DAILY=3 TIMELINE_LIMIT_WEEKLY=0
  TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_QUARTERLY=0 TIMELINE_LIMIT_YEARLY=0
  NUMBER_CLEANUP=yes NUMBER_LIMIT=10 NUMBER_LIMIT_IMPORTANT=5
  SYNC_ACL=yes ALLOW_GROUPS=wheel
)

# snapper-timeline.timer läuft von Haus aus stündlich; so legt er nur einen Schnappschuss pro Tag an.
readonly TIMELINE_TIMER_DROPIN=/etc/systemd/system/snapper-timeline.timer.d/scintilla.conf
readonly TIMELINE_TIMER_CONF='[Timer]
OnCalendar=
OnCalendar=daily
Persistent=true'

readonly SNAPSHOT_UNITS=(snapper-timeline.timer snapper-cleanup.timer grub-btrfsd.service)

# Ohne diesen Hook startet ein Schnappschuss aus dem GRUB-Menü nicht sauber, weil er nur lesbar ist.
readonly SNAPSHOT_HOOK=grub-btrfs-overlayfs

readonly SNAPSHOT_BASELINE="Scintilla baseline"
readonly SNAPSHOT_PRE_INSTALL="Before Scintilla install"
readonly SNAPSHOT_MIN_MINUTES=60

SNAPSHOT_LAYOUT_OK=0

# ── Hilfsfunktionen ──────────────────────────────────────────────────────────

# Gibt aus, welches btrfs-Subvolume an einem Einhängepunkt hängt (leer: nichts eingehängt).
mounted_subvol() { findmnt -no FSROOT -M "$1" 2>/dev/null || true; }

# Wahr, wenn Snapper für / eingerichtet ist und das System normal aus @ läuft (Wurzelordner nur für Tests).
snapshots_ready() {
  command -v snapper >/dev/null || return 1
  [[ "$(mounted_subvol /)" == "/$ROOT_SUBVOL" && "$(mounted_subvol "$SNAPSHOT_DIR")" == "/$SNAPSHOT_SUBVOL" ]] || return 1
  sudo test -f "${1:-}$SNAPPER_CONFIG_FILE"
}

# Gibt die fstab-Zeile für /.snapshots aus: Optionen wie bei /, aber mit dem Subvolume @snapshots (fstab, UUID).
snapshot_fstab_line() {
  awk -v uuid="$2" -v dir="$SNAPSHOT_DIR" -v vol="/$SNAPSHOT_SUBVOL" '
    $1 !~ /^#/ && $2 == "/" && $3 == "btrfs" {
      n = split($4, opts, ",")
      out = ""
      for (i = 1; i <= n; i++) if (opts[i] !~ /^subvol(id)?=/) out = out opts[i] ","
      out = out "subvol=" vol
      if (out !~ /compress/) out = out ",compress=zstd:1"
      printf "UUID=%s\t%s\tbtrfs\t%s\t0 0\n", uuid, dir, out
      exit
    }' "$1"
}

# ── Schritt 10: Pakete installieren ──────────────────────────────────────────

# Installiert Snapper, snap-pac und grub-btrfs.
install_snapshot_packages() { install_packages "${SNAPSHOT_PACKAGES[@]}"; }

# ── Schritt 10.1: Snapper-Konfiguration und Subvolume @snapshots ─────────────

# Legt @snapshots auf der obersten Ebene des Dateisystems an, falls es fehlt (Gerät).
create_snapshot_subvolume() {
  # Jeder Befehl mit "|| exit 1": Vor "|| die" schaltet bash das Abbrechen bei Fehlern in der Klammer ab.
  (
    top=$(mktemp -d) || exit 1
    # rmdir statt rm -r: Bleibt die oberste Ebene eingehängt, darf hier nichts gelöscht werden.
    trap 'if mountpoint -q "$top"; then sudo umount "$top"; fi; rmdir "$top"' EXIT
    sudo mount -o subvolid=5 "$1" "$top" || exit 1
    if ! sudo test -d "$top/$SNAPSHOT_SUBVOL"; then
      sudo btrfs subvolume create "$top/$SNAPSHOT_SUBVOL" || exit 1
    fi
  ) || die "Could not create the subvolume $SNAPSHOT_SUBVOL on $1."
}

# Trägt /.snapshots in die fstab ein, falls der Eintrag fehlt (fstab).
add_snapshot_fstab_entry() {
  local fstab=$1 uuid line
  if awk -v dir="$SNAPSHOT_DIR" '$1 !~ /^#/ && $2 == dir {f=1} END {exit !f}' "$fstab"; then
    return
  fi
  uuid=$(findmnt -no UUID /) || die "Cannot find the UUID of the root filesystem."
  line=$(snapshot_fstab_line "$fstab" "$uuid")
  [[ -n "$uuid" && -n "$line" ]] || die "No btrfs entry for / in $fstab. Add the entry for $SNAPSHOT_DIR by hand."
  # Fehlt der Datei der letzte Zeilenumbruch, würde die neue Zeile an der alten kleben.
  if [[ -n "$(tail -c 1 "$fstab")" ]]; then line=$'\n'$line; fi
  printf '%s\n' "$line" | sudo tee -a "$fstab" >/dev/null || die "Could not write $fstab."
}

# Richtet Snapper für / ein und hängt @snapshots unter /.snapshots ein (Wurzelordner nur für Tests).
setup_snapshot_layout() {
  local root=${1:-} dir mounted device
  dir=$root$SNAPSHOT_DIR
  SNAPSHOT_LAYOUT_OK=0
  mounted=$(mounted_subvol "$SNAPSHOT_DIR")
  if [[ -n "$mounted" && "$mounted" != "/$SNAPSHOT_SUBVOL" ]]; then
    log "Skipping snapshots: $SNAPSHOT_DIR is mounted from '$mounted', expected /$SNAPSHOT_SUBVOL. Nothing was changed."
    return
  fi

  if sudo test -f "$root$SNAPPER_CONFIG_FILE"; then
    installed "Snapper config '$SNAPPER_CONFIG'"
  elif [[ -e "$dir" ]]; then
    log "Skipping snapshots: $SNAPSHOT_DIR exists, but snapper has no config '$SNAPPER_CONFIG'. Nothing was changed, check it by hand."
    return
  else
    sudo snapper -c "$SNAPPER_CONFIG" create-config / || die "snapper could not create the config '$SNAPPER_CONFIG' for /."
    applied "Snapper config '$SNAPPER_CONFIG' created"
  fi

  if [[ -n "$mounted" ]]; then
    installed "$SNAPSHOT_DIR" "subvolume $SNAPSHOT_SUBVOL"
  else
    # rmdir statt "btrfs subvolume delete": entfernt das von snapper angelegte Subvolume nur, wenn es leer ist.
    if [[ -e "$dir" ]] && ! sudo rmdir "$dir" 2>/dev/null; then
      log "Skipping snapshots: $SNAPSHOT_DIR is not empty (existing snapshots?). Nothing was deleted, move them to $SNAPSHOT_SUBVOL by hand."
      return
    fi
    device=$(findmnt -no SOURCE /) || die "Cannot find the device of the root filesystem."
    device=${device%%\[*}
    [[ -n "$device" ]] || die "Cannot find the device of the root filesystem."
    create_snapshot_subvolume "$device"
    sudo mkdir "$dir" || die "Could not create $SNAPSHOT_DIR."
    add_snapshot_fstab_entry "$root/etc/fstab"
    sudo mount "$SNAPSHOT_DIR" || die "Could not mount $SNAPSHOT_DIR. Check its line in /etc/fstab."
    [[ "$(mounted_subvol "$SNAPSHOT_DIR")" == "/$SNAPSHOT_SUBVOL" ]] \
      || die "$SNAPSHOT_DIR is not mounted from /$SNAPSHOT_SUBVOL. Check its line in /etc/fstab."
    applied "Subvolume $SNAPSHOT_SUBVOL mounted at $SNAPSHOT_DIR"
  fi

  if [[ "$(stat -c %a "$dir")" != 750 ]]; then
    sudo chmod 750 "$dir" || die "Could not set the permissions of $SNAPSHOT_DIR."
    applied "Permissions of $SNAPSHOT_DIR: 750"
  fi
  SNAPSHOT_LAYOUT_OK=1
}

# ── Schritt 10.2: Snapper einstellen ─────────────────────────────────────────

# Setzt die Snapper-Einstellungen, die von SNAPPER_SETTINGS abweichen (Wurzelordner nur für Tests).
configure_snapper() {
  local current setting changed=()
  current=$(sudo cat "${1:-}$SNAPPER_CONFIG_FILE") || die "Cannot read $SNAPPER_CONFIG_FILE."
  for setting in "${SNAPPER_SETTINGS[@]}"; do
    grep -qxF -- "${setting%%=*}=\"${setting#*=}\"" <<<"$current" || changed+=("$setting")
  done
  if ((${#changed[@]} == 0)); then
    installed "Snapper settings"
    return
  fi
  sudo snapper -c "$SNAPPER_CONFIG" set-config "${changed[@]}" || die "snapper could not set: ${changed[*]}"
  applied "Snapper settings: ${changed[*]}"
}

# ── Schritt 10.3: Schnappschüsse startbar machen ─────────────────────────────

# Hängt den Hook grub-btrfs-overlayfs an die HOOKS an und baut das initramfs neu.
add_overlay_hook() {
  local conf=${1:-/etc/mkinitcpio.conf}
  if grep -qE "^HOOKS=.*[( ]$SNAPSHOT_HOOK[ )]" "$conf"; then
    installed "mkinitcpio: $SNAPSHOT_HOOK hook"
    return
  fi
  grep -q '^HOOKS=(.*)' "$conf" || die "No line HOOKS=(...) in $conf. Add the hook $SNAPSHOT_HOOK by hand."
  sudo sed -i -E "/^HOOKS=\(/ s/ *\)/ $SNAPSHOT_HOOK)/" "$conf" || die "Could not change $conf."
  sudo mkinitcpio -P || die "mkinitcpio failed. Fix the error above, then run: sudo mkinitcpio -P"
  SYSTEM_REBOOT_NEEDED=1
  applied "mkinitcpio: $SNAPSHOT_HOOK hook added, initramfs rebuilt"
}

# Stellt den Zeitplan auf täglich und aktiviert die Timer und den Dienst für das GRUB-Menü.
enable_snapshot_units() {
  local unit before=$COUNT_INSTALLING
  install_if_changed "$TIMELINE_TIMER_DROPIN" 644 "Daily snapshot schedule" <<<"$TIMELINE_TIMER_CONF"
  if ((COUNT_INSTALLING != before)); then
    sudo systemctl daemon-reload || die "systemctl daemon-reload failed."
  fi
  for unit in "${SNAPSHOT_UNITS[@]}"; do enable_unit "$unit" --now; done
}

# Merkt vor, dass grub.cfg neu erzeugt wird, solange das Untermenü mit den Schnappschüssen fehlt (grub.cfg nur für Tests).
request_snapshot_menu() {
  local cfg=${1:-$GRUB_CFG}
  [[ -f "$cfg" ]] || return 0
  # sudo: grub.cfg darf nur root lesen.
  sudo grep -q grub-btrfs "$cfg" || GRUB_CHANGED=1
}

# ── Schritt 10.4: Schnappschüsse anlegen ─────────────────────────────────────

# Legt den ersten Schnappschuss an, falls es noch keinen mit dieser Beschreibung gibt.
create_baseline_snapshot() {
  local list
  list=$(sudo snapper -c "$SNAPPER_CONFIG" --csvout list --columns description) || die "snapper could not list the snapshots."
  if grep -qF -- "$SNAPSHOT_BASELINE" <<<"$list"; then
    installed "Snapshot '$SNAPSHOT_BASELINE'"
    return
  fi
  sudo snapper -c "$SNAPPER_CONFIG" create --description "$SNAPSHOT_BASELINE" || die "snapper could not create the snapshot '$SNAPSHOT_BASELINE'."
  applied "Snapshot '$SNAPSHOT_BASELINE' created"
}

# Legt vor dem Lauf von install.sh einen Schnappschuss an, höchstens einen pro Stunde (Wurzelordner nur für Tests).
snapshot_before_install() {
  local list newest age
  snapshots_ready "${1:-}" || return 0
  list=$(sudo snapper -c "$SNAPPER_CONFIG" --csvout list --columns number,date) || {
    log "No snapshot before this run: snapper could not list the snapshots"
    return 0
  }
  newest=$(awk -F, 'NR > 1 && $1 > 0 { d = $2 } END { print d }' <<<"$list")
  if [[ -n "$newest" ]]; then
    age=$(($(date +%s) - $(date -d "$newest" +%s 2>/dev/null || echo 0)))
    if ((age < SNAPSHOT_MIN_MINUTES * 60)); then
      log "No snapshot before this run: the newest one is less than $SNAPSHOT_MIN_MINUTES minutes old"
      return 0
    fi
  fi
  if sudo snapper -c "$SNAPPER_CONFIG" create --type single --cleanup-algorithm number --description "$SNAPSHOT_PRE_INSTALL"; then
    log "Snapshot '$SNAPSHOT_PRE_INSTALL' created"
  else
    log "No snapshot before this run: snapper failed, continuing without one"
  fi
}

# ── Schritt 10.5: Befehl und App "Scintilla Snapshot" ────────────────────────

# Installiert den Befehl scintilla-snapshot und die App "Scintilla Snapshot".
install_snapshot_app() {
  install_if_changed "$SCINTILLA_BIN_DIR/scintilla-snapshot" 755 scintilla-snapshot <"$SCRIPT_DIR/bin/scintilla-snapshot"
  install_scintilla_launcher scintilla-snapshot "Scintilla Snapshot" "Take a snapshot of the system now" "--app create"
}

# ── Ablauf ───────────────────────────────────────────────────────────────────

# Richtet die Schnappschüsse ein; passt das Dateisystem nicht, überspringt er alles (Wurzelordner nur für Tests).
setup_snapshots() {
  local root=${1:-}
  if [[ "$(mounted_subvol /)" != "/$ROOT_SUBVOL" ]]; then
    log "Skipping snapshots: / is not the btrfs subvolume $ROOT_SUBVOL (other layout, or booted from a snapshot)"
    return
  fi
  install_snapshot_packages
  setup_snapshot_layout "$root"
  ((SNAPSHOT_LAYOUT_OK)) || return 0
  configure_snapper "$root"
  # Vor dem ersten Schnappschuss: Er enthält /boot und startet nur mit dem Hook im eigenen initramfs.
  add_overlay_hook "$root/etc/mkinitcpio.conf"
  enable_snapshot_units
  create_baseline_snapshot
  request_snapshot_menu "$root$GRUB_CFG"
}
