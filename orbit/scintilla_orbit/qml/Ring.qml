import QtQuick
import QtQuick.Shapes

// Fortschrittsring (value 0–1): Wert und Name in der Mitte, Zusatz darunter.
Item {
    id: ring
    property real value: 0
    property color color: Theme.accent
    property real thickness: 7
    property string label: ""
    property string name: ""
    property string caption: ""

    property real shown: 0
    Behavior on shown { NumberAnimation { duration: 1100; easing.type: Easing.OutCubic } }
    onValueChanged: shown = Math.max(0, Math.min(1, value))
    Component.onCompleted: shown = Math.max(0, Math.min(1, value))

    implicitWidth: 92
    implicitHeight: 92 + 22

    Shape {
        id: shape
        width: ring.width
        height: ring.width
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: Theme.alpha(Theme.overlay, 0.9)
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.width / 2; centerY: ring.width / 2
                radiusX: ring.width / 2 - ring.thickness / 2; radiusY: radiusX
                startAngle: -90; sweepAngle: 360
            }
        }
        ShapePath {
            strokeColor: ring.color
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.width / 2; centerY: ring.width / 2
                radiusX: ring.width / 2 - ring.thickness / 2; radiusY: radiusX
                startAngle: -90; sweepAngle: 360 * ring.shown
            }
        }
    }

    Column {
        anchors.centerIn: shape
        spacing: 0
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.label
            color: Theme.fg
            font.family: Theme.monoFont
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.name
            color: Theme.fgDim
            font.family: Theme.uiFont
            font.pixelSize: 11
        }
    }

    Text {
        anchors.top: shape.bottom
        anchors.topMargin: 6
        anchors.horizontalCenter: shape.horizontalCenter
        text: ring.caption
        color: Theme.fgMuted
        font.family: Theme.uiFont
        font.pixelSize: 11
    }
}
