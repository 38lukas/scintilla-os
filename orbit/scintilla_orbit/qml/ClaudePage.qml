import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Addon Claude: Chat mit Claude Code, der den Systemzustand mitschickt; vorgeschlagene Befehle laufen erst
// nach Bestätigung in der eingebetteten Konsole.
Item {
    id: root
    property bool active: false
    readonly property var chat: backend.claude
    readonly property bool empty: chat.messages.length === 0 && chat.streaming.length === 0
    property bool showContext: false
    property string contextText: ""
    property string pendingCommand: ""

    onActiveChanged: if (active) input.forceActiveFocus()

    // Schickt die Eingabe ab.
    function send(text) {
        if (text.trim() === "" || chat.busy) return
        chat.send(text)
        chat.draft = ""
        input.text = ""
    }

    // Fragt vor dem Ausführen eines Befehls nach.
    function askRun(command) {
        root.pendingCommand = command
        runDialog.open()
    }

    Connections {
        target: root.chat
        function onDraftChanged() {
            if (root.chat.draft !== "") {
                input.text = root.chat.draft
                input.forceActiveFocus()
            }
        }
    }

    ColumnLayout {
        id: page
        anchors.fill: parent
        anchors.margins: 28
        spacing: 16
        opacity: runView.shown ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }

        PageHeader {
            Layout.fillWidth: true
            title: "Claude"
            subtitle: Lang.tr("Ask Claude Code about your system. It only reads; commands run only after you confirm.")
            PillButton {
                text: Lang.tr("New chat")
                enabled: !root.empty || root.chat.busy
                onClicked: root.chat.newChat()
            }
        }

        Card {
            Layout.fillWidth: true
            Layout.fillHeight: true
            padding: 0

            Flickable {
                id: flick
                property bool follow: true
                anchors.fill: parent
                anchors.margins: 18
                anchors.rightMargin: 8
                contentWidth: width
                contentHeight: thread.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                onMovementEnded: follow = atYEnd
                onContentHeightChanged: if (follow) contentY = Math.max(0, contentHeight - height)

                ColumnLayout {
                    id: thread
                    width: flick.width - 12
                    spacing: 12

                    // Leerer Chat: Begrüßung und Vorschläge aus dem aktuellen Zustand.
                    Column {
                        Layout.fillWidth: true
                        Layout.topMargin: 24
                        visible: root.empty
                        spacing: 14
                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter
                            source: "../assets/claude.svg"
                            sourceSize: Qt.size(112, 112)
                            width: 56
                            height: 56
                        }
                        OText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: Lang.tr("What do you want to know about your system?")
                            font.pixelSize: 18
                            font.weight: Font.Bold
                        }
                        Flow {
                            width: parent.width
                            spacing: 10
                            // Zentriert: Breite der Knöpfe bestimmt den Rand.
                            leftPadding: Math.max(0, (width - childrenRect.width) / 2)
                            Repeater {
                                model: root.chat.suggestions
                                delegate: PillButton {
                                    required property var modelData
                                    text: Lang.tr(modelData)
                                    onClicked: root.send(Lang.tr(modelData))
                                }
                            }
                        }
                    }

                    Repeater {
                        model: root.chat.messages
                        delegate: Loader {
                            required property var modelData
                            Layout.fillWidth: true
                            sourceComponent: modelData.role === "user" ? userBubble
                                             : modelData.role === "assistant" ? answer
                                             : modelData.role === "tool" ? toolLine : notice
                            onLoaded: item.entry = modelData
                        }
                    }

                    // Antwort, die gerade geschrieben wird.
                    Loader {
                        Layout.fillWidth: true
                        active: root.chat.streaming.length > 0
                        visible: active
                        sourceComponent: answer
                        onLoaded: item.entry = Qt.binding(() => ({ role: "assistant", parts: root.chat.streaming }))
                    }

                    Row {
                        visible: root.chat.busy && root.chat.streaming.length === 0
                        spacing: 10
                        StatusDot { anchors.verticalCenter: parent.verticalCenter; color: Theme.accentBright; pulse: true; size: 8 }
                        OText { text: Lang.tr("Claude is thinking…"); color: Theme.fgMuted; font.pixelSize: 13 }
                    }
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

        // Hinweis auf den mitgeschickten Zustand, aufklappbar.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            Row {
                spacing: 8
                StatusDot { anchors.verticalCenter: parent.verticalCenter; color: Theme.blue; size: 7 }
                OText {
                    text: Lang.tr("System state is sent along")
                    color: Theme.fgMuted
                    font.pixelSize: 12
                }
                OText {
                    text: root.showContext ? Lang.tr("Hide") : Lang.tr("Show what is sent")
                    color: Theme.accentBright
                    font.pixelSize: 12
                    font.underline: contextMouse.containsMouse
                    MouseArea {
                        id: contextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.contextText = root.chat.contextText()
                            root.showContext = !root.showContext
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(180, contextBody.implicitHeight + 20)
                visible: root.showContext
                radius: 10
                color: Theme.alpha(Theme.base, 0.5)
                border.width: 1
                border.color: Theme.alpha(Theme.fg, 0.08)
                Flickable {
                    anchors.fill: parent
                    anchors.margins: 10
                    contentHeight: contextBody.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    OText {
                        id: contextBody
                        width: parent.width
                        text: root.contextText ? Lang.tr("Sent to Claude exactly like this, in English.") + "\n\n" + root.contextText
                                               : Lang.tr("No data collected yet.")
                        mono: true
                        color: Theme.fgMuted
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                        elide: Text.ElideNone
                    }
                }
            }
        }

        // Eingabe; während Claude schreibt, wird aus Senden ein Stop-Knopf.
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            TextField {
                id: input
                Layout.fillWidth: true
                placeholderText: Lang.tr("Ask something, e.g. why the journal fills up")
                placeholderTextColor: Theme.fgDim
                color: Theme.fg
                font.family: Theme.uiFont
                font.pixelSize: 14
                leftPadding: 14
                background: Rectangle {
                    implicitHeight: 42
                    radius: 12
                    color: Theme.alpha(Theme.base, 0.5)
                    border.width: 1
                    border.color: input.activeFocus ? Theme.accent : Theme.alpha(Theme.fg, 0.08)
                }
                onAccepted: root.send(text)
            }
            PillButton {
                kind: root.chat.busy ? "danger" : "primary"
                text: root.chat.busy ? Lang.tr("Stop") : Lang.tr("Send")
                enabled: root.chat.busy || input.text.trim() !== ""
                onClicked: root.chat.busy ? root.chat.stop() : root.send(input.text)
            }
        }
    }

    ConsoleView {
        id: runView
        anchors.fill: parent
        anchors.margins: 28
        flow: "claude"
    }

    ConfirmDialog {
        id: runDialog
        danger: root.pendingCommand.indexOf("sudo") >= 0
        title: Lang.tr("Run this command?")
        text: root.pendingCommand + "\n\n" + Lang.tr("It runs in the console here. If it needs sudo, Orbit asks for your password there.")
        confirmText: Lang.tr("Run")
        onConfirmed: backend.runClaudeCommand(root.pendingCommand)
    }

    // Frage des Nutzers: rechts, in Akzentfarbe.
    Component {
        id: userBubble
        Item {
            id: userItem
            property var entry: ({})
            implicitHeight: bubble.height
            Rectangle {
                id: bubble
                anchors.right: parent.right
                width: Math.min(parent.width * 0.72, userText.implicitWidth + 28)
                height: userText.implicitHeight + 20
                radius: 14
                color: Theme.alpha(Theme.accent, 0.16)
                border.width: 1
                border.color: Theme.alpha(Theme.accentBright, 0.35)
                OText {
                    id: userText
                    x: 14
                    y: 10
                    width: parent.width - 28
                    text: userItem.entry.text || ""
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
            }
        }
    }

    // Antwort von Claude: links, Markdown; orbit-run-Blöcke als Karte mit Knöpfen.
    Component {
        id: answer
        Item {
            id: answerItem
            property var entry: ({})
            implicitHeight: parts.implicitHeight
            Column {
                id: parts
                width: Math.min(parent.width, 820)
                spacing: 10
                Repeater {
                    model: answerItem.entry.parts || []
                    delegate: Loader {
                        required property var modelData
                        width: parts.width
                        sourceComponent: modelData.kind === "run" ? runCard : markdown
                        onLoaded: item.value = Qt.binding(() => modelData.text)
                    }
                }
            }
        }
    }

    Component {
        id: markdown
        Text {
            property string value
            text: value
            textFormat: Text.MarkdownText
            wrapMode: Text.Wrap
            color: Theme.fg
            linkColor: Theme.accentBright
            font.family: Theme.uiFont
            font.pixelSize: 14
            lineHeight: 1.15
            onLinkActivated: link => Qt.openUrlExternally(link)
        }
    }

    // Vorgeschlagener Befehl: nie automatisch, nur über Bestätigung.
    Component {
        id: runCard
        Rectangle {
            id: card
            property string value
            implicitHeight: runRow.implicitHeight + 24
            radius: 12
            color: Theme.alpha(Theme.base, 0.55)
            border.width: 1
            border.color: Theme.alpha(Theme.accent, 0.35)
            RowLayout {
                id: runRow
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10
                OText {
                    text: "$"
                    mono: true
                    color: Theme.accentBright
                    font.pixelSize: 13
                }
                OText {
                    Layout.fillWidth: true
                    text: card.value
                    mono: true
                    font.pixelSize: 13
                    wrapMode: Text.WrapAnywhere
                    elide: Text.ElideNone
                }
                PillButton {
                    text: Lang.tr("Copy")
                    onClicked: backend.copyText(card.value)
                }
                PillButton {
                    kind: "primary"
                    text: Lang.tr("Run in console")
                    enabled: backend.actionRunning === ""
                    onClicked: root.askRun(card.value)
                }
            }
        }
    }

    // Werkzeug-Aufruf: dezente Zeile.
    Component {
        id: toolLine
        Row {
            property var entry: ({})
            spacing: 8
            OText { text: "↳"; color: Theme.fgDim; font.pixelSize: 12 }
            OText {
                width: Math.min(implicitWidth, thread.width - 30)
                text: parent.entry.text || ""
                mono: true
                color: Theme.fgDim
                font.pixelSize: 12
            }
        }
    }

    // Fehler und Hinweise (z. B. nicht angemeldet, gestoppt).
    Component {
        id: notice
        Rectangle {
            property var entry: ({})
            readonly property bool failed: entry.role === "error"
            implicitHeight: noticeText.implicitHeight + 20
            radius: 10
            color: failed ? Theme.alpha(Theme.red, 0.1) : "transparent"
            border.width: failed ? 1 : 0
            border.color: Theme.alpha(Theme.red, 0.35)
            OText {
                id: noticeText
                x: 14
                y: 10
                width: parent.width - 28
                text: parent.entry.text || ""
                color: parent.failed ? Theme.red : Theme.fgMuted
                font.pixelSize: 13
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
        }
    }
}
