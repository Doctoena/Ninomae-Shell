import qs
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

/**
 * Popup, on hover or a click, that slides out of the top bar as a gooey drawer, the same way the
 * launcher (overview/SearchWidget.qml) does: set hoverTarget and give it the content. With the bar along the bottom
 * it rises out of it instead (GlobalStates.barAtBottom).
 */
LazyLoader {
    id: root
    property Item hoverTarget
    default property Item contentItem
    // false: the caller opens and closes it by binding `wanted` (e.g. the tray overflow, on click)
    property bool openOnHover: true
    // For one opened by a click: a click anywhere else, or Escape, asks the caller to close it (dismissed)
    property bool dismissable: false
    signal dismissed()
    signal keyPressed(var event) // Any other key, for the content (accept it when it's used)

    // Hover with a short grace period: when a popup window maps, Hyprland can briefly take the
    // pointer off the bar (seen on the battery popup); without this the drawer would stutter.
    readonly property bool hovered: !!hoverTarget && hoverTarget.containsMouse
    property bool wanted: false
    onHoveredChanged: {
        if (!openOnHover) return;
        if (hovered) {
            closeDelay.stop();
            if (wanted) return; // Back after the brief leave above: still open
            lastMove = 0;
            settle.restart();
            settleCap.restart();
        } else {
            settle.stop();
            settleCap.stop();
            closeDelay.restart();
        }
    }
    // Opens once the pointer settles on it, not as it sweeps past: aiming slows it down and it lands, so that's
    // ~50 ms after landing. A sweep along the bar never settles, so no drawer slides out and back for it
    readonly property real sweepSpeed: 0.4 // px per ms (400 px/s): faster than this is passing by
    property real lastX: 0
    property real lastY: 0
    property double lastMove: 0
    property Connections moveWatch: Connections { // Held in a property: a plain child would be taken as the loader's component
        target: root.openOnHover ? root.hoverTarget : null
        function onPositionChanged(mouse) {
            if (root.wanted || !root.hovered) return;
            const now = Date.now();
            const dt = Math.max(1, now - root.lastMove);
            const fast = root.lastMove > 0 && Math.hypot(mouse.x - root.lastX, mouse.y - root.lastY) / dt > root.sweepSpeed;
            root.lastX = mouse.x;
            root.lastY = mouse.y;
            root.lastMove = now;
            if (fast) root.settle.restart();
        }
    }
    function settled() {
        settle.stop();
        settleCap.stop();
        if (hovered) wanted = true;
    }
    property Timer settle: Timer {
        interval: 50
        onTriggered: root.settled()
    }
    property Timer settleCap: Timer { // Still moving fast over it after this long: it's wanted anyway
        interval: 300
        onTriggered: root.settled()
    }
    property Timer closeDelay: Timer {
        interval: 200
        onTriggered: if (!root.hovered) root.wanted = false
    }
    // The window is kept from the moment the drawer is wanted until it has slid back under the bar.
    // (Setting a flag on close only if the window was still active raced the window being removed,
    // so the drawer could vanish instead of sliding back; same fix as sessionScreen/SessionScreen.qml.)
    property bool keepWindow: false
    onWantedChanged: if (wanted) keepWindow = true
    property Timer keepWindowTimeout: Timer { // Safety net in case the slide never finishes
        interval: 1500
        running: root.keepWindow && !root.wanted
        onTriggered: root.keepWindow = false
    }
    active: wanted || keepWindow

    component: PanelWindow {
        id: win
        readonly property real sideMargin: 40 // Room for the gooey joins beside the drawer
        readonly property real padding: 12
        readonly property real bottomRadius: 24
        readonly property real hiddenExtra: 60
        readonly property real barBottom: GlobalStates.drawerTopOn(screen) // Below the bar, or near the top without one
        readonly property real panelWidth: root.contentItem.implicitWidth + padding * 2
        readonly property real fullHeight: root.contentItem.implicitHeight + padding * 2

        readonly property bool ready: readiness.ready // Slide only once the window is on screen

        // 0 = out, 1 = tucked under the bar
        property real offsetScale: (root.wanted && ready) ? 0 : 1
        Behavior on offsetScale {
            NumberAnimation {
                duration: root.wanted ? Appearance.animationCurves.drawerOpenDuration : Appearance.animationCurves.drawerCloseDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.wanted ? Appearance.animationCurves.drawerOpen : Appearance.animationCurves.drawerClose
            }
        }
        onOffsetScaleChanged: if (offsetScale >= 1 && !root.wanted) root.keepWindow = false
        Connections { // Closed before it ever slid out: nothing to animate
            target: root
            function onWantedChanged() {
                if (!root.wanted && win.offsetScale >= 1) Qt.callLater(() => { if (!root.wanted) root.keepWindow = false; });
            }
        }

        readonly property real drawerTop: -(fullHeight + hiddenExtra) * offsetScale
        readonly property real drawerY: Math.min(0, drawerTop)
        readonly property real drawerHeight: fullHeight + Math.max(0, drawerTop) // Overshoot stretches
        readonly property real visibleHeight: Math.max(0, drawerY + drawerHeight)

        color: "transparent"
        anchors { top: !GlobalStates.barAtBottom; bottom: GlobalStates.barAtBottom; left: true }
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        WlrLayershell.namespace: "quickshell:barDrawer"
        WlrLayershell.layer: GlobalStates.drawerLayer(screen)
        implicitWidth: panelWidth + sideMargin * 2
        implicitHeight: Math.ceil(fullHeight * 1.12) // Headroom for the overshoot stretch
        margins {
            bottom: GlobalStates.barAtBottom ? win.barBottom : 0 // Or right above it, along the bottom
            top: GlobalStates.barAtBottom ? 0 : win.barBottom // Directly below the bar: overlapping its last row drew that row twice (a dark line)
            left: { // Centred under what it hangs from (in the bar's window, set in on an ultrawide), within the bar
                const inset = GlobalStates.barInsetOn(win.screen);
                const centre = inset + (root.QsWindow?.mapFromItem(root.hoverTarget, root.hoverTarget.width / 2, 0).x ?? 0);
                const maxLeft = (win.screen?.width ?? 0) - inset - win.implicitWidth;
                return Math.max(inset, Math.min(centre - win.implicitWidth / 2, maxLeft));
            }
        }
        mask: Region { item: maskArea }
        HyprlandFocusGrab {
            windows: [win]
            active: root.dismissable && root.wanted
            onCleared: if (root.dismissable && root.wanted) root.dismissed()
        }

        Item {
            id: maskArea
            x: win.sideMargin
            y: GlobalStates.barAtBottom ? win.height - height : 0
            width: win.panelWidth
            height: win.visibleHeight
        }

        Item {
            id: stage
            anchors.fill: parent
            clip: true
            transform: BarSideFlip { size: stage.height } // Bar along the bottom: rises from it

            DrawerReadiness { id: readiness } // The window is made for each opening: always active
            DrawerBackground { // Shared with the launcher and the other drawers
                followBar: true // A card while there's no bar (a fullscreen game)
                id: background
                anchors.fill: parent
                screenWidth: win.screen?.width ?? 0
                windowScreenX: win.margins.left
                drawerX: win.sideMargin
                drawerY: win.drawerY
                drawerWidth: win.panelWidth
                drawerHeight: win.drawerHeight
                drawerRadius: Math.min(win.bottomRadius, win.visibleHeight / 2)
                fallbackRadius: win.bottomRadius
            }

            Item {
                id: contentHolder
                x: win.sideMargin + win.padding
                y: win.drawerY + win.padding
                width: root.contentItem.implicitWidth
                height: root.contentItem.implicitHeight
                opacity: 1 - win.offsetScale
                focus: root.dismissable
                Keys.onEscapePressed: root.dismissed()
                Keys.onPressed: event => root.keyPressed(event)
                children: [root.contentItem]
                transform: [
                    BarSideFlip { size: contentHolder.height }, // Upright in a flipped stage
                    Matrix4x4 { matrix: background.deformMatrix } // Wobble with the blob
                ]
            }
        }
    }
}
