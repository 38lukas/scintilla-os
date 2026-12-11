import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Eingebettete Konsole eines Ablaufs: Kopfzeile (Titel, Status, Dauer), farbiges Log, Frage-Karte unten.
// Sichtbar, solange der Ablauf "flow" läuft oder sein Ergebnis noch angezeigt wird.
Item {
    id: view
    property string flow
    readonly property var term: backend.terminal
    readonly property bool shown: term.flow === flow && term.state !== "idle"
    readonly property bool running: term.state === "running"
    readonly property bool asking: running && (term.prompt.kind || "") !== ""
    property double now: Date.now()

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    transform: Translate {
        y: view.shown ? 0 : 18
        Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    }

    Component.onCompleted: term.setPalette(Theme.consolePalette)

    // Tippen ohne Klick: Das Freitextfeld bekommt den Fokus, wenn die Konsole erscheint oder eine Frage kommt
    // (beim Passwort nimmt ihn das Passwortfeld der Frage-Karte).
    readonly property string promptKind: term.prompt.kind || ""
    function focusInput() {
        if (shown && running && freeText.visible && promptKind !== "password") freeText.forceActiveFocus()
    }
    onShownChanged: focusInput()
    onPromptKindChanged: focusInput()

    Timer {
        interval: 1000
        running: view.running && view.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: view.now = Date.now()
    }

    // Dauer als m:ss.
    function elapsed() {
        if (!term.startedAt) return ""
        const end = view.running ? Math.max(view.now, term.startedAt) : term.finishedAt
        const s = Math.max(0, Math.floor((end - term.startedAt) / 1000))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    readonly property string statusText: {
        if (running) return term.cancelling ? Lang.tr("Cancelling…") : asking ? Lang.tr("Waiting for you") : Lang.tr("Running")
        if (term.state === "cancelled") return Lang.tr("Cancelled")
        if (term.state === "failed") return term.exitCode < 0 ? Lang.tr("Failed (signal %1)", -term.exitCode) : Lang.tr("Failed (exit %1)", term.exitCode)
        return term.flow === "update" && term.exitCode === 1 ? Lang.tr("Done · failures remain") : Lang.tr("Done")
    }
    readonly property color statusColor: running ? (asking ? Theme.yellow : Theme.accentBright)
                                         : term.state === "done" ? (term.exitCode === 0 ? Theme.green : Theme.yellow)
                                         : term.state === "cancelled" ? Theme.fgMuted : Theme.red

    Card {
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            spacing: 14

            // Kopfzeile.
            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                StatusDot {
                    color: view.statusColor
                    pulse: view.running
                    size: 10
                }
                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    OText {
                        width: parent.width
                        text: view.term.title
                        font.pixelSize: 20
                        font.weight: Font.ExtraBold
                    }
                    OText {
                        width: parent.width
                        text: view.term.command
                        mono: true
                        color: Theme.fgDim
                        font.pixelSize: 12
                    }
                }
                Column {
                    spacing: 2
                    OText {
                        anchors.right: parent.right
                        text: view.statusText
                        color: view.statusColor
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }
                    OText {
                        anchors.right: parent.right
                        text: view.elapsed()
                        mono: true
                        color: Theme.fgMuted
                        font.pixelSize: 12
                    }
                }
                PillButton {
                    text: Lang.tr("Copy")
                    onClicked: view.term.copyAll()
                }
                PillButton {
                    visible: view.running
                    enabled: !view.term.cancelling
                    kind: "danger"
                    text: Lang.tr("Stop")
                    onClicked: cancelDialog.open()
                }
                PillButton {
                    visible: !view.running
                    text: Lang.tr("Run again")
                    enabled: backend.actionRunning === ""
                    onClicked: view.term.rerun()
                }
                PillButton {
                    visible: !view.running
                    kind: "primary"
                    text: Lang.tr("Back")
                    onClicked: view.term.reset()
                }
            }

            // Log.
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: Theme.alpha(Theme.base, 0.6)
                border.width: 1
                border.color: Theme.alpha(Theme.fg, 0.06)

                Flickable {
                    id: flick
                    // Mitscrollen, solange der Nutzer nicht selbst nach oben gescrollt hat.
                    property bool follow: true
                    anchors.fill: parent
                    anchors.margins: 14
                    anchors.rightMargin: 6
                    contentWidth: width
                    contentHeight: log.contentHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    onMovementEnded: follow = atYEnd
                    onContentHeightChanged: if (follow) contentY = Math.max(0, contentHeight - height)
                    onHeightChanged: if (follow) contentY = Math.max(0, contentHeight - height)

                    TextEdit {
                        id: log
                        width: flick.width - 10
                        readOnly: true
                        selectByMouse: true
                        persistentSelection: true
                        textFormat: TextEdit.RichText
                        wrapMode: TextEdit.Wrap
                        text: view.term.html
                        color: Theme.fg
                        selectionColor: Theme.alpha(Theme.accent, 0.45)
                        selectedTextColor: Theme.fg
                        font.family: Theme.monoFont
                        font.pixelSize: 13
                    }
                }

                PillButton {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 14
                    visible: !flick.follow
                    text: Lang.tr("↓ Follow")
                    onClicked: {
                        flick.follow = true
                        flick.contentY = Math.max(0, flick.contentHeight - flick.height)
                    }
                }
            }

            PromptCard {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                prompt: view.running ? view.term.prompt : ({})
            }

            // Freitext als Rückfall für Fragen, die Orbit nicht erkennt.
            RowLayout {
                Layout.fillWidth: true
                visible: view.running
                spacing: 10
                OText {
                    text: "›"
                    color: Theme.accentBright
                    mono: true
                    font.pixelSize: 16
                }
                TextField {
                    id: freeText
                    Layout.fillWidth: true
                    placeholderText: Lang.tr("Type an answer and press Enter (empty: just Enter)")
                    placeholderTextColor: Theme.fgDim
                    color: Theme.fg
                    font.family: Theme.monoFont
                    font.pixelSize: 13
                    leftPadding: 12
                    background: Rectangle {
                        implicitHeight: 34
                        radius: 9
                        color: Theme.alpha(Theme.base, 0.5)
                        border.width: 1
                        border.color: freeText.activeFocus ? Theme.accent : Theme.alpha(Theme.fg, 0.08)
                    }
                    onAccepted: {
                        view.term.answer(text)
                        clear()
                    }
                }
                PillButton {
                    text: Lang.tr("Send")
                    onClicked: freeText.accepted()
                }
            }
        }
    }

    ConfirmDialog {
        id: cancelDialog
        danger: true
        title: Lang.tr("Stop %1?", view.term.title)
        text: Lang.tr("Orbit sends Ctrl+C to the script, like closing it in a terminal. Package managers stop cleanly; a step that is half done may need to run again.")
        confirmText: Lang.tr("Stop")
        onConfirmed: view.term.cancel()
    }
}
