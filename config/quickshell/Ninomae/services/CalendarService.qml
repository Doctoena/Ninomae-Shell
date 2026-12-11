pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

/**
 * Your CalDAV calendars (Radicale, Nextcloud, iCloud…) for the calendar window and Settings → Calendar, through
 * scripts/calendar/caldav.py. The server's address, username and password are in the keyring (Settings → Calendar),
 * read by the script, never here. load(from, to) has the days on show (and the month either side) fetched, unless
 * they're here already (with `refresh`, then fetched again); sync() fetches again, add() adds one. What came last is kept on disk
 * (calendar.json in the cache), so the window has it at once, even just after the shell starts, while it syncs.
 */
Singleton {
    id: root
    readonly property string script: Quickshell.shellPath("scripts/calendar/caldav.py")

    property var calendars: [] // { href, name, colour, readOnly }, as the server has them
    property var events: [] // { calendar, title, place, allDay, start, end, uid }: all day, dates; else ms
    property string error: "" // What went wrong last time, "" when it went well
    readonly property bool setUp: error !== "not set up" // No address in Settings yet
    readonly property bool syncing: fetch.running
    property bool loadedOnce: false // Calendars have come in at least once
    property real lastSync: 0 // When the last fetch went well (ms)
    property string from: "" // The days fetched, YYYY-MM-DD, `to` not included
    property string to: ""
    property var asking: null // The days of the fetch on its way

    readonly property list<string> hidden: Config.options.calendar.hidden
    readonly property var writable: calendars.filter(c => !c.readOnly)
    // Where a new event goes first: the one chosen in Settings, else the first you can add to
    readonly property string defaultCalendar: writable.some(c => c.href === Config.options.calendar.defaultCalendar)
        ? Config.options.calendar.defaultCalendar : (writable[0]?.href ?? "")

    // A calendar's colour: the server's, else one of these in turn
    readonly property var spareColours: ["#7fb4f0", "#5ec4b6", "#e8a95b", "#ef8fb4", "#a3d977", "#c3a6ff"]
    function colourOf(href) {
        const i = calendars.findIndex(c => c.href === href);
        if (i < 0) return Appearance.colors.colSubtext;
        return calendars[i].colour || spareColours[i % spareColours.length];
    }
    function nameOf(href) { return calendars.find(c => c.href === href)?.name ?? ""; }
    function setShown(href, shown) {
        const rest = hidden.filter(h => h !== href);
        Config.options.calendar.hidden = shown ? rest : rest.concat([href]);
    }

    function pad(n) { return String(n).padStart(2, "0"); }
    function key(day) { return `${day.getFullYear()}-${pad(day.getMonth() + 1)}-${pad(day.getDate())}`; }
    function sameDay(a, b) { return key(a) === key(b); }
    function dateOf(text) { const [y, m, d] = text.split("-").map(Number); return new Date(y, m - 1, d); }

    // The shown calendars' events, each with its colour and its first and last day (midnight, ms)
    readonly property var shown: {
        const list = [];
        for (const e of events) {
            if (hidden.includes(e.calendar)) continue;
            let first, last;
            if (e.allDay) {
                first = dateOf(e.start);
                last = new Date(Math.max(dateOf(e.end) - 86400000, first)); // Its end is the day after
            } else {
                first = new Date(e.start);
                last = new Date(Math.max(e.end - 1, e.start));
            }
            first.setHours(0, 0, 0, 0);
            last.setHours(0, 0, 0, 0);
            list.push(Object.assign({ colour: colourOf(e.calendar), first: first.getTime(), last: last.getTime() }, e));
        }
        // All day first, then by when it starts, longer first
        return list.sort((a, b) => a.first - b.first || (a.allDay ? 0 : 1) - (b.allDay ? 0 : 1)
            || (a.allDay ? b.last - a.last : a.start - b.start));
    }
    // The same by day ("YYYY-MM-DD"): an event over several days is on each
    readonly property var byDay: {
        const days = {};
        for (const e of shown) {
            const day = new Date(e.first);
            for (let n = 0; day.getTime() <= e.last && n < 62; n++, day.setDate(day.getDate() + 1)) {
                const k = key(day);
                if (!days[k]) days[k] = [];
                days[k].push(e);
            }
        }
        for (const k in days) days[k].sort((a, b) => (a.allDay ? 0 : 1) - (b.allDay ? 0 : 1) || (a.allDay ? 0 : a.start - b.start));
        return days;
    }
    function eventsOn(day) { return byDay[key(day)] ?? []; }

    // The days on show, from..to (Dates, `to` not included): fetched, with five weeks before and six after (the months
    // either side, at once when you step to them), unless they're here or on their way. Here and `refresh`: fetched
    // again, for what's changed since (opening the window)
    function load(fromDay, toDay, refresh) {
        const range = [key(fromDay), key(toDay)];
        const within = r => r !== null && r[0] <= range[0] && r[1] >= range[1];
        if (loadedOnce && within([from, to])) { if (refresh) sync(); }
        else if (!within(asking) && !within(pending))
            request([key(new Date(fromDay.getFullYear(), fromDay.getMonth(), fromDay.getDate() - 35)),
                     key(new Date(toDay.getFullYear(), toDay.getMonth(), toDay.getDate() + 42))]);
    }
    property var pending: null // Asked for while a fetch was on its way: fetched after it
    function sync() { if (from !== "") request([from, to]); }
    function request(range) {
        if (fetch.running) { pending = range; return; }
        asking = range;
        fetch.command = ["python3", root.script, "events", range[0], range[1]];
        fetch.running = true;
    }
    Process {
        id: fetch
        stdout: StdioCollector {
            onStreamFinished: {
                let result;
                try { result = JSON.parse(text); } catch (e) { result = { ok: false, error: Translation.tr("The calendar script failed") }; }
                if (result.ok) {
                    root.calendars = result.calendars;
                    root.events = result.events;
                    root.from = root.asking[0];
                    root.to = root.asking[1];
                    root.error = "";
                    root.loadedOnce = true;
                    root.lastSync = Date.now();
                    saved.setText(JSON.stringify({ calendars: root.calendars, events: root.events, from: root.from, to: root.to, lastSync: root.lastSync }));
                } else {
                    root.error = result.error;
                    if (result.error === "not set up") {
                        root.calendars = [];
                        root.events = [];
                        root.loadedOnce = false;
                        root.from = root.to = "";
                        saved.setText("{}");
                    }
                }
            }
        }
        onExited: {
            root.asking = null;
            if (root.pending) { const range = root.pending; root.pending = null; root.request(range); }
        }
    }
    FileView { // The last fetch, kept: shown at once, until a sync brings what's new
        id: saved
        path: `${FileUtils.trimFileProtocol(Directories.cache)}/calendar.json`
        onLoaded: {
            if (root.loadedOnce) return; // A fetch got here first
            try {
                const data = JSON.parse(text());
                if (!Array.isArray(data.calendars) || !Array.isArray(data.events)) return;
                root.calendars = data.calendars;
                root.events = data.events;
                root.from = data.from ?? "";
                root.to = data.to ?? "";
                root.lastSync = data.lastSync ?? 0;
                root.loadedOnce = data.calendars.length > 0;
            } catch (e) {} // Unreadable: it's only a head start
        }
    }

    // Adds an event to a calendar: { title, place, allDay, start, end } as caldav.py takes it. added(ok, error) says how it went
    signal added(bool ok, string error)
    function add(calendarHref, event) {
        if (adder.running) return;
        adder.event = event;
        adder.command = ["python3", root.script, "add", calendarHref];
        adder.stdinEnabled = true;
        adder.running = true;
    }
    Process {
        id: adder
        property var event
        onRunningChanged: if (running) { write(JSON.stringify(event)); stdinEnabled = false; }
        stdout: StdioCollector {
            onStreamFinished: {
                let result;
                try { result = JSON.parse(text); } catch (e) { result = { ok: false, error: Translation.tr("The calendar script failed") }; }
                root.added(result.ok, result.error ?? "");
                if (result.ok) root.sync();
            }
        }
    }
    readonly property bool adding: adder.running
}
