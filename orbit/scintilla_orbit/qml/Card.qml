import QtQuick

// Glas-Karte: halbtransparente Fläche, heller Frostrand oben, sanftes Einblenden.
Rectangle {
    id: card

    // Verzögerung des Einblendens in ms, für gestaffelte Kacheln.
    property int revealDelay: 0

    default property alias content: inner.data
    property real padding: 18

    radius: Theme.radius
    color: Theme.alpha(Theme.surface, 0.72)
    border.width: 1
    border.color: Theme.alpha(Theme.fg, 0.06)
    opacity: 0
    transform: Translate { id: shift; y: 14 }

    // Frostkante oben.
    Rectangle {
        x: card.radius
        y: 0
        width: card.width - 2 * card.radius
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.alpha(Theme.accentBright, 0.45) }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    // Leichter Schimmer im oberen Drittel.
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: card.radius - 1
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.alpha(Theme.fg, 0.035) }
            GradientStop { position: 0.4; color: "transparent" }
        }
    }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: card.padding
    }

    SequentialAnimation {
        running: true
        PauseAnimation { duration: card.revealDelay }
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: 520; easing.type: Easing.OutCubic }
            NumberAnimation { target: shift; property: "y"; to: 0; duration: 620; easing.type: Easing.OutCubic }
        }
    }
}
