"""Übersetzungen der Oberfläche, ohne Qt (damit testbar).

Schlüssel ist der englische Text; fehlt ein Eintrag, bleibt er Englisch. %1, %2 sind Platzhalter.
DE sind Orbits eigene Texte. OUTPUT_DE sind bekannte Zeilen der Scintilla-Skripte, die Orbit als eigene
Oberfläche zeigt (Prüfzeilen des Doctors, Fragen als Karte); die Konsole selbst bleibt Englisch.
"""

import os
import re
from functools import lru_cache

LANGUAGES = ("en", "de")

DE = {
    # Navigation und Allgemeines
    "Overview": "Übersicht",
    "Install": "Installieren",
    "Update & Health": "Updates & Zustand",
    "Snapshots": "Schnappschüsse",
    "Gaming": "Gaming",
    "Settings": "Einstellungen",
    "on": "an",
    "waiting for your answer": "wartet auf deine Antwort",
    "running": "läuft",
    "Mode: %1": "Modus: %1",
    "Cancel": "Abbrechen",
    "Refresh": "Neu laden",
    "Copy": "Kopieren",
    "Copied.": "Kopiert.",
    "Loading…": "Lädt…",
    "Unknown": "Unbekannt",
    "Quit while %1 is running?": "Beenden, während %1 läuft?",
    "The run is stopped, like closing its terminal window. A step that is half done may need to run again.":
        "Der Ablauf wird gestoppt, wie beim Schließen seines Terminals. Ein halb fertiger Schritt muss vielleicht noch einmal laufen.",
    "Quit": "Beenden",
    "%1 is still running.": "%1 läuft noch.",
    "%1 finished.": "%1 ist fertig.",
    "%1 finished, failures remain.": "%1 ist fertig, es bleiben Fehler.",
    "%1 failed (exit %2).": "%1 ist fehlgeschlagen (Exit %2).",
    "%1 failed (signal %2).": "%1 ist fehlgeschlagen (Signal %2).",
    "%1 was cancelled.": "%1 wurde abgebrochen.",
    "+%1 more": "+%1 weitere",
    "%1 not found. Install the Apps area of Scintilla OS.": "%1 nicht gefunden. Installiere den Bereich Apps von Scintilla OS.",
    "scintilla-doctor not found. Install the Apps area of Scintilla OS.":
        "scintilla-doctor nicht gefunden. Installiere den Bereich Apps von Scintilla OS.",
    "Could not start %1: %2": "%1 ließ sich nicht starten: %2",
    "Could not save the settings.": "Die Einstellungen ließen sich nicht speichern.",
    "Demo run": "Demo-Ablauf",

    # Zeit
    "%1d %2h": "%1 T %2 Std",
    "%1h %2m": "%1 Std %2 Min",
    "%1m": "%1 Min",
    "never": "nie",
    "just now": "gerade eben",
    "%1 min ago": "vor %1 Min.",
    "%1 h ago": "vor %1 Std.",
    "%1 d ago": "vor %1 Tg.",
    "dddd, d MMMM": "dddd, d. MMMM",
    "d MMM yyyy, HH:mm": "dd.MM.yyyy, HH:mm",
    "%1%": "%1 %",

    # Übersicht
    "Good night": "Gute Nacht",
    "Good morning": "Guten Morgen",
    "Good afternoon": "Guten Tag",
    "Good evening": "Guten Abend",
    "Up for %1": "Läuft seit %1",
    "System": "System",
    "Battery %1%": "Akku %1 %",
    "on AC power": "am Netzteil",
    "on battery": "im Akkubetrieb",
    "On AC power": "Am Netzteil",
    "%1 free": "%1 frei",
    "Nvidia GPU": "Nvidia-Karte",
    "Driver %1": "Treiber %1",
    "Sleeping": "Schläft",
    "Active": "Aktiv",
    "Not found": "Nicht gefunden",
    "No Nvidia graphics card in this system.": "Keine Nvidia-Grafikkarte in diesem System.",
    "Powered down, saving battery.": "Abgeschaltet, spart Akku.",
    "In use or kept awake by a display.": "In Benutzung oder von einem Bildschirm wach gehalten.",
    "Health": "Zustand",
    "checking…": "prüft…",
    "checked %1": "geprüft: %1",
    "All checks passed.": "Alle Prüfungen bestanden.",
    "No check yet.": "Noch keine Prüfung.",
    "Updates": "Updates",
    "package": "Paket",
    "packages": "Pakete",
    "Unknown until the health check ran.": "Unbekannt, bis die Prüfung gelaufen ist.",
    "1 new Scintilla commit fetched": "1 neuer Scintilla-Commit geholt",
    "%1 new Scintilla commits fetched": "%1 neue Scintilla-Commits geholt",
    "Scintilla OS repo up to date (last fetch)": "Scintilla-OS-Repo aktuell (letzter Abruf)",
    "Scintilla OS repo: no upstream info": "Scintilla-OS-Repo: kein Stand vom Server",
    "%1 total": "%1 gesamt",
    "No snapshots": "Keine Schnappschüsse",
    "Power mode": "Leistungsmodus",
    "Not set up": "Nicht eingerichtet",
    "Run: bash install.sh apps": "Starte: bash install.sh apps",
    "Until the next reboot": "Bis zum nächsten Neustart",
    "Reboot with Windows": "Mit Windows neu starten",
    "Starts Windows once. The start after that is Linux again.": "Startet einmalig Windows. Der Start danach ist wieder Linux.",
    "The helper scintilla-power is missing. Run: bash install.sh apps":
        "Der Helfer scintilla-power fehlt. Starte: bash install.sh apps",
    "Reboot…": "Neu starten…",
    "Reboot into Windows?": "Mit Windows neu starten?",
    "The laptop restarts now and starts Windows once. After that it starts Linux again. Save your work first.":
        "Der Laptop startet jetzt neu und einmalig Windows. Danach startet wieder Linux. Speichere vorher deine Arbeit.",
    "Warning: %1 is still running and will be cut off.": "Achtung: %1 läuft noch und wird abgebrochen.",
    "Reboot now": "Jetzt neu starten",
    "scintilla-power is not installed. Run: bash install.sh apps": "scintilla-power ist nicht installiert. Starte: bash install.sh apps",
    "pkexec not found (package polkit).": "pkexec nicht gefunden (Paket polkit).",
    "Not allowed. Run once: bash install.sh apps": "Nicht erlaubt. Starte einmal: bash install.sh apps",
    "scintilla-power failed.": "scintilla-power ist fehlgeschlagen.",
    "scintilla-power reports: %1": "scintilla-power meldet: %1",

    # Installieren
    "Pick the areas to set up. Every area is safe to run again; finished steps are skipped.":
        "Wähle die Bereiche aus. Jeder Bereich darf mehrfach laufen; fertige Schritte werden übersprungen.",
    "Areas": "Bereiche",
    "all areas, in fixed order": "alle Bereiche, in fester Reihenfolge",
    "%1 selected": "%1 ausgewählt",
    "All areas": "Alle Bereiche",
    "Runs right here. It offers a git pull first and asks for your password where sudo is needed.":
        "Läuft direkt hier. Bietet vorher ein git pull an und fragt nach deinem Passwort, wo sudo nötig ist.",
    "Install all": "Alles installieren",
    "Install selected": "Auswahl installieren",
    "Install %1": "Installieren: %1",
    "Install all areas": "Alle Bereiche installieren",
    "Reset theme": "Theme zurücksetzen",
    "Reset theme…": "Theme zurücksetzen…",
    "Back to Breeze Dark, the Breeze cursor and Plasma's default fonts. Packages and theme files stay.":
        "Zurück zu Breeze Dunkel, dem Breeze-Mauszeiger und Plasmas Standardschriften. Pakete und Theme-Dateien bleiben.",
    "Reset the Scintilla look?": "Scintilla-Look zurücksetzen?",
    "Runs install.sh reset-theme: Breeze Dark, the Breeze cursor and Plasma's default fonts come back, only where Scintilla set them. Log out and back in afterwards.":
        "Startet install.sh reset-theme: Breeze Dunkel, der Breeze-Mauszeiger und Plasmas Standardschriften kommen zurück, nur dort, wo Scintilla sie gesetzt hat. Danach ab- und wieder anmelden.",
    "Base": "Basis",
    "Debloat": "Entrümpeln",
    "Theme": "Theme",
    "System update, base packages, Konsole, Dolphin, paru": "Systemupdate, Basispakete, Konsole, Dolphin, paru",
    "Zen kernel, Intel + Nvidia drivers, scx_lavd, mirrors, GRUB. Reboot after":
        "Zen-Kernel, Intel- und Nvidia-Treiber, scx_lavd, Spiegelserver, GRUB. Danach neu starten",
    "Snapper for /, before every update, bootable from GRUB": "Snapper für /, vor jedem Update, aus GRUB startbar",
    "Removes what Scintilla does not need (Discover)": "Entfernt, was Scintilla nicht braucht (Discover)",
    "Claude Desktop, Claude Code, shortcuts, Dolphin entry": "Claude Desktop, Claude Code, Tastenkürzel, Dolphin-Eintrag",
    "Chrome, VS Code, Discord, web apps, Scintilla tools": "Chrome, VS Code, Discord, Web-Apps, Scintilla-Werkzeuge",
    "Steam, Heroic, GameMode, MangoHud on the Nvidia GPU": "Steam, Heroic, GameMode, MangoHud auf der Nvidia-Karte",
    "Warm near-black with terracotta orange. Log out after": "Warmes Fast-Schwarz mit Terrakotta-Orange. Danach abmelden",

    # Updates & Zustand
    "Running scintilla-doctor… (read only, may take up to a minute)": "scintilla-doctor läuft… (liest nur, dauert bis zu einer Minute)",
    "Checking…": "Prüft…",
    "Re-check": "Neu prüfen",
    "Passed": "Bestanden",
    "Notes": "Hinweise",
    "Warnings": "Warnungen",
    "Failures": "Fehler",
    "Packages": "Pakete",
    "Scintilla commits": "Scintilla-Commits",
    "not checked yet": "noch nicht geprüft",
    "Runs scintilla-doctor --app here: all checks, then the update list with a choice, clean up, re-check.":
        "Startet scintilla-doctor --app hier: alle Prüfungen, dann die Update-Liste mit Auswahl, Aufräumen, neue Prüfung.",
    "Run update": "Update starten",
    "Update & clean up": "Update & Aufräumen",
    "Checks": "Prüfungen",
    "%1 checks": "%1 Prüfungen",
    "The first check is running…": "Die erste Prüfung läuft…",
    "No check yet. Press Re-check.": "Noch keine Prüfung. Klick auf Neu prüfen.",
    "Clean up": "Aufräumen",
    "Nothing worth cleaning up.": "Nichts, was sich aufzuräumen lohnt.",
    "Health check failed or timed out.": "Die Prüfung ist fehlgeschlagen oder hat zu lange gedauert.",

    # Schnappschüsse
    "Snapper keeps snapshots of / before every package update. A restore keeps your current system as @old-<date>.":
        "Snapper sichert / vor jedem Paket-Update. Beim Zurückspielen bleibt dein jetziges System als @old-<Datum> erhalten.",
    "Description (optional), e.g. Before driver update": "Beschreibung (optional), z. B. Vor dem Treiber-Update",
    "Create snapshot": "Schnappschuss anlegen",
    "Timeline": "Zeitleiste",
    "%1 snapshots, newest first": "%1 Schnappschüsse, neueste zuerst",
    "Loading snapshots…": "Schnappschüsse werden geladen…",
    "No snapshots yet.": "Noch keine Schnappschüsse.",
    "Snapshots unavailable": "Schnappschüsse nicht verfügbar",
    "Create the first one above.": "Leg oben den ersten an.",
    "Manual snapshot": "Schnappschuss von Hand",
    "Automatic snapshot": "Automatischer Schnappschuss",
    "%1 · important": "%1 · wichtig",
    "manual": "manuell",
    "before": "vorher",
    "after": "nachher",
    "Restore": "Zurückspielen",
    "Restore snapshot #%1?": "Schnappschuss #%1 zurückspielen?",
    "Restore snapshot #%1": "Schnappschuss #%1 zurückspielen",
    "scintilla-snapshot runs here, shows exactly what will happen and asks again before changing anything. Your current system is kept as @old-<date>. Reboot afterwards.":
        "scintilla-snapshot läuft hier, zeigt genau, was passiert, und fragt noch einmal, bevor es etwas ändert. Dein jetziges System bleibt als @old-<Datum> erhalten. Danach neu starten.",
    "Continue": "Weiter",
    "Snapper is not installed. Set it up with the Snapshots area.": "Snapper ist nicht installiert. Richte es mit dem Bereich Snapshots ein.",
    "Snapshots are not readable for your user. Run the Snapshots area to set up Snapper.":
        "Dein Benutzer darf die Schnappschüsse nicht lesen. Starte den Bereich Snapshots, um Snapper einzurichten.",

    # Konsole und Fragen
    "Cancelling…": "Wird abgebrochen…",
    "Waiting for you": "Wartet auf dich",
    "Running": "Läuft",
    "Cancelled": "Abgebrochen",
    "Failed (signal %1)": "Fehlgeschlagen (Signal %1)",
    "Failed (exit %1)": "Fehlgeschlagen (Exit %1)",
    "Done · failures remain": "Fertig · Fehler bleiben",
    "Done": "Fertig",
    "Stop": "Stoppen",
    "Run again": "Noch einmal",
    "Back": "Zurück",
    "↓ Follow": "↓ Mitlaufen",
    "Type an answer and press Enter (empty: just Enter)": "Antwort eintippen und Enter drücken (leer: nur Enter)",
    "Send": "Senden",
    "Stop %1?": "%1 stoppen?",
    "Orbit sends Ctrl+C to the script, like closing it in a terminal. Package managers stop cleanly; a step that is half done may need to run again.":
        "Orbit schickt Strg+C an das Skript, wie im Terminal. Paketmanager halten sauber an; ein halb fertiger Schritt muss vielleicht noch einmal laufen.",
    "Password needed": "Passwort nötig",
    "Sent straight to sudo, never shown or saved.": "Geht direkt an sudo, wird nie angezeigt oder gespeichert.",
    "Claude Code opens in Konsole with the result; the run here continues.":
        "Claude Code öffnet sich mit dem Ergebnis in Konsole; der Ablauf hier läuft weiter.",
    "Type your answer below or take the default.": "Tipp deine Antwort unten ein oder nimm den Standard.",
    "Password": "Passwort",
    "Password not sent: the terminal would show it.": "Passwort nicht gesendet: Das Terminal würde es anzeigen.",
    "Konsole or scintilla-doctor not found.": "Konsole oder scintilla-doctor nicht gefunden.",
    "Log copied.": "Protokoll kopiert.",
    "Yes": "Ja",
    "No": "Nein",
    "List packages": "Pakete zeigen",
    "All": "Alles",
    "Ask Claude": "Claude fragen",
    "Default": "Standard",
    "Default (%1)": "Standard (%1)",
    "All incl. Scintilla": "Alles inkl. Scintilla",
    "Enter a value (empty for none)": "Wert eingeben (leer für keinen)",

    # Gaming
    "Pick a power mode and check that the gaming setup is complete.": "Wähle einen Leistungsmodus und prüfe, ob zum Spielen alles da ist.",
    "Power saver": "Energiesparen",
    "Balanced": "Ausgewogen",
    "Performance": "Leistung",
    "Longest battery life. The CPU holds back and stays quiet.": "Längste Akkulaufzeit. Die CPU hält sich zurück und bleibt leise.",
    "The default for everyday use.": "Der Standard für den Alltag.",
    "Full CPU power, with more heat and fan noise.": "Volle CPU-Leistung, dafür mehr Wärme und Lüfter.",
    "Performance plus scheduler and kernel tuning, Nvidia GPU kept awake.":
        "Leistung plus Feintuning für Scheduler und Kernel, Nvidia-Karte bleibt wach.",
    "Switching…": "Schaltet um…",
    "Gaming lasts until the next reboot and drains the battery faster. Best used on the charger.":
        "Gaming gilt bis zum nächsten Neustart und kostet Akku. Am besten am Netzteil.",
    "Gigabyte's fan modes are not available on Linux.": "Gigabytes Lüftermodi gibt es unter Linux nicht.",
    "Current state": "Aktueller Zustand",
    "Gaming mode is on": "Gaming-Modus ist an",
    "Power profile": "Energieprofil",
    "CPU preference (EPP)": "CPU-Vorgabe (EPP)",
    "Scheduler": "Scheduler",
    "Nvidia power saving": "Nvidia-Stromsparen",
    "off, GPU stays awake": "aus, Karte bleibt wach",
    "automatic": "automatisch",
    "Mostly performance": "Eher Leistung",
    "Mostly power saving": "Eher sparsam",
    "Up to date": "Aktuell",
    "Update available": "Update verfügbar",
    "Not installed": "Nicht installiert",
    "Offline": "Offline",
    "Status unreadable": "Status nicht lesbar",
    "Installed": "Installiert",
    "Latest": "Neueste",
    "Update": "Aktualisieren",
    "Install Proton-GE": "Proton-GE installieren",
    "scintilla-proton is missing. Run: bash install.sh gaming": "scintilla-proton fehlt. Starte: bash install.sh gaming",
    "Steam is running. Restart Steam so it sees a new Proton-GE version.":
        "Steam läuft. Starte Steam neu, damit es eine neue Proton-GE-Version sieht.",
    "Tip: pick Proton-GE per game in Steam under Properties > Compatibility.":
        "Tipp: Wähle Proton-GE in Steam pro Spiel unter Eigenschaften > Kompatibilität.",
    "Gaming check": "Gaming-Check",
    "%1 of %2 OK": "%1 von %2 OK",
    "Tip: set this as the launch option of a game in Steam (Properties > General). Orbit cannot check it.":
        "Tipp: Trag das in Steam als Startoption eines Spiels ein (Eigenschaften > Allgemein). Orbit kann das nicht prüfen.",
    "available, starts programs on the Nvidia GPU": "vorhanden, startet Programme auf der Nvidia-Karte",
    "missing. Run: bash install.sh system": "fehlt. Starte: bash install.sh system",
    "not installed. Run: bash install.sh gaming": "nicht installiert. Starte: bash install.sh gaming",
    "installed, you are in the gamemode group": "installiert, du bist in der Gruppe gamemode",
    "installed, but the gamemode group is not active yet. Log out and back in":
        "installiert, aber die Gruppe gamemode ist noch nicht aktiv. Melde dich ab und wieder an",
    "installed, but you are not in the gamemode group. Run: bash install.sh gaming":
        "installiert, aber du bist nicht in der Gruppe gamemode. Starte: bash install.sh gaming",
    "installed": "installiert",
    "loader installed (vulkan-icd-loader)": "Loader installiert (vulkan-icd-loader)",
    "vulkan-icd-loader is missing. Run: bash install.sh system": "vulkan-icd-loader fehlt. Starte: bash install.sh system",
    "driver installed (nvidia-utils)": "Treiber installiert (nvidia-utils)",
    "driver missing (nvidia-utils). Run: bash install.sh system": "Treiber fehlt (nvidia-utils). Starte: bash install.sh system",
    "driver installed (vulkan-intel)": "Treiber installiert (vulkan-intel)",
    "driver missing (vulkan-intel). Run: bash install.sh system": "Treiber fehlt (vulkan-intel). Starte: bash install.sh system",
    "launcher starts Steam with prime-run on the Nvidia GPU": "Starter öffnet Steam mit prime-run auf der Nvidia-Karte",
    "launcher does not use prime-run, games start on the Intel GPU. Run: bash install.sh gaming":
        "Starter nutzt prime-run nicht, Spiele laufen auf der Intel-Grafik. Starte: bash install.sh gaming",

    # Addon Claude
    "Ask Claude Code about your system. It only reads; commands run only after you confirm.":
        "Frag Claude Code zu deinem System. Es liest nur; Befehle laufen erst nach deiner Bestätigung.",
    "New chat": "Neuer Chat",
    "What do you want to know about your system?": "Was möchtest du über dein System wissen?",
    "Claude is thinking…": "Claude denkt nach…",
    "System state is sent along": "Systemzustand wird mitgeschickt",
    "Show what is sent": "Zeigen, was gesendet wird",
    "Hide": "Ausblenden",
    "No data collected yet.": "Noch keine Daten gesammelt.",
    "Sent to Claude exactly like this, in English.": "Geht genau so an Claude, auf Englisch.",
    "Ask something, e.g. why the journal fills up": "Frag etwas, z. B. warum das Journal volläuft",
    "Run this command?": "Diesen Befehl ausführen?",
    "It runs in the console here. If it needs sudo, Orbit asks for your password there.":
        "Er läuft hier in der Konsole. Braucht er sudo, fragt Orbit dort nach deinem Passwort.",
    "Run": "Ausführen",
    "Run in console": "In Konsole ausführen",
    "Command from Claude": "Befehl von Claude",
    "scintilla-doctor reports %1: %2. What does it mean and how do I fix it?":
        "scintilla-doctor meldet %1: %2. Was bedeutet das und wie behebe ich es?",
    "Why are there so many errors in the journal?": "Warum so viele Fehler im Journal?",
    "Why does my Nvidia GPU not go to sleep?": "Warum schläft meine Nvidia-Karte nicht?",
    "What do the failed checks mean and how do I fix them?": "Was bedeuten die fehlgeschlagenen Prüfungen und wie behebe ich sie?",
    "Is it safe to install the pending updates now?": "Kann ich die offenen Updates jetzt gefahrlos installieren?",
    "How is my system doing?": "Wie geht es meinem System?",
    "What takes up the most disk space?": "Was belegt den meisten Speicherplatz?",
    "How do I get the most out of my battery?": "Wie hält mein Akku am längsten?",
    "runs %1": "führt %1 aus",
    "reads %1": "liest %1",
    "searches %1": "sucht %1",
    "lists %1": "listet %1",
    "Claude Code is not installed. Run: %1": "Claude Code ist nicht installiert. Starte: %1",
    "Claude Code is not logged in. Open Konsole, run claude and log in with /login.":
        "Claude Code ist nicht angemeldet. Öffne Konsole, starte claude und melde dich mit /login an.",
    "Your Claude usage limit is reached. Try again later.": "Dein Claude-Kontingent ist aufgebraucht. Versuch es später noch einmal.",
    "No connection to Claude. Check the network and try again.":
        "Keine Verbindung zu Claude. Prüfe das Netzwerk und versuch es noch einmal.",
    "Claude reported an error: %1": "Claude meldet einen Fehler: %1",
    "Could not start claude.": "claude ließ sich nicht starten.",
    "exit %1": "Exit-Code %1",
    "Stopped.": "Gestoppt.",
    "Addon Claude": "Addon Claude",
    "Claude Code not installed": "Claude Code nicht installiert",
    "Claude chat in Orbit": "Claude-Chat in Orbit",
    "Asks the installed Claude Code (your login, no API key) and sends the system state along. Off by default.":
        "Fragt das installierte Claude Code (dein Login, kein API-Schlüssel) und schickt den Systemzustand mit. Standardmäßig aus.",
    "Install Claude Code: bash install.sh claude": "Claude Code installieren: bash install.sh claude",

    # Einstellungen
    "Saved in ~/.config/scintilla-orbit/settings.json.": "Gespeichert in ~/.config/scintilla-orbit/settings.json.",
    "Language": "Sprache",
    "Applies right away. The console output of the Scintilla scripts stays English.":
        "Gilt sofort. Die Konsolenausgabe der Scintilla-Skripte bleibt Englisch.",
}


