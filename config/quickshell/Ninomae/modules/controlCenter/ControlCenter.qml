import qs
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Quick settings in a window of its own: Sound, Network, Bluetooth, Display and Power, a page each, picked from the list
 * on the left. The arrows on the sidebar's tiles open it at their page. It floats (a built-in window rule matches
 * its title), so it can be dragged and resized like any app. Esc, the ✕ or closing the window shuts it.
 */
Scope {
    id: root
    readonly property string title: "Control centre" // The window rule in window-rules.default.json matches this

    FloatingWindow { // Built with the shell and hidden, so opening only shows it (building it each time took ~80 ms)
        id: win
        title: root.title
        visible: GlobalStates.controlCenterOpen
        // As the window rule "control-centre" floats it: 56 % × 59 % of the screen
        readonly property size openSize: Appearance.screenShare(screen?.width ?? 1920, screen?.height ?? 1080, 0.56, 0.59)
        implicitWidth: openSize.width
        implicitHeight: openSize.height
        minimumSize: Qt.size(640, 420)
        // Glass (Settings → Appearance → Glass panels): the bar's 80 %, over Hyprland's window blur, and the rows
        // (ContentSection, SettingsCard, RowButton…) read this and sit straight on wells. Settings, built on the
        // same rows, sets it too
        readonly property bool glass: true
        // Its design (Settings too): each section one glass card with its rows flat on it (ContentSection, SettingsHeader)
        readonly property bool insetLists: true
        // The section names above their cards as written, and no icon by the page's name (the list lights it)
        readonly property bool namesAbove: true
        readonly property bool headerIcon: false
        // A size up on a tall screen (Appearance.uiScaleFor): its tooltips and drop-down lists read this too
        readonly property real uiScale: Appearance.uiScaleFor(screen)
        // Each section's rows one stack of pieces 2 px apart, what's in use with its circle lit, choices and links joined
        // (ContentSection, SettingsCard, ConfigSelectionArray, PageMenu)
        readonly property bool pieceRows: true
        color: Appearance.colors.colWindowGlass
        onClosed: GlobalStates.controlCenterOpen = false // Closed by Hyprland (Super+Q, the killactive bind…)
        Item { // Laid out in the window's size over the scale, then scaled up to fill it
            width: parent.width / win.uiScale
            height: parent.height / win.uiScale
            scale: win.uiScale
            transformOrigin: Item.TopLeft
            ControlCenterContent {
                anchors.fill: parent
                shown: GlobalStates.controlCenterOpen
            }
        }
        EdgeLight { // Glass: the edge light along the top, brightest in the middle, as the bar's and the launcher's
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 120; rightMargin: 120 }
            strength: 0.4
        }
    }

    // Asked to open while it's already open (another tile's arrow): bring it forward
    Connections {
        target: GlobalStates
        function onControlCenterRaiseRequested() {
            Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.focus({ window = "title:^${root.title}$" })`]);
        }
    }

    IpcHandler {
        target: "controlCenter"
        function open(section: string): void { GlobalStates.openControlCenter(section); } // sound, wifi, bluetooth, display, power
        function toggle(): void { GlobalStates.controlCenterOpen = !GlobalStates.controlCenterOpen; }
        // Opens on this page, or closes when it's already showing it (Ctrl+Super+V → sound)
        function toggleSection(section: string): void {
            if (GlobalStates.controlCenterOpen && GlobalStates.controlCenterSection === section) GlobalStates.controlCenterOpen = false;
            else GlobalStates.openControlCenter(section);
        }
        function close(): void { GlobalStates.controlCenterOpen = false; }
    }
}
