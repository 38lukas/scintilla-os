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
