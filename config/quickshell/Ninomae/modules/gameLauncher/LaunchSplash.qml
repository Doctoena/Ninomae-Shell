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
 * bar (like the volume pop-up): the game's hero art with its logo big in the middle, and under it a capsule (S2L1)
 * with what Steam is doing right now (updating, cloud sync, processing shaders…), which fills with its progress as
 * the volume pop-up's does (a light runs along it while there's no number), its percentage and how long
 * it's been. scripts/game-launcher/launch_watch.py follows the launch. Once one of the game's own
 * windows opens (Steam's dialogs and other apps don't count) it slides back at once, ticking
 * "Launched" on the way. It stays up until then, pointer or not. If the game quits before showing a
 * window, or Steam can't start it, it says so with Retry. Stays on the screen it opened on, and never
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
        case "exited": return error ? Translation.tr("Closed: %1").arg(error) : Translation.tr("Closed before its window opened");
        case "failed": return Translation.tr("Steam couldn't start it") + (error ? ` (${error})` : "");
        case "launched": return Translation.tr("Launched");
        default: return elapsed >= 20 ? Translation.tr("Still starting") : Translation.tr("Starting");
        }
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
        root.progress = 1;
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
    readonly property string _hideWorkspace: "special:steamlaunch" // As Steam's "Launching..." dialog's rule
    function _isSteamMain(w) { return w?.class === "steam" && w?.title === "Steam"; }
    function _hideSteam(address, workspace) {
        if (root._hiddenSteam[address] !== undefined) return;
        root._hiddenSteam = Object.assign({}, root._hiddenSteam, { [address]: workspace });
        Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${root._hideWorkspace}", follow = false, window = "address:${address}" })`);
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
                        Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${back}", follow = false, window = "address:${w.address}" })`);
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
                Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${workspace || back}", follow = false, window = "address:${address}" })`);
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
                    Hyprland.dispatch(`hl.dsp.workspace.toggle_special("${root._hideWorkspace.substring(8)}")`);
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
                Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${back}", follow = false, window = "address:${address}" })`);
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

        // Entrance: the art settles, then the logo and the capsule arrive in turn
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
                if (launched) chipPop.restart();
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
            id: stageArea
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
                height: art.height + 8 + capsule.height
                opacity: 1 - drawer.offsetScale
                transform: Matrix4x4 { matrix: background.deformMatrix } // Wobble with the blob

                ClippingRectangle {
                    id: art
                    width: parent.width
                    height: 132
                    radius: drawer.bottomRadius - drawer.padding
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
                            running: drawer.visible && hero.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: 0; to: card.width - hero.width; duration: 10000; easing.type: Easing.InOutSine }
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
                        radius: art.radius
                        color: "transparent"
                        border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) }
                    }

                    Item { // Logo, else the name, with a soft shadow to stand out from the art
                        id: logoArea
                        anchors { fill: parent; leftMargin: 60; rightMargin: 60; topMargin: 14; bottomMargin: 14 }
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

                Rectangle { // What it's doing, filling with its progress. Or what went wrong, with Retry / Log / Dismiss
                    id: capsule
                    readonly property color tint: drawer.shownFailed ? Appearance.colors.colError : Appearance.colors.colPrimary
                    readonly property bool counted: root.progress >= 0 && !drawer.shownFailed
                    y: art.height + 8
                    width: parent.width
                    height: 46
                    radius: height / 2
                    color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
                    border { width: 1; color: Appearance.ink(0.12) }
                    opacity: drawer.reveal(0.3)
                    transform: Translate { y: 8 * (1 - drawer.reveal(0.3)) }

                    LitCapsule { // The progress, or all of it in red on a failure
                        x: 3
                        y: 3
                        height: parent.height - 6
                        width: Math.max(height, (parent.width - 6) * (drawer.shownFailed ? 1 : Math.min(1, Math.max(0, root.progress))))
                        colour: capsule.tint
                        strength: drawer.shownFailed ? 1.3 : 2
                        opacity: capsule.counted || drawer.shownFailed ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 250 } }
                        Behavior on width { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
                    }
                    Rectangle { // No number: a light that runs along
                        id: sweep
                        property real along: 0 // 0–1
                        readonly property bool on: !capsule.counted && !drawer.shownFailed
                        property real shown: on ? 1 : 0 // Animated apart from the sweep, which moves every frame
                        Behavior on shown { NumberAnimation { duration: 250 } }
                        x: 3 + (parent.width - 6 - width) * along
                        y: 3
                        width: 180
                        height: parent.height - 6
                        radius: height / 2
                        visible: shown > 0
                        opacity: shown * Math.min(1, along * 5, (1 - along) * 5) // Fades in and out at the ends
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.5; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                        NumberAnimation on along {
                            running: drawer.visible && sweep.visible
                            loops: Animation.Infinite
                            from: 0; to: 1
                            duration: 1800
                            easing.type: Easing.InOutQuad
                        }
                    }
                    Rectangle { // The step, on a round
                        id: chip
                        x: 7
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32
                        height: 32
                        radius: 16
                        color: capsule.tint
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
                            id: chipPop
                            NumberAnimation { target: chip; property: "scale"; to: 1.25; duration: 140; easing.type: Easing.OutCubic }
                            NumberAnimation { target: chip; property: "scale"; to: 1; duration: 260; easing.type: Easing.OutBack }
                        }
                    }
                    StyledText {
                        id: stepText
                        anchors {
                            left: chip.right; leftMargin: 11
                            right: drawer.shownFailed ? failButtons.left : side.left; rightMargin: 12
                            verticalCenter: parent.verticalCenter
                            verticalCenterOffset: drawer.swapShift
                        }
                        text: root.stageText(drawer.shownStage)
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colInk
                        opacity: drawer.swapOpacity
                        elide: Text.ElideRight
                        HoverHandler { id: stepHover }
                        StyledToolTip { // A reason that doesn't fit, in full
                            extraVisibleCondition: stepHover.hovered && stepText.truncated
                            text: stepText.text
                        }
                    }
                    Row { // The time, the number, and Skip while shaders process
                        id: side
                        anchors { right: parent.right; rightMargin: skip.visible ? 6 : 18; verticalCenter: parent.verticalCenter }
                        spacing: 10
                        opacity: drawer.shownFailed || drawer.shownStage === "launched" ? 0 : 1
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.elapsedText
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.family: Appearance.font.family.numbers
                            font.variableAxes: ({}) // Not Roboto Flex's tuning
                            font.features: { "tnum": 1 } // Digits keep their width as it counts
                            color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.2)
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: capsule.counted
                            text: Math.round(root.progress * 100) + "%"
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.family: Appearance.font.family.numbers
                            font.weight: Font.Bold
                            font.features: { "tnum": 1 }
                            color: Appearance.colors.colInk
                        }
                        GlassStrip {
                            id: skip
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.canSkip && drawer.shownStage === "shaders"
                            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
                            StripAction {
                                implicitHeight: 34
                                first: true
                                last: true
                                lit: true
                                enabled: !skipProc.running
                                label: Translation.tr("Skip")
                                tip: Translation.tr("Start now and build shaders while you play")
                                onClicked: root.skipShaders()
                            }
                        }
                    }
                    GlassStrip {
                        id: failButtons
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
                        enabled: drawer.shownFailed
                        opacity: drawer.shownFailed ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 220 } }
                        StripAction {
                            implicitHeight: 34
                            first: true
                            lit: true
                            label: Translation.tr("Retry")
                            onClicked: GameLauncherService.launchGame(root.game, GameLauncherService.lastLaunchOption[root.game?.id] ?? -1)
                        }
                        StripAction { // What it printed, cleaned up (its last lines are the likeliest why)
                            implicitHeight: 34
                            visible: root.logFile !== ""
                            label: Translation.tr("Log")
                            onClicked: Quickshell.execDetached(["xdg-open", root.logFile])
                        }
                        StripAction {
                            implicitHeight: 34
                            last: true
                            label: Translation.tr("Dismiss")
                            onClicked: root.dismiss()
                        }
                    }
                }
            }
        }
    }
}
