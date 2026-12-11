import QtQuick
import QtQuick.Layouts

// Kopfzeile einer Karte: kleiner Titel in Großbuchstaben, rechts ein Zusatz.
RowLayout {
    property string title
    property string extra: ""
    property color extraColor: Theme.fgDim

    spacing: 8
    OText {
        text: parent.title.toUpperCase()
        color: Theme.fgMuted
        font.pixelSize: 11
        font.letterSpacing: 1.6
        font.weight: Font.Bold
        Layout.fillWidth: true
    }
    OText {
        text: parent.extra
        visible: text !== ""
        color: parent.extraColor
        font.pixelSize: 12
    }
}
