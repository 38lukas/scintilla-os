import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Übersicht: Begrüßung mit Uhr, Kacheln für System, GPU, Health, Updates, Snapshots, Leistungsmodus und Windows-Neustart.
Flickable {
    id: page
    property double now: Date.now()
    signal navigate(int index)

    readonly property var sys: backend.system
    readonly property var gpu: backend.gpu
    readonly property var health: backend.health
    readonly property var updates: backend.updates
    readonly property var snaps: backend.snapshots
    readonly property var power: backend.power
    readonly property bool idle: backend.actionRunning === ""

    contentHeight: column.implicitHeight + 56
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    // Begrüßung passend zur Tageszeit.
    function greeting() {
        const h = new Date(now).getHours()
        const part = h < 5 ? Lang.tr("Good night") : h < 12 ? Lang.tr("Good morning") : h < 18 ? Lang.tr("Good afternoon") : Lang.tr("Good evening")
        return backend.userName ? part + ", " + backend.userName : part
    }

    ColumnLayout {
        id: column
        x: 28
        y: 28
        width: page.width - 56
        spacing: 16

        // ── Hero ──
        Card {
            Layout.fillWidth: true
            Layout.preferredHeight: 148
            padding: 26

            ColumnLayout {
                anchors.left: parent.left
                anchors.right: clock.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                OText {
                    Layout.fillWidth: true
                    text: page.greeting()
                    font.pixelSize: 30
                    font.weight: Font.ExtraBold
                }
                OText {
                    Layout.fillWidth: true
                    text: [page.sys.hostname, page.sys.kernel ? "Kernel " + page.sys.kernel : "",
                           page.sys.plasma ? "Plasma " + page.sys.plasma : ""].filter(s => s).join("  ·  ")
                    color: Theme.fgMuted
                    font.pixelSize: 14
                }
                OText {
                    Layout.fillWidth: true
                    text: page.sys.uptime ? Lang.tr("Up for %1", Theme.duration(page.sys.uptime)) : ""
                    color: Theme.fgDim
                    font.pixelSize: 13
                }
            }

            Column {
                id: clock
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                OText {
                    anchors.right: parent.right
                    text: Qt.formatTime(new Date(page.now), "HH:mm")
                    mono: true
                    color: Theme.accentBright
                    font.pixelSize: 54
                    font.weight: Font.Light
                }
                OText {
                    anchors.right: parent.right
                    text: new Date(page.now).toLocaleDateString(Lang.locale, Lang.tr("dddd, d MMMM"))
                    color: Theme.fgMuted
                    font.pixelSize: 13
                }
            }
        }

        // ── System und GPU ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 214
            spacing: 16

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 2
                revealDelay: 80

                CardTitle {
                    id: sysTitle
                    width: parent.width
                    title: Lang.tr("System")
                    extra: page.sys.temp !== undefined && page.sys.temp !== null ? Math.round(page.sys.temp) + " °C" : ""
                    extraColor: (page.sys.temp || 0) >= 85 ? Theme.red : (page.sys.temp || 0) >= 70 ? Theme.yellow : Theme.fgMuted
                }

                RowLayout {
                    anchors.top: sysTitle.bottom
                    anchors.topMargin: 12
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    spacing: 22

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 6

                        RowLayout {
                            spacing: 8
                            OText {
                                text: Lang.percent(page.sys.cpu || 0)
                                mono: true
                                font.pixelSize: 30
                                font.weight: Font.DemiBold
                            }
                            OText {
                                text: "CPU"
                                color: Theme.fgDim
                                font.pixelSize: 12
                                Layout.alignment: Qt.AlignBottom
                                Layout.bottomMargin: 6
                            }
                        }
                        Sparkline {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 44
                            values: page.sys.cpuHistory || []
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            OText { text: "RAM"; color: Theme.fgDim; font.pixelSize: 12 }
                            Item { Layout.fillWidth: true }
                            OText {
                                text: Theme.bytes(page.sys.ramUsed) + " / " + Theme.bytes(page.sys.ramTotal)
                                mono: true
                                color: Theme.fgMuted
                                font.pixelSize: 12
                            }
                        }
                        Bar {
                            Layout.fillWidth: true
                            value: (page.sys.ramPercent || 0) / 100
                            fillColor: (page.sys.ramPercent || 0) > 90 ? Theme.yellow : Theme.accentBright
                        }
                        OText {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            readonly property var bat: page.sys.battery || {}
                            text: bat.present
                                  ? Lang.tr("Battery %1%", bat.percent) + (bat.plugged === true ? "  ·  " + Lang.tr("on AC power") : bat.plugged === false ? "  ·  " + Lang.tr("on battery") : "")
                                  : (bat.plugged === true ? Lang.tr("On AC power") : "")
                            color: bat.present && bat.percent <= 15 && bat.plugged === false ? Theme.red : Theme.fgMuted
                            font.pixelSize: 12
                        }
                    }

                    Repeater {
                        model: page.sys.disks || []
                        delegate: Ring {
                            required property var modelData
                            Layout.preferredWidth: 100
                            Layout.preferredHeight: 128
                            Layout.alignment: Qt.AlignVCenter
                            value: modelData.percent / 100
                            color: modelData.percent >= 95 ? Theme.red : modelData.percent >= 85 ? Theme.yellow : Theme.accent
                            label: Lang.percent(modelData.percent)
                            name: modelData.mount
                            caption: Lang.tr("%1 free", Theme.bytes(modelData.total - modelData.used))
                        }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                id: gpuCard
                revealDelay: 140

                readonly property color tone: page.gpu.state === "sleeping" ? Theme.blue
                                              : page.gpu.state === "active" ? Theme.accentBright : Theme.fgDim

                CardTitle {
                    id: gpuTitle
                    width: parent.width
                    title: Lang.tr("Nvidia GPU")
                    extra: page.gpu.driver ? Lang.tr("Driver %1", page.gpu.driver) : ""
                }

                ColumnLayout {
                    anchors.top: gpuTitle.bottom
                    anchors.topMargin: 16
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 10
                    RowLayout {
                        spacing: 12
                        StatusDot {
                            size: 14
                            color: gpuCard.tone
                            pulse: page.gpu.state === "active"
                        }
                        OText {
                            text: page.gpu.present ? (page.gpu.state === "sleeping" ? Lang.tr("Sleeping") : page.gpu.state === "active" ? Lang.tr("Active") : Lang.tr("Unknown"))
                                                   : Lang.tr("Not found")
                            font.pixelSize: 26
                            font.weight: Font.Bold
                            color: gpuCard.tone
                        }
                    }
                    OText {
                        Layout.fillWidth: true
                        text: page.gpu.present ? page.gpu.name : Lang.tr("No Nvidia graphics card in this system.")
                        color: Theme.fgMuted
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                    }
                    OText {
                        Layout.fillWidth: true
                        visible: page.gpu.present
                        text: page.gpu.state === "sleeping" ? Lang.tr("Powered down, saving battery.") : Lang.tr("In use or kept awake by a display.")
                        color: Theme.fgDim
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        // ── Health, Updates, Snapshots ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 204
            spacing: 16

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                revealDelay: 200
                CardTitle {
                    id: healthTitle
                    width: parent.width
                    title: Lang.tr("Health")
                    extra: page.health.running ? Lang.tr("checking…") : Lang.tr("checked %1", Theme.ago(page.health.checkedAt, page.now))
                }
                ColumnLayout {
                    anchors.top: healthTitle.bottom
                    anchors.topMargin: 14
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 10
                    RowLayout {
                        spacing: 18
                        Repeater {
                            model: ["OK", "WARN", "FAIL"]
                            delegate: Row {
                                required property string modelData
                                spacing: 7
                                StatusDot {
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: Theme.statusColor(parent.modelData)
                                }
                                OText {
                                    text: (page.health.counts || {})[parent.modelData] || 0
                                    mono: true
                                    font.pixelSize: 24
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                    }
                    Repeater {
                        id: problemLines
                        // Fehler vor Warnungen; mehr als zwei stehen als "+N weitere" in der zweiten Zeile.
                        readonly property var problems: (page.health.checks || []).filter(c => c.status === "FAIL")
                                                        .concat((page.health.checks || []).filter(c => c.status === "WARN"))
                        model: problems.slice(0, 2)
                        delegate: OText {
                            required property var modelData
                            required property int index
                            readonly property int more: index === 1 ? problemLines.problems.length - 2 : 0
                            Layout.fillWidth: true
                            text: Lang.out(modelData.name) + ": " + Lang.out(modelData.detail) + (more > 0 ? "  ·  " + Lang.tr("+%1 more", more) : "")
                            color: Theme.statusColor(modelData.status)
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                        }
                    }
                    OText {
                        Layout.fillWidth: true
                        visible: (page.health.warnings || 0) + (page.health.failures || 0) === 0
                        text: !page.health.available ? Lang.tr(page.health.reason)
                              : (page.health.checks || []).length ? Lang.tr("All checks passed.") : Lang.tr("No check yet.")
                        color: Theme.fgMuted
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.navigate(2)
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                revealDelay: 260
                CardTitle {
                    id: updTitle
                    width: parent.width
                    title: Lang.tr("Updates")
                    extra: page.updates.source === "checked now" ? "" : Lang.out(page.updates.source || "")
                }
                ColumnLayout {
                    anchors.top: updTitle.bottom
                    anchors.topMargin: 10
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 4
                    RowLayout {
                        spacing: 8
                        OText {
                            text: page.updates.known ? String(page.updates.total) : "–"
                            mono: true
                            font.pixelSize: 40
                            font.weight: Font.DemiBold
                            color: page.updates.total > 0 ? Theme.yellow : Theme.green
                        }
                        OText {
                            text: page.updates.total === 1 ? Lang.tr("package") : Lang.tr("packages")
                            color: Theme.fgDim
                            font.pixelSize: 13
                            Layout.alignment: Qt.AlignBottom
                            Layout.bottomMargin: 9
                        }
                    }
                    OText {
                        Layout.fillWidth: true
                        text: page.updates.known ? "pacman " + page.updates.pacman + "  ·  AUR " + page.updates.aur : Lang.tr("Unknown until the health check ran.")
                        mono: page.updates.known
                        color: Theme.fgMuted
                        font.pixelSize: 12
                    }
                    OText {
                        Layout.fillWidth: true
                        text: page.updates.commits > 0
                              ? (page.updates.commits === 1 ? Lang.tr("1 new Scintilla commit fetched") : Lang.tr("%1 new Scintilla commits fetched", page.updates.commits))
                              : page.updates.commits === 0 ? Lang.tr("Scintilla OS repo up to date (last fetch)") : Lang.tr("Scintilla OS repo: no upstream info")
                        color: page.updates.commits > 0 ? Theme.accentBright : Theme.fgDim
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.navigate(2)
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                id: snapCard
                revealDelay: 320
                readonly property var items: page.snaps.items || []
                CardTitle {
                    id: snapTitle
                    width: parent.width
                    title: Lang.tr("Snapshots")
                    extra: snapCard.items.length ? Lang.tr("%1 total", snapCard.items.length) : ""
                }
                ColumnLayout {
                    anchors.top: snapTitle.bottom
                    anchors.topMargin: 12
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 6
                    readonly property var newest: page.snaps.items && page.snaps.items.length ? page.snaps.items[0] : null
                    OText {
                        Layout.fillWidth: true
                        text: parent.newest ? "#" + parent.newest.number + "  " + Lang.out(parent.newest.description) : (page.snaps.loading ? Lang.tr("Loading…") : Lang.tr("No snapshots"))
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }
                    OText {
                        Layout.fillWidth: true
                        text: parent.newest ? Lang.dateTime(parent.newest.date) : Lang.tr(page.snaps.reason || "")
                        mono: !!parent.newest
                        color: Theme.fgMuted
                        font.pixelSize: 12
                        wrapMode: parent.newest ? Text.NoWrap : Text.Wrap
                        maximumLineCount: 3
                    }
                    // Kleine Zeitleiste der letzten Schnappschüsse.
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        Layout.topMargin: 6
                        visible: (page.snaps.items || []).length > 0
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 1
                            color: Theme.alpha(Theme.accent, 0.3)
                        }
                        Repeater {
                            model: (page.snaps.items || []).slice(0, 10).reverse()
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                readonly property int total: Math.min(10, (page.snaps.items || []).length)
                                x: total > 1 ? index * (parent.width - width) / (total - 1) : parent.width - width
                                anchors.verticalCenter: parent.verticalCenter
                                width: modelData.important ? 12 : 9
                                height: width
                                radius: width / 2
                                color: modelData.type === "single" ? Theme.accentBright : Theme.accentDark
                                border.width: 2
                                border.color: Theme.surface
                            }
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.navigate(3)
                }
            }
        }

        // ── Leistungsmodus und Windows ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(96, modeColumn.implicitHeight + 2 * modeCard.padding)
            spacing: 16

            Card {
                id: modeCard
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                revealDelay: 380
                readonly property bool gaming: page.power.gaming === true
                border.color: gaming ? Theme.alpha(Theme.accentBright, 0.6) : Theme.alpha(Theme.fg, 0.06)
                // Unter den Chips, damit deren Klick nicht zur Seite Gaming springt.
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.navigate(4)
                }
                RowLayout {
                    anchors.fill: parent
                    spacing: 14
                    Image {
                        source: "../assets/gaming.svg"
                        sourceSize: Qt.size(104, 104)
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 52
                    }
                    Column {
                        id: modeColumn
                        Layout.fillWidth: true
                        spacing: 2
                        OText {
                            width: parent.width
                            text: Lang.tr("Power mode").toUpperCase()
                            color: Theme.fgMuted
                            font.pixelSize: 11
                            font.letterSpacing: 1.6
                            font.weight: Font.Bold
                        }
                        OText {
                            width: parent.width
                            text: page.power.available ? Lang.modeName(page.power.mode) : Lang.tr("Not set up")
                            color: modeCard.gaming ? Theme.accentBright : Theme.fg
                            font.pixelSize: 20
                            font.weight: Font.Bold
                        }
                        OText {
                            width: parent.width
                            visible: !page.power.available || modeCard.gaming
                            text: !page.power.available ? Lang.tr("Run: bash install.sh apps") : Lang.tr("Until the next reboot")
                            color: Theme.fgDim
                            font.pixelSize: 12
                        }
                        // Direkt umschalten, ohne die Seite Gaming zu öffnen.
                        Flow {
                            width: parent.width
                            topPadding: 6
                            spacing: 6
                            visible: page.power.available
                            Repeater {
                                model: ["power-saver", "balanced", "performance", "gaming"]
                                delegate: Rectangle {
                                    id: modeChip
                                    required property string modelData
                                    readonly property bool current: page.power.mode === modelData
                                    readonly property bool pending: page.power.pending === modelData
                                    width: modeLabel.implicitWidth + 20
                                    height: 24
                                    radius: 12
                                    opacity: page.power.busy && !pending ? 0.45 : 1
                                    color: current || pending ? Theme.alpha(Theme.accent, 0.18)
                                           : Theme.alpha(Theme.fg, modeMouse.containsMouse ? 0.1 : 0.04)
                                    border.width: 1
                                    border.color: current ? Theme.alpha(Theme.accentBright, 0.7) : Theme.alpha(Theme.fg, 0.1)
                                    OText {
                                        id: modeLabel
                                        anchors.centerIn: parent
                                        text: modeChip.pending ? Lang.tr("Switching…") : Lang.modeName(modeChip.modelData)
                                        color: modeChip.current ? Theme.accentBright : Theme.fgMuted
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                    }
                                    MouseArea {
                                        id: modeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (!page.power.busy && !modeChip.current) backend.setPowerMode(modeChip.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 2
                revealDelay: 440
                RowLayout {
                    anchors.fill: parent
                    spacing: 14
                    Image {
                        source: "../assets/windows.svg"
                        sourceSize: Qt.size(104, 104)
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 52
                    }
                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        OText {
                            width: parent.width
                            text: Lang.tr("Reboot with Windows")
                            font.pixelSize: 18
                            font.weight: Font.Bold
                        }
                        OText {
                            width: parent.width
                            text: page.power.available ? Lang.tr("Starts Windows once. The start after that is Linux again.")
                                                       : Lang.tr("The helper scintilla-power is missing. Run: bash install.sh apps")
                            color: page.power.available ? Theme.fgMuted : Theme.yellow
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                        }
                    }
                    PillButton {
                        text: Lang.tr("Reboot…")
                        enabled: page.power.available && !page.power.busy
                        onClicked: windowsDialog.open()
                    }
                }
            }
        }
    }

    ConfirmDialog {
        id: windowsDialog
        danger: true
        title: Lang.tr("Reboot into Windows?")
        text: Lang.tr("The laptop restarts now and starts Windows once. After that it starts Linux again. Save your work first.")
              + (page.idle ? "" : "\n\n" + Lang.tr("Warning: %1 is still running and will be cut off.", backend.actionRunning))
        confirmText: Lang.tr("Reboot now")
        onConfirmed: backend.rebootWindows()
    }
}
