import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Notification popups in a drawer that grows out of the bar's right end with the gooey blob
 * animation (same pieces as the sidebar/media drawers). It is always as tall as its cards (they slide out from
 * under the bar with a little bounce, see NotificationListView), and retracts into the bar when the last one is gone.
 */
Scope {
    id: notificationPopup
    PanelWindow {
        id: root
        readonly property real sideMargin: 40 // Room for the gooey joins either side
        readonly property real padding: 10
        // No bar to hang from (a fullscreen window covers it, or it's toggled off): a free-standing card instead
        readonly property bool attached: GlobalStates.barShownOn(screen)
        readonly property real topEdge: GlobalStates.drawerTopOn(screen)
        readonly property real panelWidth: Appearance.sizes.notificationPopupWidth
        readonly property bool hasPopups: Notifications.popupList.length > 0 && !GlobalStates.screenLocked

        // As tall as the cards are right now: their bottom edge, transitions and all, so the drawer grows on
        // the same bouncy curve the cards come in on and never cuts one off. Growing follows it exactly. Shrinking
        // eases (a card that faded out leaves a sudden gap); a few pixels at a time (the cards closing a gap) follow
        readonly property real wantedHeight: hasPopups && drawerReady && listview.cardsBottom > 0
            ? Math.min(listview.cardsBottom + listview.topMargin + padding * 2, (screen?.height ?? 1080) - topEdge - 20)
            : 0
        property real drawerHeight: 0
        onWantedHeightChanged: {
            const drop = drawerHeight - wantedHeight;
            if (drop <= 0 || (drop <= 12 && !shrink.running && hasPopups)) {
                shrink.stop();
                drawerHeight = wantedHeight;
                return;
            }
            // The last one gone: the drawer closes (sliding the card up under the bar); else it eases to the new height
            shrink.duration = hasPopups ? Appearance.durations.normal : Appearance.animationCurves.drawerCloseDuration + 40;
            shrink.easing.bezierCurve = hasPopups ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.drawerClose;
            shrink.from = drawerHeight;
            shrink.to = wantedHeight;
            shrink.restart();
        }
        NumberAnimation {
            id: shrink
            target: root
            property: "drawerHeight"
            easing.type: Easing.BezierSpline
        }

        readonly property bool drawerReady: readiness.ready // Grow out only once the window is on screen

        visible: hasPopups || drawerHeight > 0.5 // Stay mapped while retracting
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
        WlrLayershell.namespace: "quickshell:notificationPopup"
        WlrLayershell.layer: GlobalStates.drawerLayer(screen)
        exclusionMode: ExclusionMode.Ignore // Cover the bar's zone so the drawer can attach to it
        exclusiveZone: 0
        anchors {
            top: true
            right: true
            bottom: true
        }
        margins.top: GlobalStates.barAtBottom ? 0 : topEdge
        margins.right: sideInset // Under the bar's right end, as it keeps to the middle of an ultrawide
        readonly property int sideInset: GlobalStates.barInsetOn(screen)
        margins.bottom: GlobalStates.barAtBottom ? topEdge : 0 // Bar along the bottom: right above it
        implicitWidth: panelWidth + sideMargin * 2
        color: "transparent"
        mask: Region { item: maskArea }

        Item {
            id: maskArea
            x: root.sideMargin
            y: GlobalStates.barAtBottom ? root.height - height : 0
            width: root.panelWidth
            height: root.drawerHeight
        }

        Item {
            id: stage
            anchors.fill: parent
            clip: true
            transform: BarSideFlip { size: stage.height } // Bar along the bottom: rises from it

            DrawerReadiness {
                id: readiness
                active: root.visible
            }
            DrawerBackground { // A card, higher up, while there's no bar (topEdge)
                anchors.fill: parent
                active: root.visible
                followBar: true
                screenWidth: root.screen?.width ?? 0
                windowScreenX: (root.screen?.width ?? 0) - root.sideInset - root.implicitWidth
                drawerX: root.sideMargin
                drawerY: 0
                drawerWidth: root.panelWidth
                drawerHeight: root.drawerHeight
                drawerRadius: Math.min(Appearance.rounding.large + 4, root.drawerHeight / 2)
                fallbackRadius: Appearance.rounding.large
            }

            Item { // Cards, revealed as the drawer grows
                id: cards
                transform: BarSideFlip { size: cards.height } // Upright in a flipped stage
                x: root.sideMargin + root.padding
                y: root.padding
                width: root.panelWidth - root.padding * 2
                height: Math.max(0, root.drawerHeight - root.padding * 2)
                clip: true
                NotificationListView {
                    id: listview
                    anchors { left: parent.left; right: parent.right }
                    // Closing, the last card rides the drawer's bottom edge up under the bar
                    y: root.hasPopups ? 0 : Math.min(0, cards.height - listview.cardsBottom)
                    height: (root.screen?.height ?? 1080) - root.topEdge - 40
                    popup: true
                }
            }
        }
    }
}
