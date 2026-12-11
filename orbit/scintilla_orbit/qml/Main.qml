import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls.Basic

// Hauptfenster: Hintergrund, Navigation links, Seiten rechts, Hinweise unten.
ApplicationWindow {
    id: window

    // Startseite aus der Kommandozeile (--page).
    property string startPage: "overview"
    readonly property var pageNames: ["overview", "install", "health", "snapshots", "gaming", "claude", "settings"]
    property int page: Math.max(0, pageNames.indexOf(startPage))
    property double now: Date.now()
    // Nur animieren, solange das Fenster zu sehen ist.
    readonly property bool animating: visible && visibility !== Window.Minimized && visibility !== Window.Hidden

    width: 1280
    height: 800
    minimumWidth: 1060
    minimumHeight: 680
    visible: true
    title: "Scintilla Orbit"
    color: Theme.base
    font.family: Theme.uiFont

    // Schließen während eines Ablaufs nur nach Rückfrage; der Ablauf bekommt dann SIGHUP wie beim Schließen eines Terminals.
    property bool quitConfirmed: false
    onClosing: close => {
        if (backend.actionRunning !== "" && !quitConfirmed) {
            close.accepted = false
            quitDialog.open()
        }
    }

    // Addon Claude aus: dessen Seite gibt es nicht mehr.
    readonly property bool claudeOn: backend.claudeEnabled
    onClaudeOnChanged: if (!claudeOn && page === 5) page = 0
    Component.onCompleted: if (!claudeOn && page === 5) page = 0

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: window.now = Date.now()
    }

    Item {
        id: stage
        anchors.fill: parent

        HoverHandler { id: hover }

        Background {
            anchors.fill: parent
            running: window.animating
            pointer: hover.hovered && stage.width > 0
                     ? Qt.point(hover.point.position.x / stage.width * 2 - 1, hover.point.position.y / stage.height * 2 - 1)
                     : Qt.point(0, 0)
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            Sidebar {
                Layout.preferredWidth: 236
                Layout.fillHeight: true
                current: window.page
                animating: window.animating
                onSelected: index => window.page = index
                onShowRun: flow => window.page = ({ install: 1, update: 2, snapshot: 3, proton: 4, claude: 5 })[flow] || 1
            }

            StackLayout {
                id: pages
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: window.page
                // Seitenwechsel: neue Seite gleitet sanft ein.
                transform: Translate { id: pageShift }
                onCurrentIndexChanged: pageIn.restart()

                ParallelAnimation {
                    id: pageIn
                    NumberAnimation { target: pages; property: "opacity"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
                    NumberAnimation { target: pageShift; property: "y"; from: 14; to: 0; duration: 340; easing.type: Easing.OutCubic }
                }

                OverviewPage {
                    now: window.now
                    onNavigate: index => window.page = index
                }
                InstallPage {}
                HealthPage {
                    now: window.now
                    onAskClaude: question => {
                        backend.claude.draft = question
                        window.page = 5
                    }
                }
                SnapshotsPage {}
                GamingPage { active: window.page === 4 }
                ClaudePage { active: window.page === 5 }
                SettingsPage {}
            }
        }

        // Kurzer Hinweis unten rechts (Meldungen aus dem Backend).
        Rectangle {
            id: toast
            property string kind: "info"
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 24
            width: Math.min(440, toastText.implicitWidth + 60)
            height: 48
            radius: 12
            color: Theme.alpha(Theme.surface, 0.95)
            border.width: 1
            border.color: Theme.alpha(Theme.statusColor(kind === "fail" ? "FAIL" : kind === "warn" ? "WARN" : "NOTE"), 0.5)
            opacity: 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 220 } }

            StatusDot {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                size: 8
                color: Theme.statusColor(toast.kind === "fail" ? "FAIL" : toast.kind === "warn" ? "WARN" : "NOTE")
            }
            OText {
                id: toastText
                x: 40
                width: parent.width - 54
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 13
            }
            Timer {
                id: toastTimer
                interval: 5000
                onTriggered: toast.opacity = 0
            }
        }
    }

    Connections {
        target: backend
        function onNotice(message, kind) {
            toastText.text = message
            toast.kind = kind
            toast.opacity = 1
            toastTimer.restart()
        }
    }

    ConfirmDialog {
        id: quitDialog
        danger: true
        title: Lang.tr("Quit while %1 is running?", backend.actionRunning)
        text: Lang.tr("The run is stopped, like closing its terminal window. A step that is half done may need to run again.")
        confirmText: Lang.tr("Quit")
        onConfirmed: {
            window.quitConfirmed = true
            window.close()
        }
    }
}
