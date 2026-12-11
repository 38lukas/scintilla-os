import QtQuick

// Text in der Oberflächenschrift; mono: true für Zahlen.
Text {
    property bool mono: false
    color: Theme.fg
    font.family: mono ? Theme.monoFont : Theme.uiFont
    font.pixelSize: 14
    elide: Text.ElideRight
}
