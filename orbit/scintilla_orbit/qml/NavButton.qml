import QtQuick

// Eintrag der linken Navigation mit Leuchtbalken für die aktive Seite.
Item {
    id: nav
    property string text
    property url icon
    property bool active: false
    property string badge: ""
    property color badgeColor: Theme.yellow
    signal clicked

    readonly property bool hovered: mouse.containsMouse
    implicitHeight: 46

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        radius: 11
        color: nav.active ? Theme.alpha(Theme.accent, 0.14) : Theme.alpha(Theme.fg, nav.hovered ? 0.05 : 0)
        Behavior on color { ColorAnimation { duration: 160 } }
    }

    Rectangle {
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: nav.active ? 22 : 0
        radius: 2
        color: Theme.accentBright
        Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }

    Image {
        id: glyph
        x: 22
        anchors.verticalCenter: parent.verticalCenter
        source: nav.icon
        width: 26
        height: 26
        sourceSize: Qt.size(52, 52)
        opacity: nav.active || nav.hovered ? 1 : 0.7
    }

    OText {
        anchors.left: glyph.right
        anchors.leftMargin: 12
        anchors.right: badgeBox.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: nav.text
        color: nav.active ? Theme.fg : Theme.fgMuted
        font.pixelSize: 14
        font.weight: nav.active ? Font.Bold : Font.Medium
    }

    Rectangle {
        id: badgeBox
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.verticalCenter: parent.verticalCenter
        visible: nav.badge !== ""
        width: Math.max(20, badgeText.implicitWidth + 12)
        height: 20
        radius: 10
        color: Theme.alpha(nav.badgeColor, 0.18)
        OText {
            id: badgeText
            anchors.centerIn: parent
            text: nav.badge
            mono: true
            color: nav.badgeColor
            font.pixelSize: 11
            font.weight: Font.Bold
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: nav.clicked()
    }
}
