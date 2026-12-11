import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Snapper-Schnappschüsse von / als Zeitleiste; anlegen und zurückspielen über scintilla-snapshot, eingebettet.
Item {
    id: root

    Flickable {
        id: page
        anchors.fill: parent
        opacity: runView.shown ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
        readonly property var snaps: backend.snapshots
        readonly property bool idle: backend.actionRunning === ""
        property int restoreNumber: 0

        contentHeight: column.implicitHeight + 56
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout {
            id: column
            x: 28
            y: 28
            width: page.width - 56
            spacing: 18

            PageHeader {
                Layout.fillWidth: true
                title: Lang.tr("Snapshots")
                subtitle: Lang.tr("Snapper keeps snapshots of / before every package update. A restore keeps your current system as @old-<date>.")
                PillButton {
                    text: Lang.tr("Refresh")
                    onClicked: backend.refreshSnapshots()
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.preferredHeight: 84
                RowLayout {
                    anchors.fill: parent
                    spacing: 14
                    TextField {
                        id: description
                        Layout.fillWidth: true
                        placeholderText: Lang.tr("Description (optional), e.g. Before driver update")
                        placeholderTextColor: Theme.fgDim
                        color: Theme.fg
                        font.family: Theme.uiFont
                        font.pixelSize: 14
                        selectByMouse: true
                        leftPadding: 14
                        background: Rectangle {
                            implicitHeight: 40
                            radius: 10
                            color: Theme.alpha(Theme.base, 0.6)
                            border.width: 1
                            border.color: description.activeFocus ? Theme.accent : Theme.alpha(Theme.fg, 0.1)
                        }
                        onAccepted: create.clicked()
                    }
                    PillButton {
                        id: create
                        kind: "primary"
                        text: Lang.tr("Create snapshot")
                        enabled: page.idle
                        onClicked: {
                            backend.createSnapshot(description.text)
                            description.clear()
                        }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.preferredHeight: timeline.implicitHeight + 70
                revealDelay: 120
                CardTitle {
                    id: timelineTitle
                    width: parent.width
                    title: Lang.tr("Timeline")
                    extra: (page.snaps.items || []).length ? Lang.tr("%1 snapshots, newest first", (page.snaps.items || []).length) : ""
                }
                Column {
                    id: timeline
                    anchors.top: timelineTitle.bottom
                    anchors.topMargin: 14
                    width: parent.width

                    // Leerzustand ohne Snapper oder ohne Rechte.
                    Column {
                        width: parent.width
                        visible: (page.snaps.items || []).length === 0
                        spacing: 8
                        topPadding: 10
                        bottomPadding: 10
                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter
                            source: "../assets/snapshot.svg"
                            sourceSize: Qt.size(112, 112)
                            width: 56
                            height: 56
                            opacity: 0.6
                        }
                        OText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: page.snaps.loading ? Lang.tr("Loading snapshots…") : page.snaps.available ? Lang.tr("No snapshots yet.") : Lang.tr("Snapshots unavailable")
                            font.pixelSize: 16
                            font.weight: Font.Bold
                        }
                        OText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: page.snaps.available ? Lang.tr("Create the first one above.") : Lang.tr(page.snaps.reason || "")
                            color: Theme.fgMuted
                            wrapMode: Text.Wrap
                        }
                    }

                    Repeater {
                        model: page.snaps.items || []
                        delegate: Item {
                            id: entry
                            required property var modelData
                            required property int index
                            readonly property bool last: index === (page.snaps.items || []).length - 1
                            readonly property bool manual: modelData.type === "single"
                            width: timeline.width
                            height: 62

                            // Linie und Knoten der Zeitleiste.
                            Rectangle {
                                x: 15
                                y: entry.index === 0 ? entry.height / 2 : 0
                                width: 2
                                height: entry.index === 0 && entry.last ? 0 : entry.index === 0 || entry.last ? entry.height / 2 : entry.height
                                color: Theme.alpha(Theme.accent, 0.25)
                            }
                            Rectangle {
                                x: 16 - width / 2
                                anchors.verticalCenter: parent.verticalCenter
                                width: entry.modelData.important ? 16 : 12
                                height: width
                                radius: width / 2
                                color: entry.manual ? Theme.accentBright : Theme.accentDark
                                border.width: 3
                                border.color: Theme.surface
                            }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: 36
                                anchors.topMargin: 3
                                anchors.bottomMargin: 3
                                radius: 10
                                color: rowMouse.containsMouse ? Theme.alpha(Theme.fg, 0.04) : "transparent"
                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.NoButton
                                }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 14
                                    OText {
                                        text: "#" + entry.modelData.number
                                        mono: true
                                        color: Theme.accentBright
                                        font.pixelSize: 15
                                        font.weight: Font.Bold
                                        Layout.preferredWidth: 52
                                    }
                                    Column {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        OText {
                                            width: parent.width
                                            text: Lang.out(entry.modelData.description) || (entry.manual ? Lang.tr("Manual snapshot") : Lang.tr("Automatic snapshot"))
                                            font.pixelSize: 14
                                            font.weight: Font.Bold
                                        }
                                        OText {
                                            width: parent.width
                                            text: Lang.dateTime(entry.modelData.date)
                                            mono: true
                                            color: Theme.fgDim
                                            font.pixelSize: 12
                                        }
                                    }
                                    Rectangle {
                                        implicitWidth: typeText.implicitWidth + 16
                                        implicitHeight: 22
                                        radius: 11
                                        color: Theme.alpha(entry.manual ? Theme.accent : Theme.fgDim, 0.14)
                                        OText {
                                            id: typeText
                                            anchors.centerIn: parent
                                            text: entry.modelData.important ? Lang.tr("%1 · important", Lang.snapshotType(entry.modelData.type)) : Lang.snapshotType(entry.modelData.type)
                                            color: entry.manual ? Theme.accentBright : Theme.fgMuted
                                            font.pixelSize: 11
                                        }
                                    }
                                    PillButton {
                                        id: restoreButton
                                        text: Lang.tr("Restore")
                                        kind: "danger"
                                        enabled: page.idle
                                        opacity: !restoreButton.enabled ? 0.4 : rowMouse.containsMouse || restoreButton.hovered ? 1 : 0.55
                                        onClicked: {
                                            page.restoreNumber = entry.modelData.number
                                            confirm.open()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        ConfirmDialog {
            id: confirm
            danger: true
            title: Lang.tr("Restore snapshot #%1?", page.restoreNumber)
            text: Lang.tr("scintilla-snapshot runs here, shows exactly what will happen and asks again before changing anything. Your current system is kept as @old-<date>. Reboot afterwards.")
            confirmText: Lang.tr("Continue")
            onConfirmed: backend.restoreSnapshot(page.restoreNumber)
        }
    }

    ConsoleView {
        id: runView
        anchors.fill: parent
        anchors.margins: 28
        flow: "snapshot"
    }
}
