"""Übersetzungen der Oberfläche, ohne Qt (damit testbar).

Schlüssel ist der englische Text; fehlt ein Eintrag, bleibt er Englisch. %1, %2 sind Platzhalter.
Die Ausgabe der Scintilla-Skripte wird nicht übersetzt.
"""

import os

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
    "%1 not found. Install the Apps area of Scintilla OS.": "%1 nicht gefunden. Installiere den Bereich Apps von Scintilla OS.",
    "scintilla-doctor not found. Install the Apps area of Scintilla OS.":
        "scintilla-doctor nicht gefunden. Installiere den Bereich Apps von Scintilla OS.",
    "Could not start %1: %2": "%1 ließ sich nicht starten: %2",
    "Could not save the settings.": "Die Einstellungen ließen sich nicht speichern.",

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
    "Switch on the Gaming page": "Umschalten auf der Seite Gaming",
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
    "Applies right away. The output of the Scintilla scripts stays English.":
        "Gilt sofort. Die Ausgabe der Scintilla-Skripte bleibt Englisch.",
}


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
