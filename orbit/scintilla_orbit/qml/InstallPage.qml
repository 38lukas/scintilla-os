import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Bereiche von Scintilla OS auswählen und scintilla-install starten; der Ablauf läuft auf derselben Seite.
Item {
    id: root
    property var selected: []
    readonly property bool all: selected.length === 0
    readonly property bool idle: backend.actionRunning === ""

    // Schaltet einen Bereich an oder aus.
    function toggle(id) {
        const next = selected.slice()
        const at = next.indexOf(id)
        if (at >= 0) next.splice(at, 1); else next.push(id)
        selected = next
    }

    Flickable {
        id: page
        anchors.fill: parent
        contentHeight: column.implicitHeight + 56
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        opacity: runView.shown ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }

        ColumnLayout {
            id: column
            x: 28
            y: 28
            width: page.width - 56
            spacing: 18

            PageHeader {
                Layout.fillWidth: true
                title: Lang.tr("Install")
                subtitle: Lang.tr("Pick the areas to set up. Every area is safe to run again; finished steps are skipped.")
            }

            Card {
                Layout.fillWidth: true
                Layout.preferredHeight: grid.implicitHeight + allChip.height + 90
                CardTitle {
                    id: areasTitle
                    width: parent.width
                    title: Lang.tr("Areas")
                    extra: root.all ? Lang.tr("all areas, in fixed order") : Lang.tr("%1 selected", root.selected.length)
                }
                Chip {
                    id: allChip
                    anchors.top: areasTitle.bottom
                    anchors.topMargin: 14
                    width: 180
                    title: Lang.tr("All areas")
                    checked: root.all
                    onToggled: root.selected = []
                }
                GridLayout {
                    id: grid
                    anchors.top: allChip.bottom
                    anchors.topMargin: 14
                    width: parent.width
                    columns: width > 820 ? 3 : 2
                    rowSpacing: 10
                    columnSpacing: 10
                    Repeater {
                        model: backend.areas
                        delegate: Chip {
                            required property var modelData
                            Layout.fillWidth: true
                            title: Lang.tr(modelData.label)
                            detail: Lang.tr(modelData.text)
                            checked: root.selected.indexOf(modelData.id) >= 0
                            onToggled: root.toggle(modelData.id)
                        }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.preferredHeight: 92
                revealDelay: 120
                RowLayout {
                    anchors.fill: parent
                    spacing: 16
                    Column {
                        Layout.fillWidth: true
                        spacing: 4
                        OText {
                            width: parent.width
                            text: "scintilla-install " + (root.all ? "" : root.selected.join(" "))
                            mono: true
                            color: Theme.accentBright
                            font.pixelSize: 14
                        }
                        OText {
                            width: parent.width
                            text: Lang.tr("Runs right here. It offers a git pull first and asks for your password where sudo is needed.")
                            color: Theme.fgMuted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                    }
                    PillButton {
                        kind: "primary"
                        text: root.all ? Lang.tr("Install all") : Lang.tr("Install selected")
                        enabled: root.idle
                        onClicked: backend.runInstall(root.selected)
                    }
                }
            }

            // Getrennt und mit Rückfrage: setzt das Aussehen zurück, statt etwas einzurichten.
            Card {
                Layout.fillWidth: true
                Layout.preferredHeight: 92
                revealDelay: 180
                border.color: Theme.alpha(Theme.red, 0.25)
                RowLayout {
                    anchors.fill: parent
                    spacing: 16
                    Column {
                        Layout.fillWidth: true
                        spacing: 4
                        OText {
                            width: parent.width
                            text: Lang.tr("Reset theme")
                            color: Theme.red
                            font.pixelSize: 14
                            font.weight: Font.Bold
                        }
                        OText {
                            width: parent.width
                            text: Lang.tr("Back to Breeze Dark, the Breeze cursor and Plasma's default fonts. Packages and theme files stay.")
                            color: Theme.fgMuted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                    }
                    PillButton {
                        kind: "danger"
                        text: Lang.tr("Reset theme…")
                        enabled: root.idle
                        onClicked: resetDialog.open()
                    }
                }
            }
        }
    }

    ConsoleView {
        id: runView
        anchors.fill: parent
        anchors.margins: 28
        flow: "install"
    }

    ConfirmDialog {
        id: resetDialog
        danger: true
        title: Lang.tr("Reset the Scintilla look?")
        text: Lang.tr("Runs install.sh reset-theme: Breeze Dark, the Breeze cursor and Plasma's default fonts come back, only where Scintilla set them. Log out and back in afterwards.")
        confirmText: Lang.tr("Reset theme")
        onConfirmed: backend.resetTheme()
    }
}
