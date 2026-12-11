import QtQuick
import QtQuick.Layouts

// Einstellungen von Orbit: Sprache der Oberfläche und Addon Claude.
Item {
    id: page
    // Beim Öffnen nachsehen, ob claude inzwischen installiert ist.
    onVisibleChanged: if (visible) backend.recheckClaude()

    ColumnLayout {
        x: 28
        y: 28
        width: page.width - 56
        spacing: 18

        PageHeader {
            Layout.fillWidth: true
            title: Lang.tr("Settings")
            subtitle: Lang.tr("Saved in ~/.config/scintilla-orbit/settings.json.")
        }

        Card {
            Layout.fillWidth: true
            Layout.preferredHeight: 156
            CardTitle {
                id: languageTitle
                width: parent.width
                title: Lang.tr("Language")
            }
            Row {
                id: languages
                anchors.top: languageTitle.bottom
                anchors.topMargin: 14
                spacing: 10
                Repeater {
                    model: [{ code: "de", name: "Deutsch" }, { code: "en", name: "English" }]
                    delegate: Chip {
                        required property var modelData
                        width: 180
                        title: modelData.name
                        checked: backend.language === modelData.code
                        onToggled: backend.setLanguage(modelData.code)
                    }
                }
            }
            OText {
                anchors.top: languages.bottom
                anchors.topMargin: 14
                width: parent.width
                text: Lang.tr("Applies right away. The console output of the Scintilla scripts stays English.")
                color: Theme.fgMuted
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }

        // Addon Claude: aus heißt kein Navipunkt und nichts im Hintergrund.
        Card {
            Layout.fillWidth: true
            Layout.preferredHeight: 156
            revealDelay: 60
            CardTitle {
                id: claudeTitle
                width: parent.width
                title: Lang.tr("Addon Claude")
                extra: backend.claudeAvailable ? "" : Lang.tr("Claude Code not installed")
                extraColor: Theme.yellow
            }
            Chip {
                id: claudeSwitch
                anchors.top: claudeTitle.bottom
                anchors.topMargin: 14
                width: 370
                title: Lang.tr("Claude chat in Orbit")
                checked: backend.claudeEnabled
                enabled: backend.claudeAvailable
                opacity: enabled ? 1 : 0.45
                onToggled: backend.setClaudeEnabled(!backend.claudeEnabled)
            }
            OText {
                anchors.top: claudeSwitch.bottom
                anchors.topMargin: 14
                width: parent.width
                text: backend.claudeAvailable
                      ? Lang.tr("Asks the installed Claude Code (your login, no API key) and sends the system state along. Off by default.")
                      : Lang.tr("Install Claude Code: bash install.sh claude")
                color: backend.claudeAvailable ? Theme.fgMuted : Theme.yellow
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }
    }
}
