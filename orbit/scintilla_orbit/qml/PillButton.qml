import QtQuick

// Kleiner Knopf; kind: "primary", "ghost" oder "danger".
Rectangle {
    id: pill
    property string text
    property string kind: "ghost"
    signal clicked

    readonly property color tone: kind === "danger" ? Theme.red : Theme.accent
    readonly property bool hovered: mouse.containsMouse && enabled

    implicitWidth: label.implicitWidth + 32
    implicitHeight: 34
    radius: height / 2
    opacity: enabled ? 1 : 0.4
    color: kind === "primary" ? Theme.alpha(tone, hovered ? 1 : 0.88) : Theme.alpha(tone, hovered ? 0.2 : 0.08)
    border.width: kind === "primary" ? 0 : 1
    border.color: Theme.alpha(tone, hovered ? 0.7 : 0.35)
    Behavior on color { ColorAnimation { duration: 160 } }

    OText {
        id: label
        anchors.centerIn: parent
        text: pill.text
        color: pill.kind === "primary" ? Theme.base : pill.tone
        font.pixelSize: 13
        font.weight: Font.Bold
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.clicked()
    }
}
