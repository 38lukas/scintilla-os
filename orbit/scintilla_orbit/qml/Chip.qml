import QtQuick

// Auswahl-Chip für Bereiche: Titel, Beschreibung, an/aus.
Rectangle {
    id: chip
    property string title
    property string detail: ""
    property bool checked: false
    signal toggled

    readonly property bool hovered: mouse.containsMouse

    implicitHeight: detail ? 76 : 38
    radius: detail ? 12 : height / 2
    color: checked ? Theme.alpha(Theme.accent, 0.16) : Theme.alpha(Theme.surface, hovered ? 0.9 : 0.6)
    border.width: 1
    border.color: checked ? Theme.alpha(Theme.accentBright, 0.75) : Theme.alpha(Theme.fg, hovered ? 0.16 : 0.07)
    Behavior on color { ColorAnimation { duration: 160 } }
    Behavior on border.color { ColorAnimation { duration: 160 } }

    Rectangle {
        id: box
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        radius: 5
        color: chip.checked ? Theme.accent : "transparent"
        border.width: chip.checked ? 0 : 1.5
        border.color: Theme.fgDim
        Behavior on color { ColorAnimation { duration: 160 } }

        Text {
            anchors.centerIn: parent
            text: "✓"
            visible: chip.checked
            color: Theme.base
            font.pixelSize: 12
            font.bold: true
        }
    }

    Column {
        anchors.left: box.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        OText {
            width: parent.width
            text: chip.title
            font.pixelSize: 14
            font.weight: Font.Bold
            color: chip.checked ? Theme.accentBright : Theme.fg
        }
        OText {
            width: parent.width
            visible: chip.detail !== ""
            text: chip.detail
            color: Theme.fgMuted
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.toggled()
    }
}
