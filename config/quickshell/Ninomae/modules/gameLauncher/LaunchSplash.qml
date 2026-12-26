import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets

/**
 * Launch drawer: when a game is started from the launcher, a drawer slides out of the middle of the
 * bar (like the volume pop-up): the game's hero art with its logo big in the middle, and joined under it the volume
 * pop-up's row of flat pieces: what Steam is doing right now (updating, cloud sync, processing shaders…) over how
 * long it's been, steps lit to its progress (a light runs along them while there's no number), then the percentage
 * in its own piece. scripts/game-launcher/launch_watch.py follows the launch. Once one of the game's own
 * windows opens (Steam's dialogs and other apps don't count) it slides back at once, ticking
 * "Launched" on the way. It stays up until then, pointer or not. If the game quits before showing a
 * window, or Steam can't start it, the row turns into one red piece that says why, with Retry. Stays on the screen it opened on, and never
 * takes keyboard focus.
 * While Steam processes Vulkan shaders it brings its main window up to ask about them: that waits on a hidden
 * workspace instead, and the drawer has Skip (Steam's, through the shell's plugin in Steam). A window rule the
 * launch turns on puts it there as it opens, so it never shows on screen first.
 * Off in Settings → Launcher (Config.options.gameLauncher.launchAnimation).
 */
