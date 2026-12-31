import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Your calendars in a window of their own, as the control centre: the month on the left with each day's events named,
 * the chosen day's events on the right, New event over it. The server is set in Settings → Calendar. It floats (a
 * built-in window rule matches its title). Esc, the ✕ or closing the window shuts it.
 */
Scope {

    FloatingWindow { // Built with the shell and hidden, so opening only shows it
        title: CalendarService.windowTitle
        visible: GlobalStates.calendarOpen
        // The size it opens at: 70 % by 73 % of its monitor, as its rule in window-rules.default.json says. The width
        // is of the screen's 16:9 middle at most, as the rule's (services/WindowRules.qml), so it isn't stretched wide
        readonly property size openSize: Appearance.screenShare(screen?.width ?? 1920, screen?.height ?? 1080, 0.70, 0.73)
        implicitWidth: openSize.width
        implicitHeight: openSize.height
        minimumSize: Qt.size(760, 500)
        readonly property bool glass: true // As the control centre's: the buttons read it
        // More solid than the other glass windows: small text all over it
        color: ColorUtils.transparentize(Appearance.colors.colLayer0, Appearance.colors.glassOn ? 0.04 : 0)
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

    IpcHandler {
        target: "calendar"
        function open(): void { CalendarService.open(); }
        function toggle(): void { GlobalStates.calendarOpen = !GlobalStates.calendarOpen; }
        function close(): void { GlobalStates.calendarOpen = false; }
        function refresh(): void { CalendarService.keepUp(true); } // Signed in or out in Settings
    }
}
