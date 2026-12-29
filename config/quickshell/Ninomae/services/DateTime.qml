pragma Singleton
pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
/**
 * A nice wrapper for date and time strings.
 */
Singleton {
    id: root
    readonly property alias clock: clock
    SystemClock {
        id: clock
        precision: {
            if (Config.options.time.secondPrecision || GlobalStates.screenLocked)
                return SystemClock.Seconds;
            return SystemClock.Minutes;
        }
        onDateChanged: root.refresh()
    }
    // Config.options.time.format; with showAmPm off, a 12-hour format ("h:mm AP") drops its AM/PM
    readonly property string timeFormat: Config.options?.time?.format ?? "hh:mm"
    readonly property bool is12Hour: /a/i.test(timeFormat)
    // Set when the clock ticks or the formats change, not bound to the clock: while the shell reloads, the old copy's
    // bindings ran again as its clock went away and came out undefined, which QML warned about at every reload
    property string time: ""
    // The time without its AM/PM, for places that show amPm on its own
    property string timeNoAmPm: ""
    property string amPm: ""
    property string date: ""
    property int hours: 0
    property int minutes: 0
    readonly property var formats: [timeFormat, Config.options?.time?.showAmPm, Config.options?.time?.dateFormat]
    onFormatsChanged: refresh()
    // time.dateFormat says which comes first, the day or the month: "Fri 25 Dec" or "Fri Dec 25"
    function isMonthFirst(format) { return /M.*d/.test(format ?? ""); }
    readonly property bool monthFirst: isMonthFirst(Config.options?.time?.dateFormat)
    function shortDate(day, format) { return Qt.locale().toString(day, isMonthFirst(format) ? "ddd MMM d" : "ddd d MMM"); }
    function refresh() {
        const d = clock.date;
        if (!d) return; // None for a moment at startup
        const formatted = Qt.locale().toString(d, timeFormat) ?? "";
        // Locales write it as "PM", "pm", "p.m." or "P.M." (en_CA), so the dots are optional
        timeNoAmPm = formatted.replace(/\s*[AaPp]\.?\s?[Mm]\.?(?=\s|$)/g, "").trim();
        time = (Config.options?.time?.showAmPm ?? true) ? formatted : timeNoAmPm;
        amPm = is12Hour ? Qt.locale().toString(d, "AP") : "";
        date = shortDate(d, Config.options?.time?.dateFormat) ?? "";
        hours = clock.hours;
        minutes = clock.minutes;
    }
    function zoneChanged() { // The clock keeps the old time till its next tick: started again, it's right at once
        clock.enabled = false;
        clock.enabled = true;
        refresh();
    }
    IpcHandler {
        target: "clock"
        function zoneChanged(): void { // From Settings (TimeSection)
            root.zoneChanged();
            if (CalendarService.setUp) CalendarService.keepUp(true);
        }
    }
    property string uptime: "0h 0m"
    function updateUptime() {
        fileUptime.reload();
        const textUptime = fileUptime.text();
        const uptimeSeconds = Number(textUptime.split(" ")[0] ?? 0);
        // Convert seconds to days, hours, and minutes
        const days = Math.floor(uptimeSeconds / 86400);
        const hours = Math.floor((uptimeSeconds % 86400) / 3600);
        const minutes = Math.floor((uptimeSeconds % 3600) / 60);
        // Build the formatted uptime string
        let formatted = "";
        if (days > 0)
            formatted += `${days}d`;
        if (hours > 0)
            formatted += `${formatted ? " " : ""}${hours}h`;
        if (minutes > 0 || !formatted)
            formatted += `${formatted ? " " : ""}${minutes}m`;
        uptime = formatted;
    }
    Component.onCompleted: { refresh(); updateUptime(); }
    // Uptime only shows minutes, so refresh it on the clock's own tick instead of a separate timer
    Connections {
        target: clock
        function onDateChanged() {
            root.updateUptime();
        }
    }
    FileView {
        id: fileUptime
        path: "/proc/uptime"
        blockAllReads: true
    }
}
