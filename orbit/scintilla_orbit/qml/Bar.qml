import QtQuick

// Schmaler Füllbalken (value 0–1).
Rectangle {
    id: bar
    property real value: 0
    property color fillColor: Theme.accent

    implicitHeight: 6
    radius: height / 2
    color: Theme.alpha(Theme.overlay, 0.8)

    Rectangle {
        height: parent.height
        radius: parent.radius
        width: Math.max(height, parent.width * Math.max(0, Math.min(1, bar.value)))
        Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.darker(bar.fillColor, 1.25) }
            GradientStop { position: 1; color: bar.fillColor }
        }
    }
}
