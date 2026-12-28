pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * The in-game overlay (Super+Shift+G). It knows the running game and watches it the whole session (its frame rate, the
 * CPU and GPU, its processes: game_perf.py), and opens the window over it; what's in the window is OverlayScreen. On the
 * overlay layer of the game's screen, with the keyboard: Esc or the key again closes it, as does a click on the game.
 * It also keeps what's pinned on that game over it once the overlay's closed (Pin).
 * It only opens while a game runs (GameClips' watcher), and closes if the game does. Settings → Games turns it
 * off (gameLauncher.overlayEnabled): the key then does nothing.
 */
Scope {
    id: root
    readonly property bool enabled: Config.options.gameLauncher.overlayEnabled ?? true
    readonly property bool available: enabled && GameClips.game !== "" // Over a game only
    readonly property bool open: available && GlobalStates.gameOverlayOpen
    onAvailableChanged: if (!available) close() // Turned off, or the game closed
    function toggle() { GlobalStates.gameOverlayOpen = root.available && !GlobalStates.gameOverlayOpen; }
    function close() { GlobalStates.gameOverlayOpen = false; }

    // The window exists while open and while it fades out. Its screen is chosen on opening (the game's
    // window's, else the focused one), so it doesn't jump when the pointer crosses to another screen
    property bool loaded: false
    property string screenName: ""
    property bool gameFullscreen: true
    onOpenChanged: {
        if (open) {
            unloadTimer.stop();
            const focused = ToplevelManager.activeToplevel;
            screenName = focused?.screens?.[0]?.name ?? Hyprland.focusedMonitor?.name ?? "";
            gameFullscreen = focused?.fullscreen ?? true;
            loaded = true;
        } else if (loaded) {
            unloadTimer.restart();
        }
    }
    Timer {
        id: unloadTimer
        interval: Appearance.animation.elementMoveFast.duration + 50
        onTriggered: root.loaded = false
    }

    // The launcher's entry for the running game (art, hours, folders), when it has one
    readonly property var game: GameClips.gameId ? GameLauncherService.gamesById[GameClips.gameId] ?? null : null
    readonly property string bannerArt: {
        const custom = GameLauncherService.customArt[GameClips.gameId]?.heroArt ?? "";
        for (const p of [custom, game?.heroArt, game?.derivedHeroArt, GameClips.gameArt])
            if (p && p.startsWith("/")) return p;
        return "";
    }

    // ── Capture: the overlay goes at once (no fade), then a frame later the capture, so it shows the game ──
    property string _pendingCapture: ""
    property var _captureGame: null // The game as it was on the click: it may have quit by the time the capture's taken
    function capture(kind) { // "clip", "screenshot" or "record", which ends the recording if there's one
        if (kind === "record" && ["counting", "recording"].includes(ScreenRecorder.state)) {
            ScreenRecorder.service?.stop();
            return;
        }
        root._pendingCapture = kind;
        root._captureGame = { name: GameClips.game, appid: GameClips.gameAppId, dir: root.game?.gameDir ?? "", flatpak: root.game?.flatpakId ?? "" };
        root.close();
        unloadTimer.stop();
        root.loaded = false;
        captureTimer.restart();
    }
    Timer {
        id: captureTimer
        interval: 150
        onTriggered: {
            if (root._pendingCapture === "clip") GameClips.save();
            else if (root._pendingCapture === "record") ScreenRecorder.wanted()?.recordScreen();
            else if (root._pendingCapture === "screenshot") Quickshell.execDetached([
                Quickshell.shellPath("scripts/game-launcher/game_screenshot.sh"),
                root.screenName || (Hyprland.focusedMonitor?.name ?? ""), root._captureGame.name || "Game",
                root._captureGame.appid, root._captureGame.dir, root._captureGame.flatpak]);
            root._pendingCapture = "";
            captureDone.restart();
        }
    }
    Timer { id: captureDone; interval: 800 } // The picture is taken by then: what's pinned can come back
    function openFolder(folder) {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p -- "$1" && xdg-open "$1"', "open-folder", folder]);
        root.close();
    }

    function trim(path) { // In the recorder's editor
        root.close();
        ScreenRecorder.wanted()?.openEdit(path);
    }

    // ── Quit: the game's window is asked to close, as its × would, and the overlay goes, so what the game asks about it
    // is in view. Still running when the overlay's opened again soon after: quit can then end its processes ──
    property bool quitAsked: false
    Timer { id: quitForget; interval: 180000; onTriggered: root.quitAsked = false }
    function quit(force) {
        const address = GameClips.gameWindow.replace(/^0x/, "");
        if (force) {
            const pids = root.gamePids.length > 0 ? root.gamePids
                : [Hyprland.toplevels.values.find(t => t.address === address)?.lastIpcObject?.pid ?? 0];
            const own = pids.filter(p => p > 1);
            if (own.length > 0) Quickshell.execDetached(["kill", "-KILL", ...own.map(String)]);
        } else {
            if (address !== "") Hyprland.dispatch(`hl.dsp.window.close({ window = "address:0x${address}" })`);
            else if (root.gamePids.length > 0) Quickshell.execDetached(["kill", "-TERM", ...root.gamePids.map(String)]); // Its window isn't known
            root.quitAsked = true;
            quitForget.restart();
        }
        root.close();
    }

    // ── What stays on the game when the overlay closes (Pin), kept for each game. A new one starts as the last was ──
    readonly property string pinKey: GameClips.gameId || GameClips.game
    readonly property var pin: Persistent.states.gameOverlay.pins[pinKey] ?? null
    readonly property var newPin: Persistent.states.gameOverlay.lastPin?.look ? Persistent.states.gameOverlay.lastPin
        : { look: "line", place: "t", seeThrough: 0.3, items: ["fps", "cpu", "gpu", "controller", "clock"] }
    function setPin(changes) {
        const next = Object.assign({}, pin ?? newPin, changes);
        Persistent.states.gameOverlay.lastPin = next;
        Persistent.states.gameOverlay.pins = Object.assign({}, Persistent.states.gameOverlay.pins, { [pinKey]: next });
    }
    function unpin() {
        const pins = Object.assign({}, Persistent.states.gameOverlay.pins);
        delete pins[pinKey];
        Persistent.states.gameOverlay.pins = pins;
    }
    function pinState() { return { pin: root.pin, last: Persistent.states.gameOverlay.lastPin }; } // For Cancel, while setting it up
    function putPinBack(was) {
        if (was.pin) setPin(was.pin); else unpin();
        Persistent.states.gameOverlay.lastPin = was.last;
    }
    // The places a look can go to, and the one it's at: the nearest it can, when another look was put there
    function placesFor(look) {
        return look === "line" ? ["tl", "t", "tr", "bl", "b", "br"] : look === "side" ? ["tl", "l", "bl", "tr", "r", "br"]
            : ["tl", "t", "tr", "l", "r", "bl", "b", "br"];
    }
    function placeFor(options) {
        const place = options?.place ?? "t";
        return placesFor(options?.look ?? "line").includes(place) ? place
            : options.look === "side" ? ({ t: "tr", b: "br" })[place] : ({ l: "tl", r: "tr" })[place];
    }
    function pinMargins(look) { // Off the edges: the line and the side one grow out of theirs
        return look === "line" ? { x: 8, y: 0 } : look === "side" ? { x: 0, y: 8 } : { x: 16, y: 16 };
    }
    // With the frame rate pinned, MangoHud's own counter goes, and comes back when it isn't (mangohud_counter.py). Again
    // when MangoHud.conf is written anew, for a new wallpaper's colours. The shell starting mid-game: only once the
    // game's been found, so the counter doesn't flash up
    readonly property bool standsIn: available && (pin?.items ?? []).includes("fps")
    onStandsInChanged: counter.soon()
    Timer {
        id: counter
        running: true
        interval: 5000
        onTriggered: counterProc.exec(["python3", "-I", Quickshell.shellPath("scripts/clips/mangohud_counter.py"), root.standsIn ? "hide" : "show"])
        function soon() { interval = 300; restart(); }
    }
    Process { id: counterProc }
    FileView {
        path: `${Quickshell.env("HOME")}/.config/MangoHud/MangoHud.conf`
        printErrors: false
        watchChanges: true
        onFileChanged: counter.soon()
    }
    LazyLoader { // As the crosshair: over the game's own window while that has the focus, clicks going through it
        active: root.available && root.pin !== null && !root.loaded && !captureTimer.running && !captureDone.running
            && Crosshair.gameFocused && !Crosshair.blocked && Crosshair.screen !== null
        component: PanelWindow {
            readonly property string place: root.placeFor(root.pin)
            readonly property var off: root.pinMargins(root.pin?.look)
            screen: Crosshair.screen
            exclusionMode: Crosshair.focused?.fullscreen ?? true ? ExclusionMode.Ignore : ExclusionMode.Normal // In a window: under the bar
            anchors {
                top: place.startsWith("t")
                bottom: place.startsWith("b")
                left: place.endsWith("l")
                right: place.endsWith("r")
            }
            margins { top: off.y; bottom: off.y; left: off.x; right: off.x }
            WlrLayershell.namespace: "quickshell:gamePin"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region {}
            implicitWidth: Math.max(1, stays.implicitWidth)
            implicitHeight: Math.max(1, stays.implicitHeight)
            Pin {
                id: stays
                overlay: root
                options: root.pin ?? ({})
                place: root.placeFor(root.pin)
            }
        }
    }

    // ── Watched the whole session: the CPU, GPU and frame rate, the last 5 minutes for the graphs, average and
    // peak over all of it ──
    readonly property bool sampling: enabled && GameClips.gameStarted > 0
    // How to find the game's processes. Without a launcher entry: a Steam game by its id
    readonly property var gameMatchers: game ? GameLauncherService.processMatchers(game)
        : GameClips.gameAppId !== "" ? ["steam:" + GameClips.gameAppId] : []
    // The game's processes, the GPU it draws on and its frame rate (game_perf.py):
    // { pids, icon, gpu, integrated, busy, fps, fpsAvg, fpsLow }
    // Where MangoHud.conf (matugen's template) and the launcher's MangoHud presets write the frame-rate log
    readonly property string mangohudLogs: FileUtils.trimFileProtocol(`${Directories.cache}/mangohud`)
    property var perf: ({})
    property var gamePids: [] // Kept apart, and only replaced when they change, so Sound doesn't regroup every 2 s
    readonly property bool onIntegrated: (perf.gpu ?? "") !== "" && (perf.integrated ?? false)
    Process {
        running: root.sampling
        command: ["python3", "-I", Quickshell.shellPath("scripts/clips/game_perf.py"), root.mangohudLogs,
                  String(GameClips.gameStarted / 1000), ...root.gameMatchers]
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.perf = JSON.parse(line);
                    if (JSON.stringify(root.perf.pids) !== JSON.stringify(root.gamePids)) root.gamePids = root.perf.pids;
                } catch (e) {}
            }
        }
        onRunningChanged: if (!running) { root.perf = {}; root.gamePids = []; }
    }
    onSamplingChanged: ResourceUsage.watchers += sampling ? 1 : -1
    Component.onCompleted: {
        if (sampling) ResourceUsage.watchers++;
        Quickshell.execDetached(["mkdir", "-p", mangohudLogs]); // MangoHud doesn't make its log folder
    }
    Component.onDestruction: if (sampling) ResourceUsage.watchers--
    readonly property int historyLength: 100
    property var cpuHistory: []
    property var gpuHistory: []
    property var fpsHistory: []
    property var cpuStats: ({ sum: 0, count: 0, peak: 0 })
    property var gpuStats: ({ sum: 0, count: 0, peak: 0 })
    Connections {
        target: GameClips
        function onGameChanged() {
            root.quitAsked = false;
            root.cpuHistory = []; root.gpuHistory = []; root.fpsHistory = [];
            root.cpuStats = { sum: 0, count: 0, peak: 0 }; root.gpuStats = { sum: 0, count: 0, peak: 0 };
        }
    }
    Timer {
        // ResourceUsage's first CPU number comes half a second after it starts polling (it's a difference
        // between two reads): the first sample just after that, then at its pace
        running: root.sampling
        repeat: true
        interval: 800
        onRunningChanged: if (running) interval = 800
        onTriggered: {
            interval = Config.options?.resources?.updateInterval ?? 3000;
            root.cpuHistory = root.pushSample(root.cpuHistory, ResourceUsage.cpuUsage);
            root.cpuStats = root.addStat(root.cpuStats, ResourceUsage.cpuUsage);
            if (root.onIntegrated || ResourceUsage.gpuDetected) {
                // On an integrated GPU, the game's share of it; else the GPU ResourceUsage reads
                const gpu = root.onIntegrated ? Math.max(0, root.perf.busy) : ResourceUsage.gpuAsleep ? 0 : ResourceUsage.gpuUsage;
                root.gpuHistory = root.pushSample(root.gpuHistory, gpu);
                root.gpuStats = root.addStat(root.gpuStats, gpu);
            }
            if ((root.perf.fps ?? -1) > 0) root.fpsHistory = root.pushSample(root.fpsHistory, root.perf.fps, Infinity);
        }
    }
    function pushSample(list, value, max = 1) {
        const next = list.concat([Math.min(max, Math.max(0, value))]);
        return next.length > historyLength ? next.slice(next.length - historyLength) : next;
    }
    function addStat(stats, value) {
        return { sum: stats.sum + value, count: stats.count + 1, peak: Math.max(stats.peak, value) };
    }

    LazyLoader {
        active: root.loaded
        component: PanelWindow {
            id: window
            screen: Quickshell.screens.find(s => s.name === root.screenName) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            // Over a fullscreen game, the whole screen; over a window, below the bar
            exclusionMode: root.gameFullscreen ? ExclusionMode.Ignore : ExclusionMode.Normal
            WlrLayershell.namespace: "quickshell:gameOverlay"
            WlrLayershell.layer: WlrLayer.Overlay
            // Fading out: the keyboard and clicks are the game's again
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask: root.open ? null : clickThrough
            Region { id: clickThrough }
            color: "transparent"

            Component.onCompleted: ready = true // Then animates in
            property bool ready: false
            readonly property bool shown: ready && root.open
            OverlayScreen {
                anchors.fill: parent
                overlay: root
                shown: window.shown
            }
        }
    }

    IpcHandler {
        target: "gameOverlay"
        function toggle(): void { root.toggle(); }
        function open(): void { GlobalStates.gameOverlayOpen = root.available; }
        function close(): void { root.close(); }
    }
    GlobalShortcut {
        name: "gameOverlayToggle"
        description: "Opens or closes the in-game overlay"
        onPressed: root.toggle()
    }
}
