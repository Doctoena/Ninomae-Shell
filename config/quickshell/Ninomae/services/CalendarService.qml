pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions

/**
 * Your CalDAV calendars (Radicale, Nextcloud, iCloud…) for the calendar window and Settings → Calendar, through
 * scripts/calendar/caldav.py. The server's address, username and password are in the keyring (Settings → Calendar),
 * read by the script, never here. load(from, to) has the days on show (and the month either side) fetched, unless
 * they're here already (with `refresh`, then fetched again); sync() fetches again. What came last is kept on disk
 * (calendar.json in the cache), so the window has it at once, even just after the shell starts, while it syncs.
 *
 * add(), edit() and remove() go in an outbox (calendar-outbox.json in the state folder), sent one by one. When the
 * server can't be reached they wait there, shown in the calendar as waiting, and go when it answers again (tried
 * every minute, and at each sync). saved(job, ok, error) says how the first try went, for the card that sent it.
 *
 * fetchRule(e) asks for a repeating event's repeat (the server sends each day on its own, without it), for the card
 * to change: `rule` once it's here. search(text) looks for events a year either side: `found`.
 *
 * Reminders: startReminders() (from shell.qml) has each of an event's reminders (its `alarms`, minutes before it
 * starts) come as a notification when it's due, the window open or not. The next days are fetched every syncMinutes for it while
 * the window's closed (it keeps its own month while it's open). Each has Snooze (10 min, 5 once it's that close) and Open,
 * and Join first when it has a meeting link. soonEvent: a timed event starting in the next half hour, for the bar.
 *
 * Countdowns: an event pinned with toggleCountdown(e) is counted down to in the window's header and the clock's
 * drop-down (`countdowns`, nearest first) until its day has gone.
 *
 * open() opens the window (or brings it to the front), openOn(day) on that day.
 */