# Bekannte Zeilen der Scintilla-Skripte. Teile hinter ", " und Werte in %1 werden einzeln nachgeschlagen,
# deshalb stehen hier auch Bausteine wie "driver %1". Unbekanntes bleibt Englisch.
OUTPUT_DE = {
    # Namen der Prüfungen (Snapshots, Scheduler und Updates stehen schon in DE)
    "Display": "Bildschirm",
    "Reboot": "Neustart",
    "Storage": "Speicher",
    "Services": "Dienste",
    "User units": "Benutzerdienste",
    "Mirrors": "Spiegelserver",
    "WiFi": "WLAN",
    "Clean": "Aufräumen",

    # Bausteine
    "available": "vorhanden",
    "missing": "fehlt",
    "unknown": "unbekannt",
    "enabled": "eingeschaltet",
    "disabled": "ausgeschaltet",
    "%1 not found": "%1 nicht gefunden",

    # Nvidia, Bildschirm, Secure Boot
    "module loaded": "Modul geladen",
    "module not loaded": "Modul nicht geladen",
    "driver %1": "Treiber %1",
    "prime-run %1": "prime-run %1",
    "no Nvidia driver installed": "kein Nvidia-Treiber installiert",
    "no nvidia module registered": "kein nvidia-Modul registriert",
    "module not built for %1: sudo dkms autoinstall": "Modul für %1 nicht gebaut: sudo dkms autoinstall",
    "module built for all %1 installed kernels": "Modul für alle %1 installierten Kernel gebaut",
    "internal display on the Nvidia GPU: it stays awake, shorter battery life (BIOS MUX setting)":
        "interner Bildschirm hängt an der Nvidia-Karte: Sie bleibt wach, kürzere Akkulaufzeit (MUX-Einstellung im BIOS)",
    "internal display on the Intel GPU, Nvidia only on demand":
        "interner Bildschirm hängt an der Intel-Grafik, Nvidia nur bei Bedarf",
    "GPU of the internal display unknown": "Grafikkarte des internen Bildschirms unbekannt",
    "no internal display (eDP) found": "kein interner Bildschirm (eDP) gefunden",
    "no UEFI variable found": "keine UEFI-Variable gefunden",
    "enabled and nvidia module not loaded: the DKMS-built module is unsigned, disable Secure Boot in the BIOS":
        "eingeschaltet und nvidia-Modul nicht geladen: Das mit DKMS gebaute Modul ist nicht signiert, "
        "schalte Secure Boot im BIOS aus",
    "state not readable": "Zustand nicht lesbar",

    # Kernel, Neustart, Bootloader
    "Zen kernel %1": "Zen-Kernel %1",
    "running %1, not the Zen kernel: pick linux-zen in the GRUB menu":
        "es läuft %1, nicht der Zen-Kernel: Wähle linux-zen im GRUB-Menü",
    "running %1, Zen kernel not installed: bash install.sh system":
        "es läuft %1, der Zen-Kernel ist nicht installiert: bash install.sh system",
    "required: the running kernel %1 was updated or removed":
        "nötig: Der laufende Kernel %1 wurde aktualisiert oder entfernt",
    "required: Nvidia driver %1 is loaded, %2 is installed": "nötig: Nvidia-Treiber %1 ist geladen, installiert ist %2",
    "not needed, running kernel is the installed one": "nicht nötig, der laufende Kernel ist der installierte",
    "GRUB not found (Scintilla OS expects GRUB)": "GRUB nicht gefunden (Scintilla OS erwartet GRUB)",
    "GRUB, %1 missing or not readable": "GRUB, %1 fehlt oder ist nicht lesbar",
    "grub.cfg is older than /etc/default/grub: sudo grub-mkconfig -o /boot/grub/grub.cfg":
        "grub.cfg ist älter als /etc/default/grub: sudo grub-mkconfig -o /boot/grub/grub.cfg",
    "GRUB, grub.cfg is up to date": "GRUB, grub.cfg ist aktuell",

    # Speicher, Btrfs, Swap, Scheduler
    "%1: df failed": "%1: df ist fehlgeschlagen",
    "%1: size unknown": "%1: Größe unbekannt",
    "%1: %2 GB free (%3%)": "%1: %2 GB frei (%3 %)",
    "see Clean": "siehe Aufräumen",
    "/ is %1, not btrfs": "/ ist %1, nicht btrfs",
    "%1 device errors on / (btrfs device stats /): back up your data and check the SSD":
        "%1 Gerätefehler auf / (btrfs device stats /): Sichere deine Daten und prüfe die SSD",
    "compression is set in /etc/fstab, active after a reboot": "Kompression steht in /etc/fstab, aktiv nach einem Neustart",
    "no compress option on /: bash install.sh system, then reboot":
        "keine compress-Option auf /: bash install.sh system, danach neu starten",
    "device stats not readable": "Gerätestatistik nicht lesbar",
    "no device errors": "keine Gerätefehler",
    "no swap or zram active": "weder Swap noch zram aktiv",
    "%1 (no zram)": "%1 (kein zram)",
    "kernel without sched_ext": "Kernel ohne sched_ext",
    "no sched_ext scheduler active: systemctl status scx.service (bash install.sh system)":
        "kein sched_ext-Scheduler aktiv: systemctl status scx.service (bash install.sh system)",

    # Dienste und Schnappschüsse
    "no failed units": "keine fehlgeschlagenen Dienste",
    "failed: %1": "fehlgeschlagen: %1",
    "not set up (ufw is not installed): bash install.sh system":
        "nicht eingerichtet (ufw ist nicht installiert): bash install.sh system",
    "ufw enabled": "ufw eingeschaltet",
    "ufw is not enabled: bash install.sh system": "ufw ist nicht eingeschaltet: bash install.sh system",
    "not set up (snapper is not installed)": "nicht eingerichtet (snapper ist nicht installiert)",
    "not readable (no snapper config, or your user is not in ALLOW_GROUPS): bash install.sh snapshots":
        "nicht lesbar (keine snapper-Konfiguration, oder dein Benutzer steht nicht in ALLOW_GROUPS): "
        "bash install.sh snapshots",
    "no snapshots": "keine Schnappschüsse",
    "newest %1 days old": "der neueste ist %1 Tage alt",
    "%1: bash install.sh snapshots": "%1: bash install.sh snapshots",
    "is snapper-timeline.timer enabled?": "ist snapper-timeline.timer eingeschaltet?",
    "grub-btrfsd is not running (GRUB menu not updated)": "grub-btrfsd läuft nicht (GRUB-Menü wird nicht aktualisiert)",
    "initramfs hook grub-btrfs-overlayfs is missing": "der initramfs-Hook grub-btrfs-overlayfs fehlt",
    "Before Scintilla install": "Vor der Scintilla-Installation",

    # Updates, Spiegelserver, Pakete, Journal
    "pacman: %1 pending (%2)": "pacman: %1 offen (%2)",
    "AUR: %1 pending": "AUR: %1 offen",
    "%1; install with: scintilla-doctor --app": "%1; installieren mit: scintilla-doctor --app",
    "checked now": "gerade geprüft",
    "last sync %1h ago": "letzter Abgleich vor %1 Std.",
    "last sync unknown": "letzter Abgleich unbekannt",
    "mirrorlist is %1 days old": "Mirrorlist ist %1 Tage alt",
    "mirrorlist is %1 days old: is reflector.timer enabled? (bash install.sh system)":
        "Mirrorlist ist %1 Tage alt: Ist reflector.timer eingeschaltet? (bash install.sh system)",
    "no .pacnew or .pacsave files in /etc": "keine .pacnew- oder .pacsave-Dateien in /etc",
    "%1 config file to merge (pacdiff): %2": "%1 Konfigurationsdatei zusammenzuführen (pacdiff): %2",
    "%1 config files to merge (pacdiff): %2": "%1 Konfigurationsdateien zusammenzuführen (pacdiff): %2",
    "wireless-regdb installed": "wireless-regdb installiert",
    "wireless-regdb missing (WiFi region rules): bash install.sh system":
        "wireless-regdb fehlt (WLAN-Regionsregeln): bash install.sh system",
    "not readable (needs group wheel, adm or systemd-journal)":
        "nicht lesbar (braucht die Gruppe wheel, adm oder systemd-journal)",
    "%1 error lines since boot (journalctl -p err -b)": "%1 Fehlerzeilen seit dem Start (journalctl -p err -b)",
    "%1 error lines since boot": "%1 Fehlerzeilen seit dem Start",
    "%1 harmless ACPI firmware lines ignored": "%1 harmlose ACPI-Firmware-Zeilen ignoriert",

    # Aufräumen
    "nothing to clean up": "nichts aufzuräumen",
    "%1 reclaimable": "%1 lassen sich freigeben",
    "pacman cache": "Pacman-Cache",
    "Orphans": "Verwaiste Pakete",
    "User cache": "Benutzer-Cache",
    "old package files (keeps the newest %1 versions)": "alte Paketdateien (die neuesten %1 Versionen bleiben)",
    "%1 package nothing depends on: %2": "%1 Paket, von dem nichts abhängt: %2",
    "%1 packages nothing depends on: %2": "%1 Pakete, von denen nichts abhängt: %2",
    "logs older than %1 weeks (of %2 in total)": "Protokolle älter als %1 Wochen (von insgesamt %2)",

    # Fragen der Skripte (als Karte in der Konsole-Ansicht)
    "Restore snapshot %1 now?": "Schnappschuss %1 jetzt zurückspielen?",
    "%1 new commit on GitHub. Pull before installing?": "%1 neuer Commit auf GitHub. Vor dem Installieren holen?",
    "%1 new commits on GitHub. Pull before installing?": "%1 neue Commits auf GitHub. Vor dem Installieren holen?",
    "Clean up now?": "Jetzt aufräumen?",
    "Ask Claude about the problems?": "Claude zu den Problemen fragen?",
    "Install updates now?": "Updates jetzt installieren?",
    "Update Scintilla now (git pull + install.sh)?": "Scintilla jetzt aktualisieren (git pull + install.sh)?",
    "Install demo packages?": "Demo-Pakete installieren?",
    "Finish the demo?": "Demo beenden?",
}

