import qs
import qs.modules.common
import qs.modules.common.widgets
import Qt.labs.synchronizer
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
Scope {
    id: overviewScope
    property bool dontAutoCancelSearch: false
    Variants {
        id: overviewVariants
        model: Quickshell.screens
        PanelWindow {
            id: root
            required property var modelData
            property string searchingText: ""
            readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.screen)
            property bool monitorIsFocused: (Hyprland.focusedMonitor?.id == monitor?.id)
            screen: modelData
            // Stay mapped while the drawer slides back under the bar
            visible: GlobalStates.overviewOpen || searchWidget.offsetScale < 1
            // The window takes a moment to appear after mapping. Hold the slide-out until it's on
            // screen, otherwise the first part plays unseen and the drawer pops in half-open
            readonly property bool drawerReady: readiness.ready
            DrawerReadiness {
                id: readiness
                active: root.visible
            }
            exclusionMode: ExclusionMode.Ignore // Cover the bar's zone so the drawer can attach to it
            WlrLayershell.namespace: "quickshell:overview"
            // Under the bar while it shows (it's on the overlay level), so the glass blur doesn't take the bar in.
            // Over a fullscreen game there's no bar: the overlay level, as a card of its own
            WlrLayershell.layer: GlobalStates.drawerLayer(screen)
            color: "transparent"
            mask: Region {
                item: GlobalStates.overviewOpen ? columnLayout : null
            }
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            HyprlandFocusGrab {
                id: grab
                windows: [root]
                property bool canBeActive: root.monitorIsFocused
                active: false
                onCleared: () => {
                    if (!active)
                        GlobalStates.overviewOpen = false;
                }
            }
            Connections {
                target: GlobalStates
                function onOverviewOpenChanged() {
                    if (!GlobalStates.overviewOpen) {
                        overviewScope.dontAutoCancelSearch = false;
                    } else {
                        if (!overviewScope.dontAutoCancelSearch) {
                            searchWidget.cancelSearch();
                        }
                        delayedGrabTimer.start();
                    }
                }
            }
            Timer {
                id: delayedGrabTimer
                interval: Config.options.hacks.arbitraryRaceConditionDelay
                repeat: false
                onTriggered: {
                    if (!grab.canBeActive)
                        return;
                    grab.active = GlobalStates.overviewOpen;
                }
            }
            implicitWidth: columnLayout.implicitWidth
            implicitHeight: columnLayout.implicitHeight
            function showSegment(mode, text) {
                searchWidget.setSearchingText(text);
                searchWidget.setMode(mode);
            }
            Column {
                id: columnLayout
                visible: root.visible
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    // Directly against the bar's visual edge (it floats inside its gaps when cornerStyle is 1): overlapping
                    // its last row drew that row twice (a dark line)
                    top: GlobalStates.barAtBottom ? undefined : parent.top
                    bottom: GlobalStates.barAtBottom ? parent.bottom : undefined
                    topMargin: GlobalStates.drawerTopOn(root.screen)
                    bottomMargin: GlobalStates.drawerTopOn(root.screen)
                }
                spacing: -8
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        GlobalStates.overviewOpen = false;
                    } else if (event.key === Qt.Key_Left) {
                        if (!root.searchingText)
                            Hyprland.dispatch('hl.dsp.focus({ workspace = "r-1" })');
                    } else if (event.key === Qt.Key_Right) {
                        if (!root.searchingText)
                            Hyprland.dispatch('hl.dsp.focus({ workspace = "r+1" })');
                    }
                }
                SearchWidget {
                    id: searchWidget
                    windowReady: root.drawerReady
                    anchors.horizontalCenter: parent.horizontalCenter
                    Synchronizer on searchingText {
                        property alias source: root.searchingText
                    }
                }
            }
        }
    }
    // Opens the search on the focused screen, on a segment (all, apps, shell, clipboard, emoji) with the text typed in
    function openSegment(mode, text) {
        const panelWindow = overviewVariants.instances.find(w => w.modelData.name === Hyprland.focusedMonitor?.name);
        if (!panelWindow) return;
        overviewScope.dontAutoCancelSearch = true;
        panelWindow.showSegment(mode, text);
        GlobalStates.overviewOpen = true;
    }
    function toggleSegment(mode) { // The clipboard and emoji keys: a second press closes it
        if (GlobalStates.overviewOpen && overviewScope.dontAutoCancelSearch) GlobalStates.overviewOpen = false;
        else openSegment(mode, "");
    }
    IpcHandler {
        target: "overview"
        function toggle() {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
        function close() {
            GlobalStates.overviewOpen = false;
        }
        function open() {
            GlobalStates.overviewOpen = true;
        }
        function toggleReleaseInterrupt() {
            GlobalStates.superReleaseMightTrigger = false;
        }
        function clipboardToggle() {
            overviewScope.toggleSegment("clipboard");
        }
        // Opens the search on a segment (all, apps, shell, clipboard, emoji), the text typed in: for scripts and tests
        function segment(mode: string, text: string): void {
            overviewScope.openSegment(mode, text);
        }
    }
    GlobalShortcut {
        name: "overviewToggle"
        description: "Toggles overview on press"
        onPressed: {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
    }
    GlobalShortcut {
        name: "overviewClose"
        description: "Closes overview"
        onPressed: {
            GlobalStates.overviewOpen = false;
        }
    }
    GlobalShortcut {
        name: "overviewToggleRelease"
        description: "Toggles overview on release"
        onPressed: {
            GlobalStates.superReleaseMightTrigger = true;
        }
        onReleased: {
            if (!GlobalStates.superReleaseMightTrigger) {
                GlobalStates.superReleaseMightTrigger = true;
                return;
            }
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
        }
    }
    GlobalShortcut {
        name: "overviewToggleReleaseInterrupt"
        description: "Interrupts possibility of overview being toggled on release. " + "This is necessary because GlobalShortcut.onReleased in quickshell triggers whether or not you press something else while holding the key. " + "To make sure this works consistently, use binditn = MODKEYS, catchall in an automatically triggered submap that includes everything."
        onPressed: {
            GlobalStates.superReleaseMightTrigger = false;
        }
    }
    GlobalShortcut {
        name: "overviewClipboardToggle"
        description: "Opens the search on the clipboard"
        onPressed: {
            overviewScope.toggleSegment("clipboard");
        }
    }
    GlobalShortcut {
        name: "overviewEmojiToggle"
        description: "Opens the search on the emoji"
        onPressed: {
            overviewScope.toggleSegment("emoji");
        }
    }
}