Singleton {
    id: root
    readonly property string script: Quickshell.shellPath("scripts/calendar/caldav.py")

    property var calendars: [] // { href, name, colour, readOnly }, as the server has them
    property var events: [] // { calendar, title, place, notes, alarm, alarms, allDay, start, end, uid, href, etag, repeats, recurrence }:
                            // all day, dates; else ms. `alarms`: its reminders, minutes before, soonest first (`alarm`
                            // the first, -1: none). `recurrence`: which of a repeating event's days it is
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

    // A calendar's colour. One calendar: the accent (it follows the wallpaper). More: each its own from the server, a
    // dark one lifted so it reads on the glass; one without, from the theme's colours, then these in turn
    readonly property var colours: [Appearance.colors.colPrimary, Appearance.colors.colTertiary, Appearance.colors.colSecondary,
        "#7fb4f0", "#5ec4b6", "#e8a95b", "#ef8fb4", "#a3d977"]
    function readable(colour) {
        const c = Qt.color(colour), light = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
        return light < 0.45 ? Qt.lighter(c, 1 + (0.45 - light) * 3.2) : c;
    }
    function colourOf(href) {
        const i = calendars.findIndex(c => c.href === href);
        if (i < 0) return Appearance.colors.colSubtext;
        if (calendars.length > 1 && calendars[i].colour) return readable(calendars[i].colour);
        return colours[i % colours.length];
    }
    // The name an event shows: a birthday's says how old they turn that year ("Chris's birthday", born 1997 → "Chris
    // turns 30"), else its own
    function labelOf(e, first) {
        const age = e.born > 0 ? first.getFullYear() - e.born : 0;
        if (age <= 0) return e.title;
        if (/^\s*birthday\s*$/i.test(e.title)) return Translation.tr("%1 · turns %2").arg(e.title.trim()).arg(age); // No name in it
        const name = e.title.replace(/(['’]s)?\s+birthday$/i, "").trim();
        return Translation.tr("%1 turns %2").arg(name).arg(age);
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

    // The shown calendars' events, each with its colour and its first and last day (midnight, ms). Changes still in
    // the outbox as they'll be: added and edited ones with `waiting` (and their `job`), deleted ones gone
    readonly property var shown: {
        const jobs = {}; // By the event file they change
        for (const j of outbox) {
            if (j.kind === "add") continue;
            if (!jobs[j.event.href]) jobs[j.event.href] = [];
            jobs[j.event.href].push(j);
        }
        const all = [];
        for (const e of events) {
            let x = e;
            for (const j of jobs[e.href] ?? []) if (x) x = patch(x, j, true);
            if (x) all.push(x);
        }
        for (const j of outbox) if (j.kind === "add") all.push(Object.assign({}, j.event, { waiting: !j.held, job: j.id }));
        const list = [];
        for (const e of all) {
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
            list.push(Object.assign({ colour: colourOf(e.calendar), first: first.getTime(), last: last.getTime(), label: labelOf(e, first) }, e));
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
    // These days as well as the ones here (the clock's drop-down looks at a month without taking the window's away)
    function loadAlso(fromDay, toDay) {
        if (!setUp) return;
        if (!loadedOnce || from === "") { load(fromDay, toDay); return; }
        const a = dateOf(from), b = dateOf(to);
        load(fromDay < a ? fromDay : a, toDay > b ? toDay : b);
    }
    function isHere(day) { const k = key(day); return k >= from && k < to; } // Its events are known
    property var pending: null // Asked for while a fetch was on its way: fetched after it
    function sync() {
        if (outbox.length > 0 && !writer.running) { flush(); return; } // Changes first, then a fetch once they're sent
        if (from !== "") request([from, to]);
    }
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
        printErrors: false // None before the first sync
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

    // An event as a change leaves it: gone (null), changed, or as it was (one of a repeating event's other days, when
    // the change is to one day). `mark`: shown waiting. Every repeat moves as far as the day that was changed did, but
    // a day changed on its own keeps its times and name (`own`), as the server keeps them
    function patch(x, j, mark) {
        const ev = j.event;
        const one = x.repeats && ev.scope === "one";
        if (one && x.recurrence !== ev.recurrence) return x;
        if (j.kind === "delete") return null;
        const tag = mark ? { waiting: !j.held, job: j.id } : {}; // Held for its undo: not waiting yet
        const alarm = "alarms" in ev ? { alarm: ev.alarms.length ? Math.min(...ev.alarms) : -1 } : {};
        if (!x.repeats || one) return Object.assign({}, x, ev, alarm, { etag: x.etag, own: one }, tag);
        if (x.own) return Object.assign({}, x, tag);
        let times;
        if (x.allDay) {
            const days = Math.round((dateOf(ev.start) - dateOf(ev.origStart)) / 86400000);
            const length = Math.round((dateOf(ev.end) - dateOf(ev.start)) / 86400000);
            const s = dateOf(x.start);
            s.setDate(s.getDate() + days);
            times = { start: key(s), end: key(new Date(s.getFullYear(), s.getMonth(), s.getDate() + length)) };
        } else {
            const start = x.start + ev.start - ev.origStart;
            times = { start: start, end: start + ev.end - ev.start };
        }
        const extra = {}; // Notes and the reminders, when the change has them
        if ("notes" in ev) extra.notes = ev.notes;
        if ("born" in ev) extra.born = ev.born;
        if ("alarms" in ev) Object.assign(extra, { alarms: ev.alarms, alarm: ev.alarms.length ? Math.min(...ev.alarms) : -1 });
        return Object.assign({}, x, { title: ev.title, place: ev.place }, extra, times, tag);
    }

    // ── Changes: the outbox ──
    property var outbox: [] // { id, kind: add | update | delete, calendar, event (as caldav.py takes it, with its href) }, oldest first
    property bool offline: false // The last try couldn't reach the server: the outbox waits
    property string sendError: "" // A change that waited and then was refused: what it was and why
    readonly property bool sending: writer.running
    signal saved(string job, bool ok, string error) // ok and error "offline": kept, to go later
    function newId() { return Date.now().toString(36) + Math.random().toString(36).slice(2, 8); }
    function setOutbox(list) {
        outbox = list;
        outboxFile.setText(JSON.stringify(list));
    }
    function queue(job, change) {
        release(); // The change before can't be taken back now
        setOutbox(outbox.concat([Object.assign(job, { held: true, fresh: false })]));
        offerUndo(job.id, null, change);
        return job.id;
    }

    // ── Undo: each change is held a few seconds before it's sent, while the window offers to take it back. Its card
    // closes at once; if the server refuses it after, the header says why. One at a time: a new change sends the last ──
    readonly property int holdMs: 8000
    // { id, before (the job it replaced, or null), index, what: add | delete | move | edit, title, allDay, start, end, was (a
    // move's old start) }, or null
    property var lastChange: null
    function offerUndo(id, before, change) {
        lastChange = Object.assign({ id: id, before: before, index: outbox.findIndex(j => j.id === id) }, change);
        holdTimer.restart();
        Qt.callLater(() => root.saved(id, true, "")); // After the card has the job's id
    }
    function undo() {
        const c = lastChange;
        if (!c) return;
        lastChange = null;
        holdTimer.stop();
        const list = outbox.slice();
        const i = list.findIndex(j => j.id === c.id);
        if (c.before) {
            if (i >= 0) list[i] = c.before;
            else list.splice(Math.min(c.index, list.length), 0, c.before);
        } else if (i >= 0) {
            list.splice(i, 1);
        }
        setOutbox(list.map(j => j.held ? Object.assign({}, j, { held: false }) : j));
        flush();
    }
    function release(keep) { // Sent now: no taking it back (but `keep`, a job about to be changed again)
        holdTimer.stop();
        lastChange = null;
        if (!outbox.some(j => j.held && j.id !== keep)) return;
        setOutbox(outbox.map(j => j.held && j.id !== keep ? Object.assign({}, j, { held: false }) : j));
        flush();
    }
    Timer { id: holdTimer; interval: root.holdMs; onTriggered: root.release() }
    // What a change was, for the undo bar
    function described(what, e, ev) {
        return { what: what, title: ev?.title ?? e?.title ?? "", allDay: ev?.allDay ?? e?.allDay ?? false,
                 start: ev?.start ?? e?.start, end: ev?.end ?? e?.end, was: e?.start, scope: e?.repeats ? "x" : "" };
    }
    // A change to one still waiting, rather than another after it: the one being sent can't be changed now
    function waitingJob(e) {
        if (!e.job || (writer.running && writer.job?.id === e.job)) return null;
        return outbox.find(j => j.id === e.job) ?? null;
    }

    // { title, place, notes, alarms, allDay, start, end, repeat } (as caldav.py takes them) to a calendar. Returns the job, for saved()
    function add(calendarHref, event) {
        const uid = newId() + "-ninomae";
        const alarms = event.alarms ?? [];
        return queue({ id: newId(), kind: "add", calendar: calendarHref,
                       event: Object.assign({ calendar: calendarHref, uid: uid, href: (calendarHref.endsWith("/") ? calendarHref : calendarHref + "/") + uid + ".ics",
                                              etag: "", notes: "", repeats: !!event.repeat?.freq, recurrence: "" }, event,
                                            { alarms: alarms, alarm: alarms.length ? Math.min(...alarms) : -1 }) },
                     described("add", null, event));
    }
    // An event from `shown` with { title, place, allDay, start, end } changed, and `notes`, `alarms` and `repeat` when they
    // are. One that repeats, `scope`: "one" (that day only) or "all" (every repeat, moved as far as that day was)
    function edit(e, changes, scope) {
        const j = waitingJob(e);
        if (e.job && !j) return "";
        // Only its times changed: a move
        const moved = (changes.start !== e.start || changes.end !== e.end) && changes.title === e.title
            && (changes.place ?? "") === (e.place ?? "") && changes.allDay === e.allDay && !("notes" in changes) && !("alarms" in changes) && !("repeat" in changes);
        const change = described(moved ? "move" : "edit", e, changes);
        // A change to one still waiting, of the same kind: put together with it
        if (j && (j.kind === "add" || (j.event.scope ?? "") === (scope ?? "") && (scope !== "one" || j.event.recurrence === e.recurrence))) {
            const merged = Object.assign({}, j.event, changes);
            const before = lastChange?.id === j.id ? lastChange.before : j; // Undo goes back to before both
            if (lastChange?.id !== j.id) {
                setOutbox(outbox.map(x => x.id === j.id ? Object.assign({}, x, { held: true }) : x));
                release(j.id);
            }
            setOutbox(outbox.map(x => x.id === j.id ? Object.assign({}, x, { event: merged, held: true, fresh: false }) : x));
            offerUndo(j.id, before, change);
            return j.id;
        }
        const event = Object.assign({}, e, changes, { origStart: e.start, scope: e.repeats ? scope : "" });
        for (const k of ["colour", "first", "last", "waiting", "job"]) delete event[k];
        for (const k of ["notes", "alarm", "alarms", "repeat", "born"]) if (!(k in changes)) delete event[k]; // Left as the server has them
        delete event.label;
        return queue({ id: newId(), kind: "update", calendar: e.calendar, event: event }, change);
    }
    // One that repeats, `scope`: "one" (that day skipped) or "all"
    function remove(e, scope) {
        const j = waitingJob(e);
        if (e.job && !j) return "";
        const change = Object.assign(described("delete", e, null), { scope: e.repeats ? scope : "" });
        if (j?.kind === "add") { // Never sent: nothing to delete, only the add to drop (and to put back, for undo)
            const before = lastChange?.id === j.id ? lastChange.before : j;
            if (lastChange?.id !== j.id) release(j.id);
            const index = outbox.findIndex(x => x.id === j.id);
            setOutbox(outbox.filter(x => x.id !== j.id));
            offerUndo(j.id, before, change);
            if (lastChange) lastChange = Object.assign({}, lastChange, { index: index });
            return "";
        }
        return queue({ id: newId(), kind: "delete", calendar: e.calendar,
                       event: { href: e.href, etag: e.etag, title: e.title, repeats: e.repeats, recurrence: e.recurrence ?? "", scope: e.repeats ? scope : "" } }, change);
    }

    function flush() {
        if (writer.running || outbox.length === 0 || outbox[0].held) return;
        const job = outbox[0];
        writer.job = job;
        writer.command = job.kind === "add" ? ["python3", root.script, "add", job.calendar] : ["python3", root.script, job.kind];
        writer.stdinEnabled = true;
        writer.running = true;
    }
    Process {
        id: writer
        property var job
        onRunningChanged: if (running) { write(JSON.stringify(job.event)); stdinEnabled = false; }
        stdout: StdioCollector {
            onStreamFinished: {
                let result;
                try { result = JSON.parse(text); } catch (e) { result = { ok: false, error: Translation.tr("The calendar script failed") }; }
                const job = writer.job;
                const tried = root.outbox.find(j => j.id === job.id);
                if (result.offline) {
                    root.offline = true;
                    if (tried?.fresh !== false) { // Its first try: the card closes, it waits
                        root.setOutbox(root.outbox.map(j => j.id === job.id ? Object.assign({}, j, { fresh: false }) : j));
                        root.saved(job.id, true, "offline");
                    }
                    return;
                }
                root.offline = false;
                root.setOutbox(root.outbox.filter(j => j.id !== job.id));
                if (result.ok) {
                    root.apply(job, result.etag ?? "");
                    root.saved(job.id, true, "");
                } else if (tried?.fresh === false) { // It waited, and now it's refused: said in the header
                    root.sendError = Translation.tr("Couldn't send “%1”: %2").arg(job.event.title ?? Translation.tr("a deleted event")).arg(result.error);
                } else {
                    root.saved(job.id, false, result.error ?? "");
                }
                if (root.outbox.length > 0) root.flush();
                else root.sync(); // All sent: what the server has now
            }
        }
    }
    // A change the server took, put in what's here at once (the sync after it brings the server's own copy), with the
    // file's new ETag, here and on the changes still waiting to change it after
    function apply(job, etag) {
        const href = job.event.href;
        const tagged = x => x.href === href ? Object.assign({}, x, { etag: etag }) : x;
        if (job.kind === "add") events = events.concat([Object.assign({}, job.event, { etag: etag })]);
        else events = events.map(x => x.href === href ? patch(x, job, false) : x).filter(x => x).map(tagged);
        setOutbox(outbox.map(j => j.event.href === href ? Object.assign({}, j, { event: tagged(j.event) }) : j));
    }
    Timer { // While something waits for the server: another try every minute
        interval: 60000
        repeat: true
        running: root.offline && root.outbox.length > 0 && !writer.running
        onTriggered: root.flush()
    }
    FileView { // The outbox, kept: changes made offline survive a restart
        id: outboxFile
        printErrors: false // None yet: nothing waiting
        path: `${FileUtils.trimFileProtocol(Directories.state)}/calendar-outbox.json`
        onLoaded: {
            try {
                const list = JSON.parse(text());
                if (Array.isArray(list) && list.length > 0 && root.outbox.length === 0) {
                    root.outbox = list.map(j => Object.assign({}, j, { fresh: false, held: false }));
                    root.flush();
                }
            } catch (e) {}
        }
    }

    // ── A repeating event's repeat, for the card ──
    property var rule: null // { href, loading, repeat ({ freq, interval, count, byday, until, other } or null), error }
    function fetchRule(e) {
        rule = { href: e.href, loading: true, repeat: null, error: "" };
        if (ruleFetch.running) return; // The one on its way finishes first, then this is asked (onExited)
        ruleFetch.href = e.href;
        ruleFetch.stdinEnabled = true;
        ruleFetch.running = true;
    }
    Process {
        id: ruleFetch
        property string href
        onExited: if (root.rule?.loading && root.rule.href !== href) root.fetchRule({ href: root.rule.href })
        command: ["python3", root.script, "rule"]
        onRunningChanged: if (running) { write(JSON.stringify({ href: href })); stdinEnabled = false; } // Closed: read to its end
        stdout: StdioCollector {
            onStreamFinished: {
                let result;
                try { result = JSON.parse(text); } catch (e) { result = { ok: false, error: Translation.tr("The calendar script failed") }; }
                if (root.rule?.href !== ruleFetch.href) return; // Asked for another since
                root.rule = { href: ruleFetch.href, loading: false, repeat: result.ok ? result.repeat : null, error: result.ok ? "" : result.error };
            }
        }
    }

    // ── Search: a year back to a year ahead ──
    property string searchText: ""
    property var found: [] // As `shown`: each with its colour, first and last
    property string searchError: ""
    readonly property bool searching: searcher.running
    function search(text) {
        searchText = text.trim();
        if (searchText.length < 2) { found = []; searchError = ""; return; }
        if (searcher.running) return; // The one on its way finishes first, then this is asked (onExited)
        searcher.asked = searchText;
        searcher.command = ["python3", root.script, "search", searchText];
        searcher.running = true;
    }
    Process {
        id: searcher
        property string asked
        onExited: if (root.searchText !== asked) root.search(root.searchText)
        stdout: StdioCollector {
            onStreamFinished: {
                let result;
                try { result = JSON.parse(text); } catch (e) { result = { ok: false, error: Translation.tr("The calendar script failed") }; }
                if (root.searchText !== searcher.asked) return; // Asked for another since
                root.searchError = result.ok ? "" : result.error;
                root.found = (result.events ?? []).filter(e => !root.hidden.includes(e.calendar)).map(e => {
                    const first = e.allDay ? root.dateOf(e.start) : new Date(e.start);
                    const last = e.allDay ? new Date(Math.max(root.dateOf(e.end) - 86400000, first)) : new Date(Math.max(e.end - 1, e.start));
                    first.setHours(0, 0, 0, 0);
                    last.setHours(0, 0, 0, 0);
                    return Object.assign({ colour: root.colourOf(e.calendar), first: first.getTime(), last: last.getTime(), label: root.labelOf(e, first) }, e);
                });
            }
        }
    }

    // ── Reminders ──
    property bool remindersOn: false
    property var reminded: ({}) // "uid|start" → when its notification came (ms), kept a couple of days
    function startReminders() { remindersOn = true; }
    property bool booting: true // The first fetch for them fetches again: what's changed since the shell last ran
    function reminderKey(e, start) { return `${e.uid}|${start}`; }
    function checkReminders() {
        const now = Date.now();
        let changed = false;
        for (const e of shown) {
            for (const minutes of e.alarms ?? (e.alarm >= 0 ? [e.alarm] : [])) {
                const start = e.allDay ? dateOf(e.start).getTime() : e.start;
                const at = start - minutes * 60000;
                if (now < at || now > at + 10 * 60000) continue; // Not yet, or long gone (the shell wasn't running)
                const k = reminderKey(e, start) + (minutes === e.alarm ? "" : `|${minutes}`); // The first as it always was
                if (reminded[k]) continue;
                reminded[k] = now;
                changed = true;
                notify(e, start, now);
            }
        }
        snoozesDue(now);
        clock = now;
        findSoon(now);
        const day = new Date(now).setHours(0, 0, 0, 0);
        if (day !== pinToday) { pinToday = day; dropPastPins(); }
        if (changed) {
            const keep = {};
            for (const k in reminded) if (now - reminded[k] < 2 * 86400000) keep[k] = reminded[k];
            reminded = keep;
            remindedFile.setText(JSON.stringify(keep));
        }
    }
    // { uid, start, at }: reminders snoozed, due again at `at`, and ones asked for in the clock's drop-down (Remind me).
    // Kept in a file: one asked for days ahead survives a restart
    property var snoozed: []
    function setSnoozed(list) {
        snoozed = list;
        snoozedFile.setText(JSON.stringify(list));
    }
    // Remind me, in minutes before it starts: as new events have it, or 10 (without one, or when it's sooner than that)
    readonly property int remindBefore: Config.options.calendar.defaultReminder > 0 ? Config.options.calendar.defaultReminder : 10
    readonly property int remindLeast: Math.min(10, remindBefore) // Any closer, there's nothing to remind of
    function askedFor(e) { return e ? snoozed.find(z => z.uid === e.uid && z.start === e.start) ?? null : null; }
    function askedBefore(e) { // How long before it the one asked for comes, in ms, 0 for none (or one snoozed past its start)
        const asked = askedFor(e);
        return asked ? Math.max(0, e.start - asked.at) : 0;
    }
    function reminderAsked(e) { return askedFor(e) !== null; }
    function toggleReminder(e) { // A timed event yet to start
        const asked = askedFor(e), before = e.start - Date.now() > remindBefore * 60000 ? remindBefore : remindLeast;
        setSnoozed(asked ? snoozed.filter(z => z !== asked)
            : snoozed.concat([{ uid: e.uid, start: e.start, at: e.start - before * 60000 }]));
    }
    FileView {
        id: snoozedFile
        printErrors: false // None yet: nothing asked for
        path: `${FileUtils.trimFileProtocol(Directories.state)}/calendar-snoozed.json`
        onLoaded: {
            try {
                const list = JSON.parse(text());
                if (Array.isArray(list)) root.snoozed = list.filter(z => z.start > Date.now() - 86400000).concat(root.snoozed);
            } catch (e) {}
        }
    }
    function reminderBody(e, start, now) {
        const time = Qt.formatTime(new Date(start), Config.options.time.format);
        const when = e.allDay ? (sameDay(new Date(start), new Date(now)) ? Translation.tr("Today") : Translation.tr("All day, %1").arg(Qt.formatDate(new Date(start), "ddd d MMM")))
            : start - now > 60000 ? Translation.tr("Starts at %1, in %2").arg(time).arg(soon(start - now))
            : start - now > -60000 ? Translation.tr("Starts now, %1").arg(time)
            : Translation.tr("Started at %1").arg(time);
        return [when, e.place ?? ""].filter(x => x !== "").join(" · ");
    }
    function notify(e, start, now) { // Its notification: Join (a meeting link), Snooze, Open; what's clicked comes back on stdout
        const link = meetingLink(e);
        const close = e.allDay || start - now <= 5 * 60000;
        const args = ["notify-send", "-a", "Calendar", "-i", "x-office-calendar"];
        if (link !== "") args.push("--action=join=" + Translation.tr("Join"));
        args.push("--action=snooze=" + (close ? Translation.tr("Snooze 5 min") : Translation.tr("Snooze 10 min")));
        args.push("--action=open=" + Translation.tr("Open"));
        args.push(e.label ?? e.title, reminderBody(e, start, now));
        reminderProcess.createObject(root, { command: args, info: { uid: e.uid, start: start, link: link, minutes: close ? 5 : 10 } });
    }
    function reminderAction(info, action) {
        if (action === "join") Qt.openUrlExternally(info.link);
        else if (action === "open") openOn(new Date(info.start));
        else if (action === "snooze")
            setSnoozed(snoozed.concat([{ uid: info.uid, start: info.start, at: Date.now() + info.minutes * 60000 }]));
    }
    Component {
        id: reminderProcess
        Process {
            id: reminderRun
            property var info
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    root.reminderAction(reminderRun.info, text.trim());
                    reminderRun.destroy();
                }
            }
        }
    }
    function snoozesDue(now) { // Snoozed reminders whose time has come: again, the event as it is now
        const due = snoozed.filter(z => z.at <= now);
        if (due.length === 0) return;
        const here = z => shown.find(x => x.uid === z.uid && (x.allDay ? dateOf(x.start).getTime() : x.start) === z.start);
        const left = snoozed.filter(z => z.at > now || (!here(z) && z.start > now)); // Its days not fetched yet: once they are
        if (left.length !== snoozed.length) setSnoozed(left);
        for (const z of due) {
            const e = here(z);
            if (e && (e.allDay ? z.start + 86400000 : e.end) > now) notify(e, z.start, now);
        }
    }

    // ── Meeting links ──
    // A video call's address in an event's place or notes (Meet, Zoom, Teams, Jitsi, Whereby, Discord), else "": Join opens it
    readonly property var meetingPattern: /(?:https?:\/\/)?(?:[\w-]+\.)?(?:meet\.google\.com\/[\w-]+|zoom\.us\/(?:j|my|w)\/[\w?=.&-]+|teams\.microsoft\.com\/l\/meetup-join\/\S+|teams\.live\.com\/meet\/\S+|meet\.jit\.si\/[\w-]+|whereby\.com\/[\w-]+|discord\.(?:gg|com\/invite|com\/channels)\/[\w\/-]+)/i
    function meetingLink(e) {
        if (!e) return "";
        for (const text of [e.place ?? "", e.notes ?? ""]) {
            const m = meetingPattern.exec(text);
            if (!m) continue;
            const link = m[0].replace(/[).,;>\]]+$/, "");
            return /^https?:/i.test(link) ? link : `https://${link}`;
        }
        return "";
    }

    // ── Places and links: a place opens in Maps (or is a link itself), links in notes open ──
    readonly property var linkPattern: /\b(?:https?:\/\/|www\.)[^\s<>"]+/
    function isLink(text) { return /^(?:https?:\/\/|www\.)\S+$/i.test((text ?? "").trim()); }
    function withScheme(link) { return /^https?:/i.test(link) ? link : `https://${link}`; }
    function placeUrl(place) {
        const p = (place ?? "").trim();
        return p === "" ? "" : isLink(p) ? withScheme(p) : "https://www.google.com/maps/search/?api=1&query=" + encodeURIComponent(p);
    }
    function directionsUrl(place) {
        const p = (place ?? "").trim();
        return p === "" || isLink(p) ? "" : "https://www.google.com/maps/dir/?api=1&destination=" + encodeURIComponent(p);
    }
    // Text for a StyledText Text: escaped, its links as links (without the stop or bracket after them), lines kept
    function linked(text) {
        const esc = t => t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const all = text ?? "", find = new RegExp(linkPattern.source, "gi"); // No matchAll in QML's JS engine
        let out = "", at = 0, m;
        while ((m = find.exec(all)) !== null) {
            const link = m[0].replace(/[).,;:!?\]]+$/, "");
            out += esc(all.slice(at, m.index)) + `<a href="${esc(withScheme(link))}">${esc(link)}</a>`;
            at = m.index + link.length;
        }
        return (out + esc(all.slice(at))).replace(/\n/g, "<br>");
    }

    // ── What's next, for the bar ──
    // A timed event starting within Settings' barNextBefore minutes (the soonest), else null. Kept while the window shows another month
    // (its events aren't here then) until it starts
    property var soonEvent: null
    property real clock: Date.now() // The last tick
    function findSoon(now) {
        let best = null;
        for (const e of shown)
            if (!e.allDay && e.start > now && e.start - now <= Config.options.calendar.barNextBefore * 60000 && (!best || e.start < best.start)) best = e;
        if (!best && soonEvent && soonEvent.start > now && !shown.some(x => x.uid === soonEvent.uid)) best = soonEvent;
        soonEvent = best;
    }
    Timer { // When it starts, at once: off the bar
        running: !!root.soonEvent
        interval: Math.max(1000, (root.soonEvent?.start ?? 0) - root.clock + 500)
        onTriggered: { root.clock = Date.now(); root.findSoon(root.clock); }
    }

    // ── Countdowns ──
    property var pins: [] // { uid, start (all day: its date, else ms), title, allDay }, as pinned
    function pinOf(e) { return { uid: e.uid, start: e.start, title: e.title, allDay: e.allDay }; }
    function samePin(p, e) { return p.uid === e.uid && (!e.repeats || p.start === e.start); }
    function isCountdown(e) { return !!e && pins.some(p => samePin(p, e)); }
    function toggleCountdown(e) {
        pins = isCountdown(e) ? pins.filter(p => !samePin(p, e)) : pins.concat([pinOf(e)]);
        pinsFile.setText(JSON.stringify(pins));
    }
    // The pins to come, nearest first: { uid, title, colour, day (midnight, ms), days (from today), allDay, start }.
    // As the event is now when it's here (renamed, moved), else as it was pinned
    property real pinToday: { const d = new Date(); d.setHours(0, 0, 0, 0); return d.getTime(); }
    readonly property var countdowns: {
        const list = [];
        for (const p of pins) {
            const e = shown.find(x => samePin(p, x));
            const q = e ? pinOf(e) : p;
            const day = q.allDay ? dateOf(q.start).getTime() : new Date(q.start).setHours(0, 0, 0, 0);
            if (day < pinToday) continue;
            list.push({ uid: q.uid, title: q.title, allDay: q.allDay, start: q.start, day: day, colour: e ? e.colour : Appearance.colors.colPrimary,
                days: Math.round((day - pinToday) / 86400000) });
        }
        return list.sort((a, b) => a.day - b.day || (a.allDay ? 0 : a.start) - (b.allDay ? 0 : b.start));
    }
    function dropPastPins() { // Their day gone: out of the file too
        const left = pins.filter(p => (p.allDay ? dateOf(p.start).getTime() : new Date(p.start).setHours(0, 0, 0, 0)) >= pinToday);
        if (left.length === pins.length) return;
        pins = left;
        pinsFile.setText(JSON.stringify(left));
    }
    function countdownText(c) { // "today", "tomorrow", "10 days"
        return c.days === 0 ? Translation.tr("today") : c.days === 1 ? Translation.tr("tomorrow") : Translation.tr("%1 days").arg(c.days);
    }
    FileView {
        id: pinsFile
        printErrors: false
        path: `${FileUtils.trimFileProtocol(Directories.state)}/calendar-countdowns.json`
        onLoaded: {
            try {
                const list = JSON.parse(text());
                if (Array.isArray(list)) { root.pins = list; root.dropPastPins(); }
            } catch (e) {}
        }
    }

    // ── Opening the window ──
    readonly property string windowTitle: "Ninomae Calendar" // The window rule in window-rules.default.json matches this
    function open() { // Already open: brought to the front
        if (GlobalStates.calendarOpen)
            Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.focus({ window = "title:^${windowTitle}$" })`]);
        GlobalStates.calendarOpen = true;
    }
    property var showDay: null // A day for the window to show, taken (and cleared) as it opens
    function openOn(day) {
        const d = new Date(day);
        d.setHours(0, 0, 0, 0);
        showDay = d;
        open();
    }

    property bool adding: false // The day to show gets a new event: its card opens with it
    function addOn(day) {
        adding = true;
        openOn(day);
    }

    function soon(ms) { // How long until, in words
        const m = Math.max(1, Math.round(ms / 60000));
        if (m < 60) return Translation.tr("%1 min").arg(m);
        if (m < 1440) return m % 60 === 0 ? Translation.tr("%1 h").arg(m / 60) : Translation.tr("%1 h %2 min").arg(Math.floor(m / 60)).arg(m % 60);
        return Math.round(m / 1440) === 1 ? Translation.tr("a day") : Translation.tr("%1 days").arg(Math.round(m / 1440));
    }
    Timer { // Every half minute: anything due
        interval: 30000
        repeat: true
        running: root.remindersOn && root.loadedOnce
        triggeredOnStart: true
        onTriggered: root.checkReminders()
    }
    // The next days, for what's due: fetched when they aren't here (the window left on another month), with `refresh`
    // fetched again anyway
    function keepUp(refresh) {
        const t = new Date();
        t.setHours(0, 0, 0, 0);
        load(t, new Date(t.getFullYear(), t.getMonth(), t.getDate() + 3), refresh);
    }
    Timer { // Fresh every syncMinutes while the window's closed (its own sync runs while it's open)
        interval: Math.max(5, Config.options.calendar.syncMinutes) * 60000
        repeat: true
        running: root.remindersOn && root.setUp && root.loadedOnce && !GlobalStates.calendarOpen
        onRunningChanged: if (running) { root.keepUp(root.booting); root.booting = false; }
        onTriggered: root.keepUp(true)
    }
    FileView { // Reminders already shown: not again after a restart
        id: remindedFile
        printErrors: false
        path: `${FileUtils.trimFileProtocol(Directories.state)}/calendar-reminded.json`
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (data && typeof data === "object") root.reminded = Object.assign({}, data, root.reminded);
            } catch (e) {}
        }
    }
}
