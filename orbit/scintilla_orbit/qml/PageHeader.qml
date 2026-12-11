import QtQuick
import QtQuick.Layouts

// Seitentitel mit Untertitel; rechts Platz für Knöpfe.
RowLayout {
    id: header
    property string title
    property string subtitle
    default property alias actions: tools.data

    spacing: 12
    Column {
        Layout.fillWidth: true
        spacing: 4
        OText {
            width: parent.width
            text: header.title
            font.pixelSize: 28
            font.weight: Font.ExtraBold
        }
        OText {
            width: parent.width
            text: header.subtitle
            color: Theme.fgMuted
            font.pixelSize: 14
            wrapMode: Text.Wrap
        }
    }
    Row {
        id: tools
        spacing: 10
        Layout.alignment: Qt.AlignVCenter
    }
}
