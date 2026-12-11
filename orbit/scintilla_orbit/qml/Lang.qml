pragma Singleton
import QtQuick

// Übersetzung der Oberfläche: Schlüssel ist der englische Text. Beim Umschalten der Sprache ändert sich
// "table", damit rechnen alle Bindungen mit tr() sofort neu.
QtObject {
    readonly property var table: backend.translations
    readonly property string code: backend.language
    readonly property var locale: Qt.locale(code === "de" ? "de_DE" : "en_US")

    // Übersetzt einen Text und setzt bis zu drei Werte für %1, %2, %3 ein.
    function tr(text, a, b, c) {
        let result = table[text] || text
        const values = [a, b, c]
        for (let i = 0; i < values.length; i++) {
            if (values[i] !== undefined) result = result.replace("%" + (i + 1), values[i])
        }
        return result
    }

    // Übersetzt eine bekannte Zeile aus der Ausgabe der Scintilla-Skripte (Prüfzeilen, Fragen); Unbekanntes bleibt.
    function out(text) {
        return code === "en" || !text ? (text || "") : backend.translateOutput(text)
    }

    // Prozentwert, z. B. "38%" oder "38 %".
    function percent(value) {
        return tr("%1%", Math.round(value))
    }

    // Zeitpunkt von snapper ("2026-12-11 12:41:13") in der Schreibweise der Sprache.
    function dateTime(text) {
        const date = new Date(String(text || "").replace(" ", "T"))
        return isNaN(date.getTime()) ? (text || "") : date.toLocaleString(locale, tr("d MMM yyyy, HH:mm"))
    }

    // Art eines Schnappschusses von snapper (single, pre, post).
    function snapshotType(type) {
        const names = { single: "manual", pre: "before", post: "after" }
        return names[type] ? tr(names[type]) : type
    }

    // Wert von Energieprofil oder CPU-Vorgabe (EPP) aus scintilla-power status; Unbekanntes bleibt.
    function powerValue(value) {
        const names = { "power-saver": "Power saver", "balanced": "Balanced", "performance": "Performance",
                        "power": "Power saver", "balance_power": "Mostly power saving",
                        "balance_performance": "Mostly performance", "default": "Default" }
        return names[value] ? tr(names[value]) : (value || "")
    }

    // Name eines Leistungsmodus von scintilla-power.
    function modeName(mode) {
        switch (mode) {
        case "power-saver": return tr("Power saver")
        case "balanced": return tr("Balanced")
        case "performance": return tr("Performance")
        case "gaming": return tr("Gaming")
        default: return tr("Unknown")
        }
    }
}
