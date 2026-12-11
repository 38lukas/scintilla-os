import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Offene Frage des Skripts als Karte: ein Knopf je Taste oder ein Passwortfeld; blendet sich weich ein.
Rectangle {
    id: card
    property var prompt: ({})
    readonly property string kind: prompt.kind || ""
    readonly property bool shown: kind !== ""
    readonly property bool secret: kind === "password"
    readonly property color tone: secret ? Theme.yellow : Theme.accent

    implicitHeight: shown ? content.implicitHeight + 32 : 0
    radius: 12
    clip: true
    opacity: shown ? 1 : 0
    color: Theme.alpha(tone, 0.08)
    border.width: shown ? 1 : 0
    border.color: Theme.alpha(tone, 0.4)
    Behavior on implicitHeight { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 200 } }

    onKindChanged: {
        password.clear()
        if (secret) password.forceActiveFocus()
    }

    // Schickt das Passwort direkt in die PTY und leert das Feld sofort.
    function sendPassword() {
        backend.terminal.sendPassword(password.text)
        password.clear()
    }

    ColumnLayout {
        id: content
        x: 16
        y: 16
        width: card.width - 32
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 14
                color: Theme.alpha(card.tone, 0.18)
                OText {
                    anchors.centerIn: parent
                    text: card.secret ? "✱" : "?"
                    color: card.tone
                    font.pixelSize: 15
                    font.weight: Font.ExtraBold
                }
            }
            Column {
                Layout.fillWidth: true
                spacing: 2
                OText {
                    width: parent.width
                    text: card.secret ? Lang.tr("Password needed") : Lang.out(card.prompt.text || "")
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                OText {
                    width: parent.width
                    visible: text !== ""
                    text: card.secret ? (card.prompt.text || "") + "  " + Lang.tr("Sent straight to sudo, never shown or saved.")
                          : card.kind === "claude" ? Lang.tr("Claude Code opens in Konsole with the result; the run here continues.")
                          : card.kind === "select" || card.kind === "input" ? Lang.tr("Type your answer below or take the default.") : ""
                    color: Theme.fgMuted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
            }
        }

        // Knöpfe je Taste; der Standard ist hervorgehoben.
        Flow {
            Layout.fillWidth: true
            visible: !card.secret
            spacing: 8
            Repeater {
                model: card.prompt.options || []
                delegate: PillButton {
                    required property var modelData
                    kind: modelData.default ? "primary" : "ghost"
                    text: modelData.key && modelData.label.toLowerCase() !== modelData.key.toLowerCase()
                          ? Lang.tr(modelData.label) + "  ·  " + modelData.key : Lang.tr(modelData.label, modelData.arg)
                    onClicked: modelData.action === "claude" ? backend.terminal.askClaude() : backend.terminal.answer(modelData.send)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: card.secret
            spacing: 10
            TextField {
                id: password
                Layout.fillWidth: true
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                placeholderText: Lang.tr("Password")
                placeholderTextColor: Theme.fgDim
                color: Theme.fg
                font.family: Theme.uiFont
                font.pixelSize: 14
                leftPadding: 14
                background: Rectangle {
                    implicitHeight: 38
                    radius: 10
                    color: Theme.alpha(Theme.base, 0.7)
                    border.width: 1
                    border.color: password.activeFocus ? Theme.yellow : Theme.alpha(Theme.fg, 0.12)
                }
                onAccepted: card.sendPassword()
            }
            PillButton {
                kind: "primary"
                text: Lang.tr("Send")
                onClicked: card.sendPassword()
            }
        }
    }
}
