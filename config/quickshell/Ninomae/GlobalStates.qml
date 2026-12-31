import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
pragma Singleton
pragma ComponentBehavior: Bound
Singleton {
    id: root
    property bool barOpen: true
    // Whether the bar is there on a screen: on, and no fullscreen window (a game) over it. The drawers
    // that grow out of it stand on their own as cards while it isn't (DrawerBackground's followBar)
    function barShownOn(screen) {
        if (!barOpen) return false;
        if (!screen) return true;
        return !(Hyprland.monitorFor(screen)?.activeWorkspace?.toplevels?.values ?? []).some(w => w.wayland?.fullscreen);
    }
    // The layer for what hangs from the bar (its drawers, the sidebar, app search): under the bar while it shows, so
    // Hyprland's blur behind their glass doesn't take the bar's edge in (a light band at the join); over a fullscreen
    // game, where there's no bar, on top
    function drawerLayer(screen) {
        return barShownOn(screen) ? WlrLayer.Top : WlrLayer.Overlay;
    }
    // On a screen wider than Settings → Bar's shape (an ultrawide), the bar keeps to the screen's middle, as on a
    // monitor of that shape: each side set in this far, in px. The drawers at its ends (sidebar, notifications, the
    // bar's drop-downs) keep inside it too. 0 on anything narrower, or under 100 px in
    readonly property var wideMiddleShapes: ({ "21:9": 43 / 18, "16:9": 16 / 9 }) // 21:9 as 3440 × 1440
    function barInsetOn(screen) {
        const k = wideMiddleShapes[Config.options.bar.wideMiddle ?? ""];
        if (!k || !screen) return 0;
        const inset = Math.round((screen.width - screen.height * k) / 2);
        return inset >= 100 ? inset : 0;
    }
    // The bar along the bottom (Settings → Bar): its drawers rise from the bottom edge instead (BarSideFlip)
    readonly property bool barAtBottom: Config.options.bar.bottom ?? false
    // Where a drawer's top goes: right below the bar, or near the screen's top edge while there's none
    readonly property real barBottom: Appearance.sizes.barHeight - (Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut : 0)
    function drawerTopOn(screen) { return barShownOn(screen) ? barBottom : 10; }
    // The drawers that join the bar (DrawerBackground, app search): each has a `barJoin`, { screen (name), left,
    // right } in screen pixels or null, and the bar's bottom rim leaves room for each so their edge light runs on into
    // it. The drawers themselves are kept, not their numbers, so one that goes (a reload) takes its join with it
    property var drawerJoinSources: []
    function addDrawerJoin(source) {
        drawerJoinSources = drawerJoinSources.filter(s => s && s !== source).concat([source]);
    }
    function removeDrawerJoin(source) {
        drawerJoinSources = drawerJoinSources.filter(s => s && s !== source);
    }
    // Theme change (modules/themeTransition): the wallpaper keeps its look while true, and where the new look
    // opens from, the cursor (global coordinates)
    property bool themeHold: false
    property real themeRevealX: 0
    property real themeRevealY: 0
    property bool gameLauncherOpen: false
    property bool gameOverlayOpen: false // The in-game overlay (modules/gameOverlay, Super+Shift+G)
    property bool gameLauncherAside: false
    property bool sidebarRightOpen: false
    property bool sidebarMoreOpen: false // The sidebar's ⋯ menu: its ⋯ lit while it's open
    // Quick settings window (modules/controlCenter): Sound, Wi-Fi, Bluetooth, Display. The sidebar tiles open it at theirs
    property bool controlCenterOpen: false
    readonly property string controlCenterTitle: "Control centre" // Its window's: the rule in window-rules.default.json matches it
    property string controlCenterSection: "sound"
    signal controlCenterRaiseRequested() // Asked to open while it's open: its window comes forward
    function openControlCenter(section) {
        if (section) controlCenterSection = section;
        sidebarRightOpen = false;
        if (controlCenterOpen) controlCenterRaiseRequested();
        controlCenterOpen = true;
    }
    property bool calendarOpen: false // The calendar window (modules/calendar)
    property bool sysTrayOpen: false
    property bool mediaControlsOpen: false
    property bool osdBrightnessOpen: false
    property bool osdVolumeOpen: false
    property bool overviewOpen: false
    property bool regionSelectorOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool sessionOpen: false
    property bool superReleaseMightTrigger: true
    onSidebarRightOpenChanged: {
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }
    property real screenZoom: 1
    onScreenZoomChanged: {
        Quickshell.execDetached(["hyprctl", "eval", `hl.config({ cursor = { zoom_factor = ${root.screenZoom} } })`]);
    }
    Behavior on screenZoom {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    GlobalShortcut {
        name: "gameLauncher"
        description: "Toggle game launcher"
        onPressed: {
            root.gameLauncherOpen = !root.gameLauncherOpen
        }
    }
    IpcHandler {
        target: "zoom"
        function zoomIn() {
            screenZoom = Math.min(screenZoom + 0.4, 3.0)
        }
        function zoomOut() {
            screenZoom = Math.max(screenZoom - 0.4, 1)
        }
    }
}