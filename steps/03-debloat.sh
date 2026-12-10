# Scintilla OS, Schritt 4: Entschlacken (Bereich "debloat").
# Wird von install.sh eingebunden (source) und nicht direkt gestartet.

# Direkt gestartet: abbrechen, weil Hilfsfunktionen und set -euo pipefail aus install.sh fehlen.
[[ "${BASH_SOURCE[0]}" != "$0" ]] || { echo "This file is sourced by install.sh. Run: bash install.sh" >&2; exit 1; }

# ── Einstellungen ────────────────────────────────────────────────────────────

# Pakete, die Scintilla OS entfernt. Rückgängig: sudo apt install <paket>
readonly BLOAT_PACKAGES=(
  ubuntu-report ubuntu-insights apport apport-gtk whoopsie kdump-tools # Telemetrie und Fehlerberichte
  ubuntu-pro-client                                    # Werbung für Ubuntu Pro
  yelp gnome-clocks gnome-characters gnome-font-viewer # kleine Apps
  ubuntu-docs gnome-user-docs-de sysprof               # Handbücher, Entwickler-Profiler
  cloud-init sysstat                                   # Dienste ohne Nutzen auf dem Desktop
  rygel                                                # Medienfreigabe im Netzwerk (DLNA)
  # Eingabemethoden für Chinesisch, die der Installer mitbringt
  ibus-table ibus-table-cangjie-big ibus-table-cangjie3 ibus-table-cangjie5
  libchewing3 libchewing3-data libpinyin15 libpinyin-data
  libm17n-0 m17n-db libotf1 libmarisa1 libopencc1.1 libopencc-data
  # Software für virtuelle Maschinen (QEMU)
  ubuntu-virt ubuntu-helper-virt-hwe qemu-system-x86 qemu-system-common qemu-system-data
  qemu-system-gui qemu-system-modules-opengl qemu-system-modules-spice qemu-block-extra qemu-utils
  # Drucken und Geräte im Netzwerk finden
  cups avahi-daemon hplip hplip-data printer-driver-foo2zjs printer-driver-foo2zjs-common
  # Reste des Druckens: Werkzeuge, Filter, Treiber und Druckereinrichtung. libcups2 bleibt (GTK braucht es),
  # ebenso die PPD-Sammlungen, an denen das Ubuntu-Metapaket hängt (der Trockentest unten hält sie ohnehin).
  bluez-cups cups-bsd cups-client cups-common cups-filters cups-filters-core-drivers cups-ipp-utils
  cups-pk-helper cups-ppdc legacy-printer-app python3-cups python3-cupshelpers
  system-config-printer-common system-config-printer-udev printer-driver-brlaser printer-driver-c2esp
  printer-driver-m2300w printer-driver-min12xxw printer-driver-ptouch printer-driver-pxljr
  printer-driver-sag-gdi printer-driver-splix
  orca speech-dispatcher                               # Bildschirmleser und Sprachausgabe
)
# Snaps, die Scintilla OS entfernt. Rückgängig: sudo snap install <snap>
# Firefox bleibt, solange er der Standardbrowser ist (siehe Schritt 4).
# snap-store ist das App-Zentrum; Apps kommen über apt und snap im Terminal, .deb-Dateien
# mit "sudo apt install ./datei.deb".
readonly BLOAT_SNAPS=(hwctl firefox snap-store)
# Dienste und Timer, die nur abgeschaltet werden, weil ihr Paket an anderem hängt.
# Rückgängig: sudo systemctl enable --now <dienst>
readonly BLOAT_SERVICES=(cups-browsed sssd openvpn ModemManager motd-news.timer)
# Benutzerdienste, die gesperrt werden, weil ihr Paket am Ubuntu-Metapaket hängt.
# spice-vdagent hilft nur innerhalb einer VM. Rückgängig: systemctl --user unmask <dienst>
readonly BLOAT_USER_SERVICES=(spice-vdagent.service)
# Programme, die beim Anmelden nicht mehr starten. Rückgängig: rm ~/.config/autostart/<name>.desktop
readonly BLOAT_AUTOSTART=(
  spice-vdagent                 # siehe oben
  ubuntu-advantage-notification # Werbung für Ubuntu Pro (Teil von update-notifier, das bleibt)
)
# Apps, die nur aus dem App-Menü verschwinden, weil ihr Paket am Ubuntu-Metapaket hängt.
# Die Hilfe (F1 in Apps) funktioniert weiter. Rückgängig: rm ~/.local/share/applications/<id>.desktop
readonly BLOAT_HIDDEN_APPS=(
  "org.gnome.Yelp|yelp %u" # Hilfe
)

