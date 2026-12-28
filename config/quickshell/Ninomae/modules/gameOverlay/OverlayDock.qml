import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// The in-game overlay's dock, out of the bottom edge: everything you press, a key each (trigger, from the overlay), in
// joined groups: what captures (a clip, a recording, a screenshot), what's on or off (the crosshair, do not disturb, game
// mode), then what stays on the game, which panels show and quitting the game; and what's playing. Panels opens a row
// above them with each panel's switch
EdgePanel {
    id: root
    property var hidden: [] // The panels put away, by key
    property bool quitAsked: false // It was asked to close and is still here
    property bool panelsOpen: false
    property bool pinned: false // Something stays on this game
    signal capture(string kind)
    signal quit(bool force)
    signal pin()
    signal togglePanel(string key)
    readonly property var panels: [
        { key: "performance", name: Translation.tr("Performance"), symbol: "monitoring" },
        { key: "sound", name: Translation.tr("Sound"), symbol: "volume_up" },
        { key: "captures", name: Translation.tr("Captures"), symbol: "photo_library" },
        { key: "messages", name: Translation.tr("While you played"), symbol: "notifications" },
        { key: "achievements", name: Translation.tr("Achievements"), symbol: "trophy" }]
    readonly property string recording: ScreenRecorder.state
    readonly property bool recordingNow: recording === "recording" || recording === "counting"
    // Quit asks twice: what isn't saved is lost
    property bool quitArmed: false
    Timer { id: quitDisarm; interval: 4000; onTriggered: root.quitArmed = false }
    function pressQuit() {
        if (!quitArmed) { quitArmed = true; quitDisarm.restart(); return; }
        quitArmed = false;
        root.quit(root.quitAsked);
    }
    function trigger(key) { // Returns whether it's one of its keys
        const button = ({ [Qt.Key_C]: clip, [Qt.Key_R]: record, [Qt.Key_S]: shot, [Qt.Key_X]: crosshair, [Qt.Key_D]: silence,
            [Qt.Key_G]: gameMode, [Qt.Key_N]: pinButton, [Qt.Key_P]: panelsButton, [Qt.Key_Q]: quitButton })[key];
        button?.trigger();
        return button !== undefined;
    }
    pad: 12

    RowLayout { // Which panels show
        Layout.fillWidth: true
        visible: root.panelsOpen
        spacing: 3
        Repeater {
            model: root.panels
            OverlayButton {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                firstRow: true
                lastRow: true
                firstCol: index === 0
                lastCol: index === root.panels.length - 1
                lit: !root.hidden.includes(modelData.key)
                symbol: lit ? "check" : modelData.symbol
                label: modelData.name
                onClicked: root.togglePanel(modelData.key)
            }
        }
    }
    RowLayout {
        spacing: 12
        Row {
            spacing: 3
            Tool {
                id: clip
                firstCol: true
                symbol: "movie"; key: "C"
                label: Translation.tr("Save clip")
                tip: GameClips.recording ? Translation.tr("The last %1 s").arg(GameClips.seconds)
                    : GameClips.enabled ? Translation.tr("Records once a game is running") : Translation.tr("Clips are off in Settings → Captures")
                available: GameClips.recording
                onClicked: root.capture("clip")
            }
            Tool {
                id: record
                symbol: root.recordingNow ? "stop" : "fiber_manual_record"; key: "R"
                label: root.recordingNow ? Translation.tr("Stop") : Translation.tr("Record")
                tip: root.recordingNow ? Translation.tr("Ends the recording") : Translation.tr("Records the screen until you stop it")
                solid: root.recordingNow
                tone: root.recordingNow ? Appearance.colors.colError : Appearance.colors.colPrimary
                onClicked: root.capture("record")
            }
            Tool {
                id: shot
                lastCol: true
                symbol: "screenshot_monitor"; key: "S"
                label: Translation.tr("Screenshot")
                tip: Translation.tr("Saved with the game's screenshots")
                onClicked: root.capture("screenshot")
            }
        }
        Row {
            spacing: 3
            Tool {
                id: crosshair
                firstCol: true
                symbol: "my_location"; key: "X"
                label: Translation.tr("Crosshair")
                tip: Translation.tr("Its look is in Settings → Crosshair")
                solid: Crosshair.manual ?? Crosshair.automatic // What it does once the overlay closes
                onClicked: Crosshair.toggleOutsideOverlay()
            }
            Tool {
                id: silence
                symbol: "notifications_paused"; key: "D"
                label: Translation.tr("Silence")
                tip: Translation.tr("Do not disturb: no pop-ups. They still wait in the sidebar")
                solid: Notifications.silent
                onClicked: Notifications.silent = !Notifications.silent
            }
            Tool {
                id: gameMode
                lastCol: true
                symbol: "speed"; key: "G"
                label: Translation.tr("Game mode")
                tip: Translation.tr("No animations, blur or gaps")
                solid: GameModeService.active
                onClicked: GameModeService.toggle()
            }
        }
        Row {
            spacing: 3
            Tool {
                id: pinButton
                firstCol: true
                symbol: "keep"; key: "N"
                label: Translation.tr("Pin")
                tip: root.pinned ? Translation.tr("Change what stays on the game") : Translation.tr("Keep the frame rate and more on the game while you play")
                solid: root.pinned
                onClicked: root.pin()
            }
            Tool {
                id: panelsButton
                symbol: "dashboard"; key: "P"
                label: Translation.tr("Panels")
                tip: Translation.tr("Which panels show")
                solid: root.panelsOpen
                onClicked: root.panelsOpen = !root.panelsOpen
            }
            Tool {
                id: quitButton
                lastCol: true
                symbol: root.quitAsked ? "dangerous" : "logout"; key: "Q"
                label: root.quitArmed ? Translation.tr("Sure?") : root.quitAsked ? Translation.tr("Force quit") : Translation.tr("Quit game")
                tip: root.quitAsked ? Translation.tr("It didn't close when asked. This ends it at once, and what isn't saved is lost")
                    : Translation.tr("Asks the game to close. What isn't saved may be lost")
                solid: root.quitArmed
                tone: Appearance.colors.colError
                onClicked: root.pressQuit()
            }
        }
        NowPlaying {}
    }

    component Tool: OverlayButton {
        stacked: true
        cap: 20
        firstRow: true
        lastRow: true
    }
}
