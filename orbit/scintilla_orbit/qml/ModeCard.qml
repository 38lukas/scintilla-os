import QtQuick

// Karte für einen Leistungsmodus: Titel, kurze Beschreibung, hervorgehoben, wenn aktiv; "special" glüht stärker.
Item {
    id: card
    property string title
    property string detail
    property bool active: false
    property bool special: false
    // Der Wechsel zu diesem Modus läuft gerade.
    property bool pending: false
    signal clicked

    readonly property bool hovered: mouse.containsMouse && enabled
    readonly property color tone: special ? Theme.accentBright : Theme.accent
    implicitHeight: 148
    opacity: enabled || active ? 1 : 0.5
    scale: mouse.pressed ? 0.98 : (hovered ? 1.02 : 1)
    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    // Glühen: mehrere weiche Ringe statt Shader, damit es überall gleich aussieht.
    Repeater {
        model: 4
        delegate: Rectangle {
            required property int index
            anchors.fill: parent
            anchors.margins: -(index + 1) * 4
            radius: Theme.radius + (index + 1) * 4
            color: "transparent"
            border.width: 4
            border.color: Theme.alpha(card.tone, (card.special ? 0.22 : 0.12) - index * (card.special ? 0.05 : 0.028))
            opacity: card.active && card.special ? 1 : card.hovered ? 0.8 : 0
            Behavior on opacity { NumberAnimation { duration: 240 } }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: card.active ? Theme.alpha(card.tone, card.special ? 0.24 : 0.16) : Theme.alpha(Theme.surface, card.hovered ? 0.9 : 0.72)
        border.width: card.active ? 2 : 1
        border.color: card.active ? Theme.alpha(card.tone, 0.9) : Theme.alpha(Theme.fg, card.hovered ? 0.16 : 0.07)
        Behavior on color { ColorAnimation { duration: 200 } }
        Behavior on border.color { ColorAnimation { duration: 200 } }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 8
        Row {
            spacing: 8
            height: 14
            StatusDot {
                anchors.verticalCenter: parent.verticalCenter
                size: 8
                color: card.active || card.pending ? card.tone : Theme.fgDim
                pulse: card.pending || (card.active && card.special)
            }
            OText {
                anchors.verticalCenter: parent.verticalCenter
                text: (card.pending ? Lang.tr("Switching…") : card.active ? Lang.tr("Active") : "").toUpperCase()
                color: card.tone
                font.pixelSize: 11
                font.letterSpacing: 1.6
                font.weight: Font.Bold
            }
        }
        OText {
            width: parent.width
            text: card.title
            color: card.active ? card.tone : Theme.fg
            font.pixelSize: 20
            font.weight: Font.ExtraBold
        }
        OText {
            width: parent.width
            text: card.detail
            color: Theme.fgMuted
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: 3
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
    }
}