# ── Schritt 4: Entschlacken ──────────────────────────────────────────────────

remove_bloat() {
  local pkg metas removable=()
  for pkg in "${BLOAT_PACKAGES[@]}"; do
    is_installed "$pkg" || continue
    # Trockentest: Würde apt dabei ein Ubuntu-Metapaket mitnehmen, bleibt das Paket.
    # Ohne Metapaket würden spätere Aufräumläufe (autoremove) große Teile des Desktops löschen.
    metas=$(apt-get -s purge "$pkg" 2>/dev/null \
      | awk '$1 == "Purg" || $1 == "Remv" {print $2}' \
      | grep -E '^ubuntu-(desktop|minimal|standard)' || true)
    if [[ -n "$metas" ]]; then
      log "Keeping $pkg: removing it would also remove ${metas//$'\n'/ }"
    else
      removable+=("$pkg")
    fi
  done

  if ((${#removable[@]} == 0)); then
    log "No bloat packages to remove"
  else
    log "Removing bloat packages: ${removable[*]}"
    sudo apt-get purge -y "${removable[@]}"
  fi
  # Verwaiste Abhängigkeiten der entfernten Pakete löschen. Sicher, weil die Metapakete oben geschützt bleiben.
  sudo apt-get autoremove --purge -y

  # Dienste abschalten, falls sie noch aktiv sind.
  local svc
  for svc in "${BLOAT_SERVICES[@]}"; do
    if systemctl is-enabled --quiet "$svc" 2>/dev/null; then
      log "Disabling service: $svc"
      sudo systemctl disable --now "$svc"
    fi
  done

  # Benutzerdienste sperren (mask). Abschalten reicht nicht, weil ihr Paket sie fest
  # an die Desktop-Sitzung bindet.
  for svc in "${BLOAT_USER_SERVICES[@]}"; do
    if [[ $(systemctl --user is-enabled "$svc" 2>/dev/null || true) != masked ]] \
      && systemctl --user cat "$svc" &>/dev/null; then
      log "Masking user service: $svc"
      systemctl --user mask --now "$svc"
    fi
  done

  # Autostarts abschalten: Eine gleichnamige Datei mit Hidden=true in
  # ~/.config/autostart überdeckt die Systemdatei, ohne sie anzufassen.
  local name file
  for name in "${BLOAT_AUTOSTART[@]}"; do
    file=~/.config/autostart/$name.desktop
    [[ -e /etc/xdg/autostart/$name.desktop ]] || continue
    grep -qsx 'Hidden=true' "$file" && continue
    log "Disabling autostart: $name"
    mkdir -p ~/.config/autostart
    printf '[Desktop Entry]\nType=Application\nName=%s\nHidden=true\n' "$name" >"$file"
  done

  # Apps ausblenden: Eine gleichnamige Datei mit NoDisplay=true in ~/.local/share/applications
  # überdeckt den Systemstarter. Exec bleibt, damit Hilfe-Links aus anderen Apps noch öffnen.
  local entry id exec
  for entry in "${BLOAT_HIDDEN_APPS[@]}"; do
    IFS='|' read -r id exec <<<"$entry"
    file=~/.local/share/applications/$id.desktop
    [[ -e /usr/share/applications/$id.desktop ]] || continue
    grep -qsx 'NoDisplay=true' "$file" && continue
    log "Hiding app: $id"
    mkdir -p ~/.local/share/applications
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nNoDisplay=true\n' "$id" "$exec" >"$file"
  done

  # Snaps entfernen. Firefox nur, wenn ein anderer Browser Standard ist,
  # sonst stünde das System ohne Browser da.
  local snap
  for snap in "${BLOAT_SNAPS[@]}"; do
    snap list "$snap" &>/dev/null || continue
    if [[ $snap == firefox && $(xdg-settings get default-web-browser 2>/dev/null || true) == firefox* ]]; then
      log "Keeping firefox: it is the default browser"
      continue
    fi
    log "Removing snap: $snap"
    sudo snap remove --purge "$snap"
    # Das apt-Paket firefox ist nur eine Hülle, die den Snap nachinstallieren würde.
    if [[ $snap == firefox ]] && is_installed firefox; then
      sudo apt-get purge -y firefox
    fi
  done
}