_PLACEHOLDER = re.compile(r"%(\d)")
# Größen von numfmt, z. B. 1.6GB.
_SIZE = re.compile(r"(\d+)(?:\.(\d+))?([KMGT]?B)")


# Macht aus einer Vorlage mit %1, %2 ein Muster für die ganze Zeile.
def _pattern(template):
    parts = _PLACEHOLDER.split(template)
    regex = "".join(f"(?P<a{part}>.+?)" if index % 2 else re.escape(part) for index, part in enumerate(parts))
    return re.compile(regex, re.S)


# Vorlagen mit Platzhaltern, die genauesten (längsten) zuerst.
_OUTPUT_PATTERNS = sorted(((_pattern(english), german) for english, german in OUTPUT_DE.items() if "%" in english),
                          key=lambda item: -len(item[0].pattern))


# Gibt die Sprache des Systems zurück: Deutsch bei deutscher Locale, sonst Englisch.
def system_language(environ=None):
    environ = os.environ if environ is None else environ
    for name in ("LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"):
        value = environ.get(name, "")
        if value:
            return "de" if value.lower().startswith("de") else "en"
    return "en"


# Gibt das Wörterbuch einer Sprache zurück (leer für Englisch).
def table(language):
    return DE if language == "de" else {}


# Übersetzt einen Text und setzt die Werte für %1, %2 … ein.
def translate(language, text, *args):
    result = table(language).get(text, text)
    for number, value in enumerate(args, start=1):
        result = result.replace(f"%{number}", str(value))
    return result


# Übersetzt eine Zeile aus der Ausgabe der Scintilla-Skripte, soweit sie bekannt ist; sonst bleibt sie, wie sie ist.
@lru_cache(maxsize=2048)
def translate_output(language, text):
    if language != "de" or not text:
        return text
    exact = OUTPUT_DE.get(text) or DE.get(text)
    if exact:
        return exact
    for pattern, german in _OUTPUT_PATTERNS:
        match = pattern.fullmatch(text)
        if match:
            values = {name[1:]: translate_output(language, value) for name, value in match.groupdict().items()}
            return _PLACEHOLDER.sub(lambda found: values.get(found.group(1), found.group(0)), german)
    size = _SIZE.fullmatch(text)
    if size:
        return size.group(1) + ("," + size.group(2) if size.group(2) else "") + " " + size.group(3)
    parts = text.split(", ")
    if len(parts) > 1:
        return ", ".join(translate_output(language, part) for part in parts)
    return text