Scope {
    id: root
    property var game: null
    property bool shown: false
    property string screenName: "" // The focused monitor when the launch started
    property real launchedAt: 0
    property int elapsed: 0 // Seconds since the launch

    // From launch_watch.py: preparing | updating | setup | cloud | shaders | choose | starting
    // | exited | failed. "window" shows launched, "timeout" and "cancelled" (Steam's Cancel while shaders
    // processed) just close the drawer
    property string stage: "starting"
    property real progress: -1 // 0–1, -1 when there's no number
    property string error: ""
    property string logFile: "" // What the game printed, when it closed before its window (launch_watch.py)
    readonly property bool failedState: isFailure(stage)
    readonly property bool canSkip: stage === "shaders" && (game?.id ?? "").startsWith("steam_")
    function isFailure(stage) { return stage === "exited" || stage === "failed"; }
    readonly property bool launched: stage === "launched"
    // Games the watcher can't follow (not Steam or Lutris): the first new window that isn't Steam's
    property bool _fallback: false

    function stageText(stage) {
        switch (stage) {
        case "preparing": return Translation.tr("Getting ready");
        case "updating": return progress >= 0 ? Translation.tr("Updating") : Translation.tr("Checking for updates");
        case "setup": return Translation.tr("Running first-time setup");
        case "cloud": return Translation.tr("Syncing cloud saves");
        case "shaders": return Translation.tr("Processing shaders");
        case "choose": return Translation.tr("Pick a launch option in Steam");
        case "exited": return error || Translation.tr("Closed before its window opened"); // Why, as the title
        case "failed": return Translation.tr("Steam couldn't start it");
        case "launched": return Translation.tr("Launched");
        default: return elapsed >= 20 ? Translation.tr("Still starting") : Translation.tr("Starting");
        }
    }
    // The small line under it: how long it's been, or the rest of what went wrong
    function stageDetail(stage) {
        if (stage === "exited" && error) return Translation.tr("Closed before its window opened");
        if (stage === "failed" && error) return error;
        if (isFailure(stage) || stage === "launched") return Translation.tr("After %1").arg(elapsedText);
        return Translation.tr("%1 so far").arg(elapsedText);
    }
    function stageIcon(stage) {
        switch (stage) {
        case "preparing": return "hourglass_top";
        case "updating": return "download";
        case "setup": return "build";
        case "cloud": return "cloud_sync";
        case "shaders": return "memory";
        case "choose": return "list";
        case "exited": case "failed": return "error";
        case "launched": return "check";
        default: return "rocket_launch";
        }
    }
    readonly property string elapsedText: `${Math.floor(elapsed / 60)}:${String(elapsed % 60).padStart(2, "0")}`

    readonly property var _customArt: game ? GameLauncherService.getCustomArt(game.id) : ({})
    readonly property string coverSource: {
        if ((_customArt.boxArt ?? "").startsWith("/")) return _customArt.boxArt;
        return (game?.boxArt ?? "").startsWith("/") ? game.boxArt : "";
    }
    // The banner: the same art as the details page's, else the cover (blurred)
    readonly property string bannerSource: {
        if (!game) return "";
        if ((_customArt.heroArt ?? "").startsWith("/")) return _customArt.heroArt;
        if ((game.heroArt ?? "").startsWith("/")) return game.heroArt;
        if ((game.derivedHeroArt ?? "").length > 0) return game.derivedHeroArt;
        return coverSource;
    }
    // A banner that won't open (a path worked out from the cover's that isn't there): the cover
    property string brokenBanner: ""
    readonly property string heroSource: bannerSource === brokenBanner ? coverSource : bannerSource
    readonly property bool heroIsCover: heroSource !== "" && heroSource === coverSource
    readonly property string logoSource: GameLauncherService.logoArt(game) // A custom logo, else Steam's

    function _stopAll() {
        watcher.running = false;
        previewStep.stop();
        failTime.stop();
    }
    function dismiss() {
        root.shown = false;
        _stopAll();
        _restoreSteam(root.stage === "launched");
    }
    function start(game) {
        _stopAll();
        _restoreSteam(false); // A launch before this one, still on its shaders
        root.game = game;
        root.launchedAt = Date.now();
        root.elapsed = 0;
        root.stage = "starting";
        root.progress = -1;
        root.error = "";
        root.logFile = "";
        root._sawShaders = false;
        if (!root.shown) root.screenName = Hyprland.focusedMonitor?.name ?? ""; // A retry stays put
        root.shown = true;
        const id = game?.id ?? "";
        const args = id.startsWith("steam_") ? ["steam", id.substring(6), (GameLauncherService.steamPaths(game)?.manifest ?? "")]
            : id.startsWith("lutris_") ? ["lutris", game.name] : null;
        root._fallback = args === null;
        if (args) {
            watcher.command = ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/launch_watch.py"), ...args];
            watcher.running = true;
            if (args[0] === "steam") _steamRule(true);
        }
    }
    // A made-up launch, to see every state without starting anything (IPC previewSplash).
    // Any query ending in "!" ends on a failure instead of launching
    function preview(game, fail) {
        start(game);
        watcher.running = false;
        root._fallback = false;
        previewStep.fail = fail;
        previewStep.step = 0;
        _steamRule(false); // Nothing is launched
        previewStep.restart();
    }
    // The game's window is up: get out of its way at once, showing the check as the drawer goes
    function _succeed() {
        root.stage = "launched";
        if (root.progress >= 0) root.progress = 1; // Without a number the steps just all light: the row keeps its layout
        dismiss();
    }
    function _onStatus(s) {
        if (s.stage === "window") { _succeed(); return; }
        if (s.stage === "timeout" || s.stage === "cancelled") { dismiss(); return; }
        root.stage = s.stage;
        root.progress = s.progress ?? -1;
        root.error = s.error ?? "";
        root.logFile = s.log ?? "";
        if (root.failedState) { failTime.restart(); _restoreSteam(false); } // Steam may have more to say
        if (root.stage === "choose") _restoreSteam(false); // Its window asks which launch option
        if (root.stage === "shaders" && watcher.running) { root._sawShaders = true; _hideSteamWindows(); } // A real launch, not a preview
    }

    // ── Steam's window during a launch ──
    // Steam's main window (class steam, title Steam), as hidden: address → the workspace to put it back on, or
    // "" if it opened during this launch (then it goes back to the tray once the game is up)
    property var _hiddenSteam: ({})
    property var _openedSteam: ({}) // Addresses of the ones that opened during this launch
    // This launch went through shaders: Steam's window opening after that is still its own, even once the step
    // is over (a quick one passes in under a second, before the window has opened)
    property bool _sawShaders: false
    readonly property string _hideName: "steamlaunch" // As Steam's "Launching..." dialog's rule
    readonly property string _hideWorkspace: "special:" + _hideName
    function _isSteamMain(w) { return w?.class === "steam" && w?.title === "Steam"; }
    function _moveWindow(address, workspace) {
        Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${workspace}", follow = false, window = "address:${address}" })`);
    }
    function _hideSteam(address, workspace) {
        if (root._hiddenSteam[address] !== undefined) return;
        root._hiddenSteam = Object.assign({}, root._hiddenSteam, { [address]: workspace });
        root._moveWindow(address, root._hideWorkspace);
    }
    function _hideSteamWindows() {
        for (const w of HyprlandData.windowList ?? [])
            if (root._isSteamMain(w) && !w.workspace?.name?.startsWith("special:"))
                root._hideSteam(w.address, root._openedSteam[w.address] ? "" : w.workspace.name);
    }
    // Steam's main window straight to the hidden workspace as it opens, for the length of a launch: moved
    // there after it opened, it showed for a moment. A Hyprland rule, turned on and off by name (the same
    // name updates the one rule), and off again whenever the windows come back. Its activation is ignored: Steam
    // asks for focus as it opens, and focusing it would open the hidden workspace on screen
    property bool _steamRuleOn: false
    function _steamRule(on) {
        root._steamRuleOn = on;
        Quickshell.execDetached(["hyprctl", "eval", `hl.window_rule({ name = "ninomae-steam-during-launch", match = { class = "^steam$", title = "^Steam$" }, workspace = "${root._hideWorkspace} silent", no_initial_focus = true, no_anim = true, suppress_event = "activate activatefocus", enabled = ${on} })`]);
    }
    // The shell restarted during a launch: Steam's window mustn't stay hidden. The rule goes off, and any main
    // window still on the hidden workspace (where the restart left it, with no record of it) comes back
    Component.onCompleted: _steamRule(false)
    Process {
        running: true
        command: ["hyprctl", "-j", "--batch", "clients; activeworkspace"] // Quickshell's own may not be in yet
        stdout: StdioCollector {
            onStreamFinished: {
                let windows, back;
                try {
                    const [clients, active] = text.split("\n\n\n");
                    windows = JSON.parse(clients);
                    back = JSON.parse(active).name;
                } catch (e) { return; }
                for (const w of windows)
                    if (root._isSteamMain(w) && w.workspace?.name === root._hideWorkspace)
                        root._moveWindow(w.address, back);
            }
        }
    }
    // The launch is over (or the drawer gone, Skip with it): Steam's window back, or to the tray if it only
    // opened to ask about shaders and the game is up
    function _restoreSteam(launched) {
        if (root._steamRuleOn) _steamRule(false);
        openedCheck.stop();
        root._openedSteam = ({});
        if (Object.keys(root._hiddenSteam).length === 0) return;
        const back = Hyprland.focusedWorkspace?.name ?? "";
        for (const [address, workspace] of Object.entries(root._hiddenSteam)) {
            if (workspace === "" && launched)
                Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${address}" })`); // Steam keeps running
            else
                root._moveWindow(address, workspace || back);
        }
        root._hiddenSteam = ({});
    }
    Connections {
        target: Hyprland
        enabled: root.shown && watcher.running
        function onRawEvent(event) {
            // Something showed the hidden workspace (Steam asking focus for a window it was moved to, which the
            // rule's ignoring doesn't cover): hidden again at once. "activespecial": workspace,monitor
            if (event.name === "activespecial") {
                if (event.data.startsWith(root._hideWorkspace + ",") && (root._steamRuleOn || Object.keys(root._hiddenSteam).length > 0))
                    Hyprland.dispatch(`hl.dsp.workspace.toggle_special("${root._hideName}")`);
                return;
            }
            if (event.name !== "openwindow") return; // address,workspace,class,title
            const [address, , windowClass, title] = event.data.split(",");
            if (!root._isSteamMain({ class: windowClass, title: title })) return;
            root._openedSteam = Object.assign({}, root._openedSteam, { ["0x" + address]: true });
            // The rule already put it on the hidden workspace: noted, so it comes back (or goes to the tray)
            if (root.stage === "shaders" || root._steamRuleOn) root._hideSteam("0x" + address, "");
            if (!root._sawShaders) openedCheck.restart();
        }
    }
    // The rule is on for the whole launch, since Steam opens its window for shaders before the watcher can
    // say so. One that opens and isn't followed by shaders was opened by you (from the tray during a long
    // update): it comes back where you are, focused, and is yours again (not closed when the game's up)
    Timer {
        id: openedCheck
        interval: 2000 // The watcher sees shaders start well within this (it checks every quarter second)
        onTriggered: {
            if (root._sawShaders) return;
            const back = Hyprland.focusedWorkspace?.name ?? "";
            const hidden = Object.assign({}, root._hiddenSteam);
            const opened = Object.assign({}, root._openedSteam);
            for (const address of Object.keys(root._openedSteam)) {
                if (hidden[address] === undefined) continue;
                root._moveWindow(address, back);
                Hyprland.dispatch(`hl.dsp.focus({ window = "address:${address}" })`);
                delete hidden[address];
                delete opened[address];
            }
            root._hiddenSteam = hidden;
            root._openedSteam = opened;
        }
    }
    function skipShaders() {
        if (skipProc.running || !root.game) return;
        skipProc.command = ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/steam_control.py"), "skip-shaders", root.game.id.substring(6)];
        skipProc.running = true;
    }
    Process {
        id: skipProc
        onExited: exitCode => {
            if (exitCode === 0) return; // The watcher sees the launch move on
            console.warn("[LaunchSplash] Skip didn't reach Steam: its window comes back, with its own Skip");
            root._restoreSteam(false);
        }
    }

    Connections {
        target: GameLauncherService
        function onGameLaunching(game) {
            if (!(Config.options.gameLauncher.launchAnimation ?? true)) return;
            root.start(game);
        }
    }
    Process {
        id: watcher
        stdout: SplitParser {
            onRead: line => {
                let s;
                try { s = JSON.parse(line); } catch (e) { return; }
                root._onStatus(s);
            }
        }
    }
    Connections { // Fallback for games the watcher can't follow
        target: Hyprland
        enabled: root.shown && root._fallback
        function onRawEvent(event) {
            if (event.name !== "openwindow" || Date.now() - root.launchedAt < 400) return;
            const windowClass = (event.data.split(",")[2] ?? "").toLowerCase();
            if (windowClass === "steam" || windowClass === "steamwebhelper") return;
            root._succeed();
        }
    }
    Timer { // The fallback has no other way to know: give up after a while
        interval: 30000
        running: root.shown && root._fallback
        onTriggered: root.dismiss()
    }
    Timer { // A failure stays up long enough to read and retry, and while the pointer is on it
        id: failTime
        interval: 12000
        onTriggered: hoverArea.hovered ? restart() : root.dismiss()
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.shown && !root.failedState && !root.launched
        onTriggered: root.elapsed = Math.round((Date.now() - root.launchedAt) / 1000)
    }
    Timer {
        id: previewStep
        property int step: 0
        property bool fail: false
        readonly property var steps: [
            { stage: "preparing", progress: -1 }, { stage: "updating", progress: 0.2 }, { stage: "updating", progress: 0.65 },
            { stage: "cloud", progress: -1 }, { stage: "shaders", progress: 0.1 }, { stage: "shaders", progress: 0.94 },
            { stage: "starting", progress: -1 }
        ]
        interval: 1400
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (step >= steps.length) {
                stop();
                // A failure as a real one reads: with why (a missing DLL, a cause launch_watch.py looks for)
                root._onStatus(fail ? { stage: "exited", error: "Missing MSVCP140.dll" }
                                    : { stage: "window" });
                return;
            }
            root._onStatus(steps[step++]);
        }
    }

    PanelWindow {
        id: drawer
        readonly property real sideMargin: 40 // Room for the gooey joins beside the drawer
        readonly property real padding: 10
        readonly property real bottomRadius: 34
        readonly property real gap: 3 // Between the joined pieces
        readonly property real outerCorner: bottomRadius - padding
        readonly property real innerCorner: 6 // Where two pieces meet
        readonly property real hiddenExtra: 60
        readonly property real barBottom: GlobalStates.drawerTopOn(screen) // Below the bar, or near the top without one
        readonly property real panelWidth: card.width + padding * 2
        readonly property real fullHeight: card.height + padding * 2

        // 0 = out, 1 = tucked under the bar
        readonly property bool opening: root.shown && readiness.ready
        property real offsetScale: opening ? 0 : 1
        Behavior on offsetScale {
            NumberAnimation {
                duration: root.shown ? Appearance.animationCurves.drawerOpenDuration : Appearance.animationCurves.drawerCloseDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.shown ? Appearance.animationCurves.drawerOpen : Appearance.animationCurves.drawerClose
            }
        }
        readonly property real drawerTop: -(fullHeight + hiddenExtra) * offsetScale
        readonly property real drawerY: Math.min(0, drawerTop)
        readonly property real drawerHeight: fullHeight + Math.max(0, drawerTop) // Overshoot stretches
        readonly property real visibleHeight: Math.max(0, drawerY + drawerHeight)

        // Entrance: the art settles, then the logo and the row arrive in turn
        property real entrance: 1
        onOpeningChanged: if (opening) { entrance = 0; entranceAnim.restart(); }
        NumberAnimation {
            id: entranceAnim
            target: drawer; property: "entrance"
            from: 0; to: 1
            duration: 800
        }
        // 0–1 for a part that starts `delay` into the entrance, eased out
        function reveal(delay) {
            const t = Math.max(0, Math.min(1, (entrance - delay) / 0.5));
            return 1 - Math.pow(1 - t, 3);
        }

        // The step on screen: follows root.stage, but swaps with a slide while the drawer is out
        property string shownStage: "starting"
        readonly property bool shownFailed: root.isFailure(shownStage)
        property real swapOpacity: 1
        property real swapShift: 0
        Connections {
            target: root
            function onStageChanged() {
                const launched = root.stage === "launched"; // The drawer is already on its way out: no slide
                if (drawer.visible && drawer.offsetScale <= 0.5 && !launched) {
                    swapAnim.restart();
                    return;
                }
                swapAnim.stop();
                drawer.swapOpacity = 1;
                drawer.swapShift = 0;
                drawer.shownStage = root.stage;
                if (launched) discPop.restart();
            }
        }
        SequentialAnimation {
            id: swapAnim
            ParallelAnimation {
                NumberAnimation { target: drawer; property: "swapOpacity"; to: 0; duration: 120; easing.type: Easing.InCubic }
                NumberAnimation { target: drawer; property: "swapShift"; to: -6; duration: 120; easing.type: Easing.InCubic }
            }
            ScriptAction {
                script: {
                    drawer.shownStage = root.stage;
                    drawer.swapShift = 6;
                }
            }
            ParallelAnimation {
                NumberAnimation { target: drawer; property: "swapOpacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { target: drawer; property: "swapShift"; to: 0; duration: 220; easing.type: Easing.OutCubic }
            }
        }

        visible: root.shown || offsetScale < 1 // Stay mapped while retracting
        screen: Quickshell.screens.find(s => s.name === root.screenName) ?? null
        color: "transparent"
        WlrLayershell.namespace: "quickshell:launchSplash"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None // Never take the game's input
        anchors.top: true // Horizontally centred
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        margins.top: barBottom // Directly below the bar
        implicitWidth: panelWidth + sideMargin * 2
        implicitHeight: Math.ceil(fullHeight * 1.12) // Headroom for the overshoot stretch
        mask: Region { item: maskArea }

        Item {
            id: maskArea
            x: drawer.sideMargin
            width: drawer.panelWidth
            height: drawer.visibleHeight
            HoverHandler { id: hoverArea } // A failure stays while the pointer is on it
        }

        Item {
            anchors.fill: parent
            clip: true

            DrawerReadiness {
                id: readiness
                active: drawer.visible
            }
            DrawerBackground {
                followBar: true // A card while there's no bar (a fullscreen game)
                id: background
                anchors.fill: parent
                active: drawer.visible
                drawerX: drawer.sideMargin
                drawerY: drawer.drawerY
                drawerWidth: drawer.panelWidth
                drawerHeight: drawer.drawerHeight
                drawerRadius: Math.min(drawer.bottomRadius, drawer.visibleHeight / 2)
                fallbackRadius: drawer.bottomRadius
            }

            Item {
                id: card
                x: drawer.sideMargin + drawer.padding
                y: drawer.drawerY + drawer.padding
                width: 520
                height: art.height + drawer.gap + row.height
                opacity: 1 - drawer.offsetScale
                transform: Matrix4x4 { matrix: background.deformMatrix } // Wobble with the blob

                ClippingRectangle {
                    id: art
                    width: parent.width
                    height: 140
                    topLeftRadius: drawer.outerCorner
                    topRightRadius: drawer.outerCorner
                    bottomLeftRadius: drawer.innerCorner
                    bottomRightRadius: drawer.innerCorner
                    color: Appearance.m3colors.darkmode ? Qt.rgba(1, 1, 1, 0.05) : Appearance.colors.colArtShade // Until the banner is there: its words are white

                    Image { // The banner: settles from a slight zoom, then drifts slowly side to side
                        id: hero
                        property real loaded: status === Image.Ready ? 1 : 0
                        Behavior on loaded { NumberAnimation { duration: 350 } }
                        width: parent.width * 1.12
                        height: parent.height * 1.12
                        y: (parent.height - height) / 2
                        source: root.heroSource
                        onStatusChanged: if (status === Image.Error && !root.heroIsCover) root.brokenBanner = root.bannerSource
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: root.heroIsCover ? 240 : Math.ceil(width * Screen.devicePixelRatio) // A cover gets blurred: small is fine
                        visible: status === Image.Ready
                        opacity: loaded * drawer.reveal(0)
                        scale: 1 + 0.1 * (1 - drawer.reveal(0))
                        layer.enabled: visible && root.heroIsCover // A cover stretched this wide only works blurred
                        layer.effect: MultiEffect {
                            blurEnabled: true
                            blur: 1.0
                            blurMax: 32
                            saturation: 0.35
                        }
                        SequentialAnimation on x {
                            running: drawer.visible && hero.visible && !drawer.shownFailed // Still once it failed: nothing to redraw
                            loops: Animation.Infinite
                            NumberAnimation { to: card.width - hero.width; duration: 10000; easing.type: Easing.InOutSine }
                            NumberAnimation { from: card.width - hero.width; to: 0; duration: 10000; easing.type: Easing.InOutSine }
                        }
                    }
                    // Shade so the logo reads on any art (the background colour can be translucent: made solid here): darker
                    // at the bottom and in the middle, where it sits
                    Rectangle {
                        id: scrim
                        anchors.fill: parent
                        readonly property color base: Appearance.colors.colArtShade
                        function shade(a) { return Qt.rgba(base.r, base.g, base.b, a); }
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: scrim.shade(0.1) }
                            GradientStop { position: 1.0; color: scrim.shade(0.55) }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: scrim.shade(0) }
                            GradientStop { position: 0.5; color: scrim.shade(0.45) }
                            GradientStop { position: 1.0; color: scrim.shade(0) }
                        }
                    }
                    Rectangle { // Its fine rim
                        anchors.fill: parent
                        topLeftRadius: art.topLeftRadius
                        topRightRadius: art.topRightRadius
                        bottomLeftRadius: art.bottomLeftRadius
                        bottomRightRadius: art.bottomRightRadius
                        color: "transparent"
                        border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) }
                    }

                    Item { // Logo, else the name, with a soft shadow to stand out from the art
                        anchors { fill: parent; leftMargin: 60; rightMargin: 60; topMargin: 16; bottomMargin: 16 }
                        opacity: drawer.reveal(0.15)
                        transform: Translate { y: 8 * (1 - drawer.reveal(0.15)) }
                        layer.enabled: drawer.visible
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: scrim.base
                            shadowBlur: 0.6
                            shadowOpacity: 0.7
                        }
                        Image {
                            id: logo
                            anchors.fill: parent
                            source: root.logoSource
                            // Cropped to what shows, so the logo itself sits centred (Warframe's has 22 px of nothing
                            // above it and 64 below). In the file's own pixels: no sourceSize (logos are small)
                            sourceClipRect: GameLauncherService.logoClip(root.logoSource)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            mipmap: true // Drawn well below its size
                            visible: status === Image.Ready
                        }
                        StyledText {
                            anchors.fill: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            visible: !logo.visible
                            text: root.game?.name ?? ""
                            font.family: Appearance.font.family.title
                            font.pixelSize: text.length > 60 ? Appearance.font.pixelSize.normal : text.length > 32 ? Appearance.font.pixelSize.huge : Appearance.font.pixelSize.hugeass // A long one smaller, not cut
                            font.weight: Font.Black
                            color: "white"
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                        }
                    }
                }

                Item { // What it's doing, the figure and Skip as joined pieces. Or what went wrong, in one red piece
                    id: row
                    readonly property color tint: drawer.shownFailed ? Appearance.colors.colError : Appearance.colors.colPrimary
                    readonly property bool counted: root.progress >= 0 && !drawer.shownFailed
                    readonly property bool skippable: root.canSkip && drawer.shownStage === "shaders"
                    y: art.height + drawer.gap
                    width: parent.width
                    height: 56
                    opacity: drawer.reveal(0.3)
                    transform: Translate { y: 8 * (1 - drawer.reveal(0.3)) }

                    Rectangle { // The step
                        id: main
                        readonly property real endCorner: row.counted || row.skippable ? drawer.innerCorner : drawer.outerCorner
                        width: parent.width - (row.counted ? figure.width + drawer.gap : 0) - (row.skippable ? skip.width + drawer.gap : 0)
                        height: parent.height
                        topLeftRadius: drawer.innerCorner
                        topRightRadius: drawer.innerCorner
                        bottomLeftRadius: drawer.outerCorner
                        bottomRightRadius: endCorner
                        color: drawer.shownFailed ? ColorUtils.transparentize(row.tint, 0.9) : Appearance.ink(0.045)
                        border { width: 1; color: drawer.shownFailed ? ColorUtils.transparentize(row.tint, 0.78) : Appearance.ink(0.08) }
                        Behavior on color { ColorAnimation { duration: 200 } }

                        Rectangle { // The disc's glow
                            anchors { fill: disc; margins: -4 }
                            radius: width / 2
                            color: ColorUtils.transparentize(row.tint, 0.8)
                        }
                        Rectangle {
                            id: disc
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 38
                            height: 38
                            radius: 19
                            color: row.tint
                            Behavior on color { ColorAnimation { duration: 200 } }
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: root.stageIcon(drawer.shownStage)
                                iconSize: 18
                                fill: 1
                                color: drawer.shownFailed ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
                                opacity: drawer.swapOpacity
                            }
                            SequentialAnimation {
                                id: discPop
                                NumberAnimation { target: disc; property: "scale"; to: 1.15; duration: 140; easing.type: Easing.OutCubic }
                                NumberAnimation { target: disc; property: "scale"; to: 1; duration: 260; easing.type: Easing.OutBack }
                            }
                        }
                        Column {
                            anchors {
                                left: disc.right; leftMargin: 14
                                right: drawer.shownFailed ? failButtons.left : stepRow.left; rightMargin: 10
                                verticalCenter: parent.verticalCenter
                                verticalCenterOffset: drawer.swapShift
                            }
                            opacity: drawer.swapOpacity
                            StyledText {
                                id: stepText
                                width: parent.width
                                text: root.stageText(drawer.shownStage)
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colInk
                                elide: Text.ElideRight
                                HoverHandler { id: stepHover }
                                StyledToolTip { // A reason that doesn't fit, in full
                                    extraVisibleCondition: stepHover.hovered && stepText.truncated
                                    text: stepText.text
                                }
                            }
                            StyledText {
                                width: parent.width
                                text: root.stageDetail(drawer.shownStage)
                                font.pixelSize: 11
                                font.features: { "tnum": 1 } // Digits keep their width as it counts
                                color: drawer.shownFailed ? ColorUtils.mix(Appearance.colors.colSubtextGlass, Appearance.colors.colError, 0.5) : Appearance.colors.colSubtextGlass
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle { // The newest step's glow, gliding to it
                            x: stepRow.x + Math.max(0, stepRow.litCount - 1) * (6 + stepRow.spacing) - 3
                            y: stepRow.y - 3
                            width: 12
                            height: 24
                            radius: 6
                            color: ColorUtils.transparentize(row.tint, 0.75)
                            visible: row.counted && stepRow.litCount > 0
                            Behavior on x { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                        }
                        Row { // Lit to the progress, or a light running along while there's no number
                            id: stepRow
                            readonly property int count: row.counted ? 15 : 22
                            readonly property int litCount: root.launched ? count : Math.round(Math.min(1, Math.max(0, root.progress)) * count)
                            property int head: 0 // The running light's middle
                            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            spacing: 3
                            visible: !drawer.shownFailed
                            Timer { // Step by step, not every frame
                                interval: 70
                                repeat: true
                                running: drawer.visible && stepRow.visible && !row.counted && !root.launched
                                onTriggered: stepRow.head = stepRow.head > stepRow.count + 3 ? -3 : stepRow.head + 1
                            }
                            Repeater {
                                model: stepRow.count
                                Rectangle {
                                    required property int index
                                    readonly property int away: Math.abs(index - stepRow.head)
                                    width: 6
                                    height: 18
                                    radius: 3
                                    color: row.counted || root.launched
                                        ? (index >= stepRow.litCount ? Appearance.ink(0.08)
                                            : index === stepRow.litCount - 1 ? row.tint : ColorUtils.transparentize(row.tint, 0.4))
                                        : away > 2 ? Appearance.ink(0.08) : ColorUtils.transparentize(row.tint, [0, 0.4, 0.75][away])
                                    Behavior on color { ColorAnimation { duration: row.counted ? 140 : 50 } } // The running light moves on every 70 ms
                                }
                            }
                        }

                        Row { // Retry, what it printed, close: joined, the icons' names on tooltips
                            id: failButtons
                            anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            enabled: drawer.shownFailed
                            opacity: drawer.shownFailed ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 220 } }
                            Repeater {
                                model: [
                                    { key: "retry" },
                                    { key: "log", symbol: "description", tip: Translation.tr("Open the log") }, // Its last lines are the likeliest why
                                    { key: "close", symbol: "close", tip: Translation.tr("Dismiss") }
                                ].filter(b => b.key !== "log" || root.logFile !== "")
                                Rectangle {
                                    id: failButton
                                    required property var modelData
                                    readonly property bool lead: modelData.key === "retry"
                                    readonly property real startCorner: lead ? 17 : 5
                                    readonly property real endCorner: modelData.key === "close" ? 17 : 5
                                    width: lead ? retryLabel.implicitWidth + 28 : 34
                                    height: 34
                                    topLeftRadius: startCorner
                                    bottomLeftRadius: startCorner
                                    topRightRadius: endCorner
                                    bottomRightRadius: endCorner
                                    color: lead ? (failArea.containsMouse ? Qt.lighter(Appearance.colors.colPrimary, 1.1) : Appearance.colors.colPrimary)
                                        : Appearance.ink(failArea.containsMouse ? 0.12 : 0.07)
                                    border { width: lead ? 0 : 1; color: Appearance.ink(0.08) }
                                    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                                    StyledText {
                                        id: retryLabel
                                        visible: failButton.lead
                                        anchors.centerIn: parent
                                        text: Translation.tr("Retry")
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: Appearance.colors.colOnPrimary
                                    }
                                    MaterialSymbol {
                                        visible: !failButton.lead
                                        anchors.centerIn: parent
                                        text: failButton.modelData.symbol ?? ""
                                        iconSize: 17
                                        fill: 1
                                        color: Appearance.colors.colInk
                                    }
                                    MouseArea {
                                        id: failArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const key = failButton.modelData.key;
                                            if (key === "retry")
                                                GameLauncherService.launchGame(root.game, GameLauncherService.lastLaunchOption[root.game?.id] ?? -1);
                                            else if (key === "log")
                                                Quickshell.execDetached(["xdg-open", root.logFile]);
                                            else
                                                root.dismiss();
                                        }
                                    }
                                    StyledToolTip {
                                        extraVisibleCondition: failArea.containsMouse && !failButton.lead
                                        text: failButton.modelData.tip ?? ""
                                    }
                                }
                            }
                        }
                    }

                    Rectangle { // The percentage
                        id: figure
                        visible: row.counted
                        x: main.width + drawer.gap
                        width: 75
                        height: parent.height
                        radius: drawer.innerCorner
                        bottomRightRadius: row.skippable ? drawer.innerCorner : drawer.outerCorner
                        color: ColorUtils.transparentize(row.tint, 0.84)
                        border { width: 1; color: Appearance.ink(0.08) }
                        Row {
                            anchors.centerIn: parent
                            spacing: 1
                            StyledText {
                                id: number
                                text: Math.round(root.progress * 100)
                                font.pixelSize: Appearance.font.pixelSize.normal
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: Appearance.font.variableAxes.numbersBold
                                font.features: { "tnum": 1 }
                                color: row.tint
                            }
                            StyledText {
                                anchors.baseline: number.baseline
                                text: "%"
                                font.pixelSize: 11
                                color: ColorUtils.transparentize(row.tint, 0.25)
                            }
                        }
                    }

                    Rectangle { // Skip, while shaders process
                        id: skip
                        visible: row.skippable
                        anchors.right: parent.right
                        width: Math.max(70, skipLabel.implicitWidth + 32)
                        height: parent.height
                        radius: drawer.innerCorner
                        bottomRightRadius: drawer.outerCorner
                        enabled: !skipProc.running
                        opacity: enabled ? 1 : Appearance.fadeOff
                        color: skipArea.containsMouse ? Qt.lighter(Appearance.colors.colPrimary, 1.1) : Appearance.colors.colPrimary
                        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                        StyledText {
                            id: skipLabel
                            anchors.centerIn: parent
                            text: Translation.tr("Skip")
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnPrimary
                        }
                        MouseArea {
                            id: skipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.skipShaders()
                        }
                        StyledToolTip {
                            extraVisibleCondition: skipArea.containsMouse
                            text: Translation.tr("Start now and build shaders while you play")
                        }
                    }
                }
            }
        }
    }
}
