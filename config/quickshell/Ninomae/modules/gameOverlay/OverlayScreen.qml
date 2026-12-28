import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// What the in-game overlay puts over the game, each part growing out of its own edge of the screen and sliding in from it:
//  - top: the game (GameBanner; the clock and battery too when it's fullscreen: the bar is hidden then), and the
//    controllers that are on (ControllerRows)
//  - left: how it runs (PerformancePanel) and sounds (SoundPanel)
//  - right: what happened this session: the clips and screenshots (CapturesPanel: one opens in CaptureViewer, over
//    everything), what came in (MissedNotifications) and the achievements (AchievementsPanel)
//  - bottom: everything you press, and what's playing (OverlayDock). Its Pin sets up what stays on the game (PinSetup)
// A side too tall for the screen scrolls, and on a narrow screen it keeps clear of the top and bottom ones. The side
// panels can be put away, and stay so the next time (Persistent, gameOverlay.hidden)
Item {
    id: root
    required property var overlay // GameOverlay: the game, its session so far and what the buttons do
    property bool shown: false
    readonly property bool panelsOut: shown && !viewing && !pinning
    property bool pinning: false // Setting up what stays on the game, with the panels out of the way
    property var pinWas: null // As it was before
    function startPin() {
        pinWas = overlay.pinState();
        if (!overlay.pin) overlay.setPin({});
        pinning = true;
    }
    function cancelPin() {
        pinning = false;
        overlay.putPinBack(pinWas);
    }
    readonly property var hidden: Persistent.states.gameOverlay.hidden
    function togglePanel(key) {
        Persistent.states.gameOverlay.hidden = hidden.includes(key) ? hidden.filter(k => k !== key) : [...hidden, key];
    }
    property real now: Date.now()
    Timer { running: true; repeat: true; interval: 15000; onTriggered: root.now = Date.now() }
    readonly property int sessionMinutes: GameClips.gameStarted > 0 ? Math.max(0, Math.floor((now - GameClips.gameStarted) / 60000)) : -1
    function duration(minutes) {
        return minutes < 1 ? Translation.tr("just started")
            : minutes < 60 ? Translation.tr("%1 min").arg(minutes)
            : Translation.tr("%1 h %2 min").arg(Math.floor(minutes / 60)).arg(minutes % 60);
    }

    // ── Loaded on opening ──
    // Clips saved since the game started, with thumbnails (made and cached by list_clips.py)
    property var sessionClips: []
    Process {
        running: GameClips.gameStarted > 0
        command: ["python3", "-I", Quickshell.shellPath("scripts/clips/list_clips.py"), GameClips.folderFor(GameClips.game),
                  `${GameLauncherService.cacheDir}/clip-thumbs`]
        stdout: StdioCollector {
            onStreamFinished: {
                root.sessionClips = text.split("\n").filter(l => l).map(l => {
                    const f = l.split("\t");
                    return { kind: "clip", time: parseFloat(f[0]) * 1000, duration: parseFloat(f[1]), width: parseInt(f[2]),
                             height: parseInt(f[3]), thumb: f[5], path: f.slice(6).join("\t") };
                }).filter(c => c.time >= GameClips.gameStarted);
            }
        }
    }
    // Screenshots taken since then: the shell's (F12, the overlay's) and the game's own (find_screenshots.py,
    // as the launcher's gallery). Its first line says where they go
    property var sessionShots: []
    property string shotsFolder: ""
    Process {
        running: GameClips.gameStarted > 0
        command: ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/find_screenshots.py"),
                  GameClips.gameAppId, root.overlay.game?.gameDir ?? "", root.overlay.game?.flatpakId ?? "", GameClips.game]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                root.shotsFolder = lines[0]?.startsWith("folder\t") ? lines.shift().slice(7) : "";
                root.sessionShots = lines.map(l => {
                    const f = l.split("\t");
                    return { kind: "shot", time: parseFloat(f[0]) * 1000, width: parseInt(f[1]), height: parseInt(f[2]),
                             path: f.slice(3).join("\t") };
                }).filter(c => c.time >= GameClips.gameStarted);
            }
        }
    }
    // Both, newest first; the one open in the viewer (-1 for none)
    readonly property var captures: sessionClips.concat(sessionShots).sort((a, b) => b.time - a.time)
    property int viewerIndex: -1
    readonly property bool viewing: viewerIndex >= 0 && viewerIndex < captures.length
    property bool viewerUsed: false // Not made before: it reads a picture of every capture
    onViewingChanged: if (viewing) viewerUsed = true
    function forget(path) { // Trashed in the viewer: gone from here, the viewer on the next one
        sessionClips = sessionClips.filter(c => c.path !== path);
        sessionShots = sessionShots.filter(c => c.path !== path);
        viewerIndex = captures.length === 0 ? -1 : Math.min(viewerIndex, captures.length - 1);
    }

    Rectangle { // Dims the game, more behind the panels at its sides than in the middle; a click here closes
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.55) }
            GradientStop { position: 0.35; color: Qt.rgba(0, 0, 0, 0.3) }
            GradientStop { position: 0.65; color: Qt.rgba(0, 0, 0, 0.3) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
        }
        opacity: root.shown ? 1 : 0
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        MouseArea {
            anchors.fill: parent
            onClicked: if (root.pinning) root.pinning = false; else root.overlay.close()
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (root.viewing) {
                if (viewer.item?.handleKey(event)) event.accepted = true;
                return;
            }
            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return;
            if (root.pinning) {
                if (event.key !== Qt.Key_Escape && event.key !== Qt.Key_N) return;
                if (event.key === Qt.Key_Escape) root.cancelPin(); else root.pinning = false;
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) { // What's unfolded first
                if (sound.outputMenuOpen) sound.outputMenuOpen = false;
                else if (dock.panelsOpen) dock.panelsOpen = false;
                else root.overlay.close();
                event.accepted = true;
            } else if (!event.isAutoRepeat && dock.trigger(event.key)) event.accepted = true; // Held down: once
        }
    }

    // ── The sides: about a fifth of the screen each ──
    readonly property int sideWidth: Math.round(Math.max(340, Math.min(420, width * 0.2)))
    // Room left beside them in the middle for the top and bottom ones, curves and all; else they stay clear of those
    readonly property real middle: width - sideWidth * 2 - 44
    readonly property real clearTop: middle < header.width ? header.height : 0
    readonly property real clearBottom: middle < dock.width ? dock.height : 0

    component Side: StyledFlickable {
        id: side
        default property alias panels: stack.data
        readonly property int room: 26 // For the curves, over the first and under the last
        anchors { top: parent.top; bottom: parent.bottom; topMargin: root.clearTop; bottomMargin: root.clearBottom }
        width: root.sideWidth
        clip: true
        contentHeight: Math.max(height, stack.height + room * 2)
        interactive: contentHeight > height // Else a click between them closes the overlay, as anywhere on the game
        Column {
            id: stack
            y: Math.max(side.room, Math.round((side.height - height) / 2))
            width: side.width
            spacing: 50
            move: Transition { NumberAnimation { properties: "y"; duration: Appearance.durations.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel } }
        }
    }

    Side {
        anchors.left: parent.left
        PerformancePanel {
            width: root.sideWidth
            out: root.panelsOut && !root.hidden.includes("performance")
            cpuHistory: root.overlay.cpuHistory
            gpuHistory: root.overlay.gpuHistory
            fpsHistory: root.overlay.fpsHistory
            sampleInterval: Config.options?.resources?.updateInterval ?? 3000
            cpuStats: root.overlay.cpuStats
            gpuStats: root.overlay.gpuStats
            perf: root.overlay.perf
            onIntegrated: root.overlay.onIntegrated
            onPutAway: root.togglePanel("performance")
        }
        SoundPanel {
            id: sound
            width: root.sideWidth
            out: root.panelsOut && !root.hidden.includes("sound")
            gamePids: root.overlay.gamePids
            gameFlatpak: root.overlay.game?.flatpakId ?? ""
            gameName: GameClips.game
            gameArt: root.overlay.perf.icon || GameClips.gameArt // Its square icon, else its cover (a Steam game's icon is its wide logo)
            onPutAway: root.togglePanel("sound")
        }
    }
    Side {
        anchors.right: parent.right
        CapturesPanel {
            edge: Qt.RightEdge
            width: root.sideWidth
            out: root.panelsOut && !root.hidden.includes("captures")
            captures: root.captures
            now: root.now
            clipsFolder: GameClips.folderFor(GameClips.game)
            shotsFolder: root.shotsFolder
            onOpenCapture: index => root.viewerIndex = index
            onOpenFolder: folder => root.overlay.openFolder(folder)
            onTrashed: path => root.forget(path)
            onTrim: path => root.overlay.trim(path)
            onPutAway: root.togglePanel("captures")
        }
        MissedNotifications {
            edge: Qt.RightEdge
            width: root.sideWidth
            out: root.panelsOut && !root.hidden.includes("messages")
            since: GameClips.gameStarted
            now: root.now
            onActivated: root.overlay.close()
            onLeftField: keys.forceActiveFocus()
            onPutAway: root.togglePanel("messages")
        }
        AchievementsPanel {
            edge: Qt.RightEdge
            width: root.sideWidth
            out: root.panelsOut && !root.hidden.includes("achievements")
            game: root.overlay.game ?? (GameClips.gameAppId !== "" ? { id: `steam_${GameClips.gameAppId}` } : null)
            since: GameClips.gameStarted
            onPutAway: root.togglePanel("achievements")
        }
    }

    EdgePanel {
        id: header
        edge: Qt.TopEdge
        out: root.panelsOut
        pad: 12
        spacing: 3
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
        width: Math.round(Math.max(480, Math.min(680, root.width * 0.33)))
        GameBanner {
            Layout.fillWidth: true
            art: root.overlay.bannerArt
            gameName: GameClips.game
            showStatus: root.overlay.gameFullscreen
            sessionText: root.sessionMinutes < 0 ? "" : root.duration(root.sessionMinutes)
            // Steam adds this session to its hours when it ends
            totalText: root.overlay.game?.playtime ? Translation.tr("%1 h in all").arg(Math.floor((root.overlay.game.playtime + Math.max(0, root.sessionMinutes)) / 60)) : ""
        }
        ControllerRows { Layout.fillWidth: true }
    }
    OverlayDock {
        id: dock
        edge: Qt.BottomEdge
        out: root.panelsOut
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        hidden: root.hidden
        quitAsked: root.overlay.quitAsked
        onCapture: kind => root.overlay.capture(kind)
        pinned: !!root.overlay.pin
        onPin: root.startPin()
        onQuit: force => root.overlay.quit(force)
        onTogglePanel: key => root.togglePanel(key)
    }

    Loader {
        anchors.fill: parent
        active: root.pinning && root.shown
        sourceComponent: PinSetup {
            overlay: root.overlay
            pinnedBefore: !!root.pinWas?.pin
            onDone: root.pinning = false
            onCancelled: root.cancelPin()
        }
    }

    Loader {
        id: viewer
        anchors { fill: parent; margins: 16; bottomMargin: 44 }
        active: root.viewerUsed
        visible: root.viewing
        sourceComponent: CaptureViewer {
            captures: root.captures
            index: root.viewerIndex
            onGoTo: i => root.viewerIndex = i
            onBackRequested: root.viewerIndex = -1
            onTrashed: path => root.forget(path)
        }
    }
    StyledText { // How to use the viewer
        anchors { bottom: parent.bottom; bottomMargin: 16; horizontalCenter: parent.horizontalCenter }
        visible: root.viewing
        text: Translation.tr("←/→ to step through · Delete to trash · Esc to go back")
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colOnLayer0
        style: Text.Outline
        styleColor: Qt.rgba(0, 0, 0, 0.5)
    }
}
