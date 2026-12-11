import QtQuick

// Farbiger Statuspunkt mit weichem Schein; pulsiert auf Wunsch.
Item {
    id: dot
    property color color: Theme.green
    property bool pulse: false
    property real size: 10

    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.centerIn: parent
        width: dot.size * 2.2
        height: width
        radius: width / 2
        color: Theme.alpha(dot.color, 0.18)
        SequentialAnimation on opacity {
            running: dot.pulse
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.2; duration: 900; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.2; to: 1; duration: 900; easing.type: Easing.InOutSine }
        }
    }
    Rectangle {
        anchors.centerIn: parent
        width: dot.size
        height: width
        radius: width / 2
        color: dot.color
    }
}
