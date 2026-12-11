import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Rückfrage im Scintilla-Stil (Glas-Karte über abgedunkeltem Fenster).
Popup {
    id: dialog
    property string title
    property string text
    property string confirmText: "OK"
    property bool danger: false
    signal confirmed

    // Schließt die Rückfrage und meldet die Bestätigung.
    function accept() {
        close()
        confirmed()
    }

    anchors.centerIn: Overlay.overlay
    width: 460
    modal: true
    focus: true
    padding: 24
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    Overlay.modal: Rectangle { color: Theme.alpha(Theme.base, 0.7) }

    background: Rectangle {
        radius: Theme.radius
        color: Theme.alpha(Theme.surface, 0.96)
        border.width: 1
        border.color: Theme.alpha(dialog.danger ? Theme.red : Theme.accent, 0.35)
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180 }
        NumberAnimation { property: "scale"; from: 0.95; to: 1; duration: 220; easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 140 }
    }

    contentItem: ColumnLayout {
        spacing: 14
        // Enter bestätigt nur harmlose Rückfragen; bei danger muss man den Knopf bewusst drücken.
        Shortcut {
            sequences: ["Return", "Enter"]
            enabled: dialog.opened && !dialog.danger
            onActivated: dialog.accept()
        }
        OText {
            Layout.fillWidth: true
            text: dialog.title
            font.pixelSize: 20
            font.weight: Font.ExtraBold
        }
        OText {
            Layout.fillWidth: true
            text: dialog.text
            color: Theme.fgMuted
            wrapMode: Text.Wrap
            elide: Text.ElideNone
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: 6
            spacing: 10
            PillButton {
                text: Lang.tr("Cancel")
                onClicked: dialog.close()
            }
            PillButton {
                kind: dialog.danger ? "danger" : "primary"
                text: dialog.confirmText
                onClicked: dialog.accept()
            }
        }
    }
}
