pragma Singleton
import QtQuick

// Farben (Scintilla-Palette Orange) und Schriften an einer Stelle, dazu kleine Formatierhilfen.
QtObject {
    readonly property color base: "#121110"
    readonly property color bg: "#171615"
    readonly property color surface: "#1E1C1B"
    readonly property color overlay: "#33302D"
    readonly property color fg: "#E6E1D8"
    readonly property color fgMuted: "#B5ADA3"
    readonly property color fgDim: "#8C857D"
    readonly property color accent: "#E2794E"
    readonly property color accentBright: "#EC9A78"
    readonly property color accentDark: "#5A3626"
    readonly property color red: "#E06C75"
    readonly property color green: "#A9BC85"
    readonly property color yellow: "#E6CB78"
    readonly property color blue: "#7FA3C8"
    readonly property color magenta: "#C3A6E8"
    readonly property color cyan: "#7FB8B0"

    // Hintergrund. Alle Farben nur hier, Komponenten nutzen keine Hex-Werte.
    // particleStyle: "sparks" (Glut steigt auf, Schimmer von unten) oder "ice" (Eis fällt, Nordlicht oben).
    readonly property string particleStyle: "sparks"
    readonly property bool sparks: particleStyle === "sparks"
    readonly property color glowA: sparks ? accent : blue
    readonly property color glowB: sparks ? accentDark : cyan
    readonly property color glowC: sparks ? yellow : magenta
    readonly property color particleFar: sparks ? accent : blue
    readonly property color particleMid: sparks ? accentBright : cyan
    readonly property color particleSprite: sparks ? yellow : fg
    readonly property color particleSpriteAlt: sparks ? accentBright : blue

    // Farben für die eingebettete Konsole; ANSI-Farben der Skripte werden auf die nächste davon abgebildet.
    readonly property var consolePalette: ({
        fg: fg.toString(), fgMuted: fgMuted.toString(), fgDim: fgDim.toString(),
        accent: accent.toString(), accentBright: accentBright.toString(),
        red: red.toString(), green: green.toString(), yellow: yellow.toString(),
        blue: blue.toString(), magenta: magenta.toString(), cyan: cyan.toString()
    })

    readonly property string uiFont: "Nunito"
    readonly property string monoFont: "JetBrains Mono"
    readonly property int radius: 14

    // Farbe zu einem Doctor-Status.
    function statusColor(status) {
        switch (status) {
        case "OK": return green
        case "WARN": return yellow
        case "FAIL": return red
        case "NOTE": return blue
        default: return fgDim
        }
    }

    // Farbe mit eigener Deckkraft.
    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a)
    }

    // Bytes lesbar, z. B. 412 GB.
    function bytes(value) {
        const units = ["B", "KB", "MB", "GB", "TB"]
        let v = Number(value) || 0
        let i = 0
        while (v >= 1000 && i < units.length - 1) { v /= 1000; i++ }
        return (v >= 100 || i === 0 ? Math.round(v) : Number(v).toLocaleString(Lang.locale, "f", 1)) + " " + units[i]
    }

    // Dauer in Sekunden als "3d 4h" / "2h 10m" / "12m".
    function duration(seconds) {
        const s = Math.max(0, Math.floor(seconds))
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        if (d > 0) return Lang.tr("%1d %2h", d, h)
        if (h > 0) return Lang.tr("%1h %2m", h, m)
        return Lang.tr("%1m", m)
    }

    // Zeitpunkt (Unix-Sekunden) relativ zu jetzt, z. B. "5 min ago".
    function ago(epoch, now) {
        if (!epoch) return Lang.tr("never")
        const s = Math.max(0, Math.floor(now / 1000 - epoch))
        if (s < 60) return Lang.tr("just now")
        if (s < 3600) return Lang.tr("%1 min ago", Math.floor(s / 60))
        if (s < 86400) return Lang.tr("%1 h ago", Math.floor(s / 3600))
        return Lang.tr("%1 d ago", Math.floor(s / 86400))
    }
}
