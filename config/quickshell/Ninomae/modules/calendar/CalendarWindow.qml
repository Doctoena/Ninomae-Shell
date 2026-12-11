import qs
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Your calendars in a window of their own, as the control centre: the month on the left with each day's events named,
 * the chosen day's events on the right, New event over it. The server is set in Settings → Calendar. It floats (a
 * built-in window rule matches its title). Esc, the ✕ or closing the window shuts it.
 */
Scope {
    id: root
    readonly property string title: "Ninomae Calendar" // The window rule in window-rules.default.json matches this

    FloatingWindow { // Built with the shell and hidden, so opening only shows it
        title: root.title
        visible: GlobalStates.calendarOpen
        // The size it opens at: 70 % by 73 % of its monitor, as its rule in window-rules.default.json says
        implicitWidth: Math.round((screen?.width ?? 1920) * 0.70)
        implicitHeight: Math.round((screen?.height ?? 1080) * 0.73)
        minimumSize: Qt.size(760, 500)
        readonly property bool glass: true // As the control centre's: the buttons read it
        color: Appearance.colors.colWindowGlass
        onClosed: GlobalStates.calendarOpen = false // Closed by Hyprland (Super+Q…)
        CalendarContent {
            anchors.fill: parent
            shown: GlobalStates.calendarOpen
        }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 120; rightMargin: 120 }
            strength: 0.4
        }
    }

    function open() {
        if (GlobalStates.calendarOpen)
            Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.focus({ window = "title:^${root.title}$" })`]);
        GlobalStates.calendarOpen = true;
    }

    IpcHandler {
        target: "calendar"
        function open(): void { root.open(); }
        function toggle(): void { GlobalStates.calendarOpen = !GlobalStates.calendarOpen; }
        function close(): void { GlobalStates.calendarOpen = false; }
    }
}
