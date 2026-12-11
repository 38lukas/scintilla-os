import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Ergebnis von scintilla-doctor: Zähler, Updates, alle Prüfungen, Aufräumen; der Update-Ablauf läuft eingebettet.
Item {
    id: root
    property double now: Date.now()
    // Addon Claude: Frage zu einer WARN/FAIL-Zeile, Main springt damit auf die Seite Claude.
    signal askClaude(string question)

    // Probleme zuerst: FAIL, WARN, NOTE, dann der Rest; innerhalb einer Gruppe bleibt die Reihenfolge des Doctors.
    function sorted(checks) {
        const rank = { FAIL: 0, WARN: 1, NOTE: 2 }
        return (checks || []).map((check, index) => ({ check: check, index: index }))
            .sort((a, b) => ((rank[a.check.status] ?? 3) - (rank[b.check.status] ?? 3)) || (a.index - b.index))
            .map(entry => entry.check)
    }

    Flickable {
        id: page
        anchors.fill: parent
        opacity: runView.shown ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
        readonly property double now: root.now
        readonly property var health: backend.health
        readonly property var updates: backend.updates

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
                title: Lang.tr("Update & Health")
                subtitle: page.health.running ? Lang.tr("Running scintilla-doctor… (read only, may take up to a minute)")
                          : (page.health.header ? page.health.header + "  ·  " : "") + Lang.tr("checked %1", Theme.ago(page.health.checkedAt, page.now))
                PillButton {
                    // Ohne offene Updates ist Neu prüfen der nächste sinnvolle Schritt.
                    kind: (page.updates.total || 0) > 0 ? "ghost" : "primary"
                    text: page.health.running ? Lang.tr("Checking…") : Lang.tr("Re-check")
                    enabled: !page.health.running && page.health.available !== false
                    onClicked: backend.recheckHealth()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 16
                Repeater {
                    model: [
                        { key: "OK", label: "Passed" }, { key: "NOTE", label: "Notes" },
                        { key: "WARN", label: "Warnings" }, { key: "FAIL", label: "Failures" },
                        { key: "UPD", label: "Updates" }
                    ]
                    delegate: Card {
                        id: stat
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 92
                        revealDelay: stat.index * 50
                        readonly property bool isUpdates: stat.modelData.key === "UPD"
                        readonly property int count: stat.isUpdates ? (page.updates.total || 0) : ((page.health.counts || {})[stat.modelData.key] || 0)
                        readonly property color tone: stat.isUpdates ? (stat.count > 0 ? Theme.yellow : Theme.green) : Theme.statusColor(stat.modelData.key)
                        Column {
                            spacing: 2
                            Row {
                                spacing: 8
                                StatusDot { anchors.verticalCenter: parent.verticalCenter; color: stat.tone }
                                OText { text: Lang.tr(stat.modelData.label); color: Theme.fgMuted; font.pixelSize: 12 }
                            }
                            OText {
                                text: stat.isUpdates && !page.updates.known ? "–" : String(stat.count)
                                mono: true
                                font.pixelSize: 30
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }

            // Zusammenfassung der Updates und Start des eingebetteten Update-Ablaufs.
            Card {
                Layout.fillWidth: true
                Layout.preferredHeight: 128
                revealDelay: 160
                CardTitle {
                    id: updatesTitle
                    width: parent.width
                    title: Lang.tr("Updates")
                    // "checked now" stünde doppelt neben "geprüft: vor …" oben.
                    extra: !page.updates.known ? Lang.tr("not checked yet") : page.updates.source === "checked now" ? "" : Lang.out(page.updates.source || "")
                }
                RowLayout {
                    anchors.top: updatesTitle.bottom
                    anchors.topMargin: 12
                    width: parent.width
                    spacing: 28
                    Repeater {
                        model: [
                            { label: "Packages", value: page.updates.known ? String(page.updates.pacman || 0) : "–" },
                            { label: "AUR", value: page.updates.known ? String(page.updates.aur || 0) : "–" },
                            { label: "Scintilla commits", value: (page.updates.commits ?? -1) < 0 ? "–" : String(page.updates.commits) }
                        ]
                        delegate: Column {
                            required property var modelData
                            spacing: 2
                            OText { text: Lang.tr(parent.modelData.label); color: Theme.fgMuted; font.pixelSize: 12 }
                            OText {
                                text: parent.modelData.value
                                mono: true
                                color: parent.modelData.value !== "0" && parent.modelData.value !== "–" ? Theme.yellow : Theme.fg
                                font.pixelSize: 24
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                    OText {
                        Layout.fillWidth: true
                        text: Lang.tr("Runs scintilla-doctor --app here: all checks, then the update list with a choice, clean up, re-check.")
                        color: Theme.fgMuted
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                    }
                    PillButton {
                        kind: (page.updates.total || 0) > 0 ? "primary" : "ghost"
                        text: Lang.tr("Run update")
                        enabled: backend.actionRunning === ""
                        onClicked: backend.runUpdate()
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.preferredHeight: checks.implicitHeight + 70
                revealDelay: 200
                CardTitle {
                    id: checksTitle
                    width: parent.width
                    title: Lang.tr("Checks")
                    extra: page.health.available === false ? "" : Lang.tr("%1 checks", (page.health.checks || []).length)
                }
                Column {
                    id: checks
                    anchors.top: checksTitle.bottom
                    anchors.topMargin: 12
                    width: parent.width
                    spacing: 2
                    OText {
                        visible: (page.health.checks || []).length === 0
                        width: parent.width
                        text: page.health.available === false ? Lang.tr(page.health.reason)
                              : page.health.running ? Lang.tr("The first check is running…") : Lang.tr("No check yet. Press Re-check.")
                        color: Theme.fgMuted
                        wrapMode: Text.Wrap
                    }
                    Repeater {
                        model: root.sorted(page.health.checks)
                        delegate: Rectangle {
                            required property var modelData
                            width: checks.width
                            height: Math.max(36, detail.implicitHeight + 16)
                            radius: 8
                            color: modelData.status === "FAIL" ? Theme.alpha(Theme.red, 0.08)
                                   : modelData.status === "WARN" ? Theme.alpha(Theme.yellow, 0.06) : "transparent"
                            StatusDot {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                size: 8
                                color: Theme.statusColor(parent.modelData.status)
                            }
                            OText {
                                id: name
                                x: 32
                                width: 130
                                anchors.verticalCenter: parent.verticalCenter
                                text: Lang.out(parent.modelData.name)
                                font.weight: Font.Bold
                                font.pixelSize: 13
                            }
                            PillButton {
                                id: ask
                                anchors.right: parent.right
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                visible: backend.claudeEnabled && (parent.modelData.status === "WARN" || parent.modelData.status === "FAIL")
                                text: Lang.tr("Ask Claude")
                                onClicked: root.askClaude(Lang.tr("scintilla-doctor reports %1: %2. What does it mean and how do I fix it?",
                                                                  Lang.out(parent.modelData.name), Lang.out(parent.modelData.detail)))
                            }
                            OText {
                                id: detail
                                anchors.left: name.right
                                anchors.right: ask.visible ? ask.left : parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: Lang.out(parent.modelData.detail)
                                color: parent.modelData.status === "OK" || parent.modelData.status === "SKIP" ? Theme.fgMuted : Theme.statusColor(parent.modelData.status)
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                            }
                        }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.preferredHeight: clean.implicitHeight + 70
                revealDelay: 260
                visible: (page.health.checks || []).length > 0
                CardTitle {
                    id: cleanTitle
                    width: parent.width
                    title: Lang.tr("Clean up")
                    extra: Lang.out((page.health.clean || {}).summary || "")
                }
                Column {
                    id: clean
                    anchors.top: cleanTitle.bottom
                    anchors.topMargin: 12
                    width: parent.width
                    spacing: 6
                    OText {
                        visible: ((page.health.clean || {}).items || []).length === 0
                        text: Lang.tr("Nothing worth cleaning up.")
                        color: Theme.fgMuted
                    }
                    Repeater {
                        model: (page.health.clean || {}).items || []
                        delegate: Row {
                            required property var modelData
                            spacing: 14
                            OText { width: 130; text: Lang.out(parent.modelData.group); font.weight: Font.Bold; font.pixelSize: 13 }
                            OText { width: 80; text: Lang.out(parent.modelData.size); mono: true; color: Theme.yellow; font.pixelSize: 13 }
                            OText { width: clean.width - 250; text: Lang.out(parent.modelData.text); color: Theme.fgMuted; font.pixelSize: 13 }
                        }
                    }
                }
            }
        }
    }

    ConsoleView {
        id: runView
        anchors.fill: parent
        anchors.margins: 28
        flow: "update"
    }
}
