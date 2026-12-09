# Scintilla OS, Schritt 10: Schnappschüsse mit Timeshift einrichten (Bereich "snapshots").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# So viele Schnappschüsse bleiben erhalten, ältere löscht das Helfer-Skript.
readonly SNAPSHOT_KEEP=3
# Mindestabstand zwischen zwei Schnappschüssen in Minuten.
readonly SNAPSHOT_MIN_MINUTES=60
# Timeshift-Konfiguration. Eine vorhandene wird nie überschrieben.
readonly TIMESHIFT_CONFIG=/etc/timeshift/timeshift.json
# Helfer-Skript (Vorlage im Repo) und apt-Hook, der es vor jedem dpkg-Lauf aufruft.
# Rückgängig: sudo rm /usr/local/sbin/scintilla-snapshot /etc/apt/apt.conf.d/80-scintilla-snapshot
readonly SNAPSHOT_HELPER_SRC="$SCRIPT_DIR/assets/scintilla-snapshot"
readonly SNAPSHOT_HELPER=/usr/local/sbin/scintilla-snapshot
readonly SNAPSHOT_APT_HOOK=/etc/apt/apt.conf.d/80-scintilla-snapshot
# App-Eintrag: macht sofort einen Schnappschuss (fragt im Terminal nach dem Passwort).
# Rückgängig: rm ~/.local/share/applications/scintilla-snapshot.desktop
#             ~/.local/share/icons/hicolor/scalable/apps/scintilla-snapshot.svg
readonly SNAPSHOT_LAUNCHER="$HOME/.local/share/applications/scintilla-snapshot.desktop"

# ── Schritt 10: Schnappschüsse einrichten ────────────────────────────────────

# Installiert Timeshift aus Ubuntus Paketquellen, wenn es fehlt.
install_timeshift() {
  if is_installed timeshift; then
    installed timeshift
    return
  fi
  installing timeshift
  sudo apt-get update
  sudo apt-get install -y timeshift
}

# Legt die Timeshift-Konfiguration an: rsync-Modus, Ablage auf der Root-Partition (/timeshift),
# keine Zeitpläne, ohne Einrichtungsassistent. /home und /root ausdrücklich ausgeschlossen: Sonst
# landen Steam-Spiele im Schnappschuss, und ein Wiederherstellen würde eigene Dateien zurücksetzen.
configure_timeshift() {
  if [[ -f "$TIMESHIFT_CONFIG" ]]; then
    log "Keeping existing $TIMESHIFT_CONFIG"
    return
  fi
  local uuid
  uuid=$(findmnt -no UUID /)
  [[ -n "$uuid" ]] || die "Cannot find the UUID of the root partition."
  install_if_changed "$TIMESHIFT_CONFIG" 644 "Timeshift config" <<EOF
{
  "backup_device_uuid" : "$uuid",
  "parent_device_uuid" : "",
  "do_first_run" : "false",
  "btrfs_mode" : "false",
  "include_btrfs_home_for_backup" : "false",
  "include_btrfs_home_for_restore" : "false",
  "stop_cron_emails" : "true",
  "schedule_monthly" : "false",
  "schedule_weekly" : "false",
  "schedule_daily" : "false",
  "schedule_hourly" : "false",
  "schedule_boot" : "false",
  "count_monthly" : "2",
  "count_weekly" : "3",
  "count_daily" : "5",
  "count_hourly" : "6",
  "count_boot" : "5",
  "date_format" : "%Y-%m-%d %H:%M:%S",
  "exclude" : ["/home/**", "/root/**"],
  "exclude-apps" : []
}
EOF
}

# Installiert das Helfer-Skript mit den Einstellungen von oben (aktualisiert es, wenn es abweicht).
install_snapshot_helper() {
  sed -e "s/@KEEP@/$SNAPSHOT_KEEP/" -e "s/@MIN_MINUTES@/$SNAPSHOT_MIN_MINUTES/" "$SNAPSHOT_HELPER_SRC" \
    | install_if_changed "$SNAPSHOT_HELPER" 755 scintilla-snapshot
}

# apt-Hook: vor jedem dpkg-Lauf ein Schnappschuss. Endet immer mit Erfolg, damit apt nie blockiert.
install_apt_snapshot_hook() {
  install_if_changed "$SNAPSHOT_APT_HOOK" 644 "apt snapshot hook" <<EOF
// Scintilla OS: Timeshift-Schnappschuss vor jedem dpkg-Lauf (siehe steps/08-snapshots.sh).
DPkg::Pre-Invoke { "if [ -x $SNAPSHOT_HELPER ]; then $SNAPSHOT_HELPER 'before apt' || true; fi"; };
EOF
}

# App-Eintrag "Scintilla Snapshot" mit eigenem Symbol aus assets/icons.
install_snapshot_launcher() {
  write_if_changed "$USER_ICON_DIR/scintilla-snapshot.svg" "Snapshot icon" <"$SCRIPT_DIR/assets/icons/scintilla-snapshot.svg"
  write_if_changed "$SNAPSHOT_LAUNCHER" "Scintilla Snapshot app" <<EOF
[Desktop Entry]
Type=Application
Name=Scintilla Snapshot
Comment=Create a Timeshift snapshot of the system now
Exec=ptyxis --new-window -- sudo $SNAPSHOT_HELPER --manual manual
TryExec=$SNAPSHOT_HELPER
Icon=scintilla-snapshot
Terminal=false
Categories=System;
EOF
}
