import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls.Basic

/**
 * New event, over the calendar window: picked, not typed. The name, then When in one well: two weeks of
 * days to click (‹ › for others; all day, the first day then the last, the days between tinted; else a click moves
 * it), the time with its length and an All day switch, and an hour ruler under it to drag (its ends, or the middle to
 * move it; 15 minutes a step, 5 with Shift). Then two tiles, Remind me and Repeats (a new one): lit when set, ‹ › to
 * step through the choices, a click drops the list of them under it with what each means (1 h before · 7:00 AM).
 * Where and Notes typed in one well. The calendar is a chip by the title (a list when there are more). What it clashes
 * with is named by Save.
 *
 * Enter saves (but in the notes), Esc closes what's open, then the card; a click beside the card cancels. Saved, the
 * calendar syncs and shows it; with the server out of reach it waits, and goes when it can.
 *
 * With `editing` (an event from the calendar), Edit event: the same, filled in, in the calendar it's in. One that
 * repeats: Just this one | Every repeat at the top (this one, first), all day or not as it is: every repeat moves as
 * far as this one does, and with Every repeat its repeat can be changed (or stopped): it's asked of the server first,
 * and one made in another app with rules this card hasn't got is left as it is. With `copyOf`, Duplicate: a new one
 * filled in from it (not its repeat), on its day to move.
 *
 * Remind me takes several reminders: its list stays open, each one ticked or not; ‹ › step through them while there's
 * one at most.
 */
Item {
    id: root
    property var day // The day chosen in the month: where it starts
    property var today
    property real now
    property var editing: null // The event being edited; null, a new one
    property var copyOf: null // A new one filled in from this event (Duplicate)
    readonly property var source: editing ?? copyOf // What it's filled in from
    signal done()

    readonly property bool repeats: editing?.repeats ?? false
    property string scope: "one" // One that repeats: "one" (this day) or "all" (every repeat)
    property string calendar: source ? source.calendar : CalendarService.defaultCalendar
    property string error: ""
    property string job: "" // The change sent, until saved() says how it went

    // ── When ──
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); }
    property var when: source ? new Date(source.first) : new Date(day.getFullYear(), day.getMonth(), day.getDate())
    property bool allDay: source?.allDay ?? false
    // Days after its first it goes on to (one over several days keeps its length when its first day moves)
    property int spanDays: source ? Math.round((source.last - source.first) / 86400000) : 0
    readonly property var lastDay: addDays(when, spanDays)
    property bool pickingLast: false // All day: the next day clicked is its last
    readonly property int weekStart: Config.options.calendar.weekStart
    function weekOf(d) { return addDays(d, -((d.getDay() - weekStart + 7) % 7)); }
    property var stripStart: null // The first of the two weeks shown: its week, then as ‹ › move it
    function pickDay(d) {
        if (allDay && pickingLast && d >= when) { // Its last day
            spanDays = Math.round((d - when) / 86400000);
            pickingLast = false;
        } else if (allDay) { // Its first day; the next click, its last
            when = d;
            spanDays = 0;
            pickingLast = true;
        } else when = d; // Timed: moved, keeping its length
    }
    function relative(d) { // How far off the day is
        const n = Math.round((d - today) / 86400000);
        if (n === 0) return Translation.tr("today");
        if (n === 1) return Translation.tr("tomorrow");
        if (n === -1) return Translation.tr("yesterday");
        if (n < 0) return n > -14 ? Translation.tr("%1 days ago").arg(-n) : Translation.tr("%1 weeks ago").arg(Math.round(-n / 7));
        return n < 14 ? Translation.tr("in %1 days").arg(n) : Translation.tr("in %1 weeks").arg(Math.round(n / 7));
    }
    function dayText(d) { return Qt.formatDate(d, d.getFullYear() === today.getFullYear() ? "ddd d MMM" : "ddd d MMM yyyy"); }

    // Times in minutes from midnight (the end up to 1440, midnight after). Today it starts at the next hour, other days at 9
    function minutesOf(ms) { const d = new Date(ms); return d.getHours() * 60 + d.getMinutes(); }
    property int startAt: -1 // A new one at a time picked in the week (minutes), else -1
    property int endAt: -1
    property int startMinutes: source && !source.allDay ? minutesOf(source.start) : startAt >= 0 ? startAt
        : root.today && when.getTime() === today.getTime() ? Math.min(23, new Date(now).getHours() + 1) * 60 : 9 * 60
    property int endMinutes: source && !source.allDay ? (minutesOf(source.end) || 1440) : endAt > startAt && startAt >= 0 ? endAt : Math.min(1440, startMinutes + 60)
    readonly property int length: (endMinutes - startMinutes + 1440) % 1440 || 1440
    function parseTime(text) { // "7", "7pm", "7:30 pm", "19:30", "1930" → minutes, else -1
        const m = text.trim().toLowerCase().replace(/\./g, "").match(/^(\d{1,2})(?::?(\d{2}))?\s*(am|pm|a|p)?$/);
        if (!m) return -1;
        let h = Number(m[1]);
        const min = Number(m[2] ?? 0);
        if (m[3]) {
            if (h < 1 || h > 12) return -1;
            h = h % 12 + (m[3].startsWith("p") ? 12 : 0);
        }
        return h > 23 || min > 59 ? -1 : h * 60 + min;
    }
    function setStart(m) { // Typed: the end moves with it, keeping its length
        const len = length;
        startMinutes = m;
        endMinutes = m + len > 1440 ? (m + len) % 1440 : m + len;
    }
    function setEnd(m) { endMinutes = m === 0 ? 1440 : m; } // Before the start: it ends the next day
    function timeText(minutes) { return Qt.formatTime(new Date(2000, 0, 1, Math.floor(minutes / 60) % 24, minutes % 60), Config.options.time.format); }
    function lengthText(m) {
        if (m < 60) return Translation.tr("%1 min").arg(m);
        const h = Math.floor(m / 60), rest = m % 60;
        if (rest === 0) return Translation.tr("%1 h").arg(h);
        if (rest === 30) return Translation.tr("%1½ h").arg(h);
        return Translation.tr("%1 h %2 min").arg(h).arg(rest);
    }
    function setAllDay(on) {
        allDay = on;
        pickingLast = false;
    }

    // ── Remind me: each minutes before it starts, soonest first ──
    function alarmsOf(e) { return e ? (e.alarms ?? (e.alarm >= 0 ? [e.alarm] : [])).slice().sort((a, b) => a - b) : []; }
    property var alarms: alarmsOf(source)
    readonly property var alarmChoices: { // "No reminder" (-1), the usual ones, and any it has besides
        const base = allDay ? [-1, 0, 420, 1440, 10080] : [-1, 0, 10, 30, 60, 1440];
        return [...new Set([...base, ...alarms])].sort((a, b) => a - b);
    }
    function toggleAlarm(m) {
        if (m < 0) alarms = [];
        else alarms = (alarms.includes(m) ? alarms.filter(x => x !== m) : [...alarms, m]).sort((a, b) => a - b);
    }
    function stepAlarm(by) { // ‹ ›: one reminder (or none) to the next choice
        const c = alarmChoices, i = c.indexOf(alarms[0] ?? -1), m = c[Math.max(0, Math.min(c.length - 1, i + by))];
        alarms = m < 0 ? [] : [m];
    }
    function alarmText(m) {
        if (m < 0) return Translation.tr("No reminder");
        if (allDay && m === 0) return Translation.tr("On the day");
        if (allDay && m === 420) return Translation.tr("The evening before");
        if (m === 0) return Translation.tr("At the start");
        if (m < 60) return Translation.tr("%1 min before").arg(m);
        if (m === 10080) return Translation.tr("A week before");
        if (m % 1440 === 0) return m === 1440 ? Translation.tr("A day before") : Translation.tr("%1 days before").arg(m / 1440);
        if (m % 60 === 0) return Translation.tr("%1 h before").arg(m / 60);
        return Translation.tr("%1 h %2 min before").arg(Math.floor(m / 60)).arg(m % 60);
    }
    function alarmWhen(m) { // When it'd come: "7:00 AM", or "Mon 5:00 PM" on another day
        if (m < 0) return "";
        const at = new Date(when.getFullYear(), when.getMonth(), when.getDate(), 0, (allDay ? 0 : startMinutes) - m);
        const time = timeText(at.getHours() * 60 + at.getMinutes());
        return CalendarService.sameDay(at, when) ? time : `${Qt.formatDate(at, "ddd")} ${time}`;
    }

    // ── Repeats: "" (never), DAILY, WEEKLY, FORTNIGHTLY, MONTHLY or YEARLY; how many times (0: forever, or until a day
    // another app set) ──
    property string repeat: ""
    property int times: 0
    // A birthday: the year they were born (0: not one). Only all day; typing it makes it repeat every year
    property int born: source?.born ?? 0
    readonly property int bornSaved: allDay ? born : 0
    readonly property bool birthdayShown: allDay && (born > 0 || repeatEditable)
    property string untilRaw: "" // A repeat's last day as the server has it (YYYYMMDD…), kept while times is 0
    // Editing one that repeats: its repeat comes from the server (ruleReady); one with rules this card hasn't got stays
    property bool ruleReady: !repeats
    property bool ruleSupported: true
    readonly property bool repeatShown: !editing || !repeats || scope === "all"
    readonly property bool repeatEditable: repeatShown && ruleReady && ruleSupported
    property string origRepeat: "{}" // What it was, to send it only when changed
    Connections {
        target: CalendarService
        function onRuleChanged() {
            const r = CalendarService.rule;
            if (!root.editing || r?.href !== root.editing.href || r.loading) return;
            root.applyRule(r.repeat);
        }
    }
    function applyRule(r) {
        if (r && r.freq) {
            const days = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];
            ruleSupported = r.other.length === 0 && (r.interval === 1 || (r.freq === "WEEKLY" && r.interval === 2))
                && (r.freq === "DAILY" || r.byday.length === 0 // Weekly on its own weekday is what it is anyway
                    || (r.freq === "WEEKLY" && r.byday.length === 1 && r.byday[0] === days[when.getDay()]));
            repeat = r.freq === "WEEKLY" && r.interval === 2 ? "FORTNIGHTLY" : r.freq;
            times = r.count;
            untilRaw = r.count ? "" : r.until;
            skipDays = r.freq === "DAILY" && r.byday.length ? [0, 1, 2, 3, 4, 5, 6].filter(d => !r.byday.includes(days[d])) : [];
        }
        origRepeat = JSON.stringify(builtRepeat());
        ruleReady = true;
    }
    function builtRepeat() { // As caldav.py takes it: {} for none
        if (repeat === "") return {};
        return { freq: repeat === "FORTNIGHTLY" ? "WEEKLY" : repeat, interval: repeat === "FORTNIGHTLY" ? 2 : 1, count: times,
                 byday: skipped.length ? [0, 1, 2, 3, 4, 5, 6].filter(x => !skipped.includes(x)).map(x => ["SU", "MO", "TU", "WE", "TH", "FR", "SA"][x]) : [],
                 until: times ? "" : untilRaw };
    }
    readonly property var untilDay: /^\d{8}/.test(untilRaw) ? new Date(Number(untilRaw.slice(0, 4)), Number(untilRaw.slice(4, 6)) - 1, Number(untilRaw.slice(6, 8))) : null
    // Daily: the weekdays left out (getDay numbers). The day it starts on can't be: a repeat's first day always counts
    property var skipDays: []
    readonly property var skipped: repeat === "DAILY" ? skipDays.filter(d => d !== when.getDay()) : []
    readonly property string repeatKind: repeat === "DAILY" && skipped.length === 2 && skipped.includes(0) && skipped.includes(6) ? "WEEKDAYS" : repeat
    readonly property var repeatChoices: ["", "DAILY", "WEEKDAYS", "WEEKLY", "FORTNIGHTLY", "MONTHLY", "YEARLY"]
    function repeatName(k) {
        return { "": Translation.tr("Never"), DAILY: Translation.tr("Daily"), WEEKDAYS: Translation.tr("Weekdays"), WEEKLY: Translation.tr("Weekly"),
                 FORTNIGHTLY: Translation.tr("Every 2 weeks"), MONTHLY: Translation.tr("Monthly"), YEARLY: Translation.tr("Yearly") }[k] ?? "";
    }
    function pickRepeat(k) {
        if (k === "WEEKDAYS") {
            repeat = "DAILY";
            skipDays = [0, 6];
            if (when.getDay() === 0 || when.getDay() === 6) when = addDays(when, when.getDay() === 0 ? 1 : 2); // From the next weekday
        } else {
            repeat = k;
            skipDays = [];
        }
    }
    function toggleDay(d) { skipDays = skipDays.includes(d) ? skipDays.filter(x => x !== d) : [...skipDays, d]; }
    function ordinal(n) { return n + ([11, 12, 13].includes(n % 100) ? "th" : ["th", "st", "nd", "rd"][n % 10] ?? "th"); }
    function dayList(days) { // In the week's order: one in full ("Wednesday"), more short ("Mon, Wed and Fri")
        const format = days.length > 1 ? Locale.ShortFormat : Locale.LongFormat;
        const names = days.slice().sort((a, b) => (a - weekStart + 7) % 7 - (b - weekStart + 7) % 7).map(d => Qt.locale().dayName(d, format));
        return names.length < 2 ? names.join("") : Translation.tr("%1 and %2").arg(names.slice(0, -1).join(", ")).arg(names[names.length - 1]);
    }
    function repeatMeaning(k, skip) { // What a choice means, from the day it starts
        const day = Qt.formatDate(when, "dddd");
        switch (k) {
        case "DAILY": {
            const off = (skip ?? []).filter(d => d !== when.getDay()), kept = [0, 1, 2, 3, 4, 5, 6].filter(d => !off.includes(d));
            if (off.length === 0) return Translation.tr("Every day");
            if (off.length === 2 && off.includes(0) && off.includes(6)) return Translation.tr("Monday to Friday");
            return kept.length <= 3 ? Translation.tr("Every %1").arg(dayList(kept)) : Translation.tr("Every day but %1").arg(dayList(off));
        }
        case "WEEKDAYS": return Translation.tr("Monday to Friday");
        case "WEEKLY": return Translation.tr("Every %1").arg(day);
        case "FORTNIGHTLY": return Translation.tr("Every second %1").arg(day);
        case "MONTHLY": return Translation.tr("Every month on the %1").arg(ordinal(when.getDate()));
        case "YEARLY": return Translation.tr("Every year on %1").arg(Qt.formatDate(when, "d MMMM"));
        }
        return Translation.tr("Just this once");
    }
    readonly property string repeatLine: {
        const words = repeatMeaning(repeat, skipDays);
        if (repeat !== "" && times > 0) return Translation.tr("%1, %2 times").arg(words).arg(times);
        if (repeat !== "" && untilDay) return Translation.tr("%1, until %2").arg(words).arg(Qt.formatDate(untilDay, "d MMM yyyy"));
        return words;
    }

    // ── What it clashes with ──
    readonly property string clashText: {
        const others = CalendarService.shown.filter(e => !editing || e.href !== editing.href || e.recurrence !== editing.recurrence);
        let hit;
        if (allDay) {
            hit = others.filter(e => e.allDay && e.first <= lastDay.getTime() && e.last >= when.getTime());
            if (hit.length === 0) return "";
            const on = new Date(Math.max(hit[0].first, when.getTime()));
            return hit.length === 1 ? Translation.tr("%1 is on %2").arg(hit[0].title).arg(Qt.formatDate(on, "ddd d"))
                : Translation.tr("%1 and %2 more on those days").arg(hit[0].title).arg(hit.length - 1);
        }
        const s = new Date(when.getFullYear(), when.getMonth(), when.getDate(), 0, startMinutes).getTime();
        const e = new Date(when.getFullYear(), when.getMonth(), when.getDate() + spanDays, 0, endMinutes > startMinutes ? endMinutes : endMinutes + 1440).getTime();
        hit = others.filter(x => !x.allDay && x.start < e && x.end > s);
        if (hit.length === 0) return "";
        return hit.length === 1 ? Translation.tr("Clashes with %1 at %2").arg(hit[0].title).arg(timeText(minutesOf(hit[0].start)))
            : Translation.tr("Clashes with %1 and %2 more").arg(hit[0].title).arg(hit.length - 1);
    }

    // ── Saving ──
    readonly property bool valid: nameField.text.trim() !== "" && calendar !== ""
    function save() {
        if (!valid || job !== "") return;
        error = "";
        const y = when.getFullYear(), mo = when.getMonth(), d = when.getDate();
        let event;
        if (allDay) {
            event = { allDay: true, start: CalendarService.key(when), end: CalendarService.key(new Date(y, mo, d + spanDays + 1)) };
        } else {
            const start = new Date(y, mo, d, 0, startMinutes).getTime();
            let end = new Date(y, mo, d + spanDays, 0, endMinutes).getTime();
            if (end <= start) end += 86400000; // Ends after midnight
            event = { allDay: false, start: start, end: end };
        }
        event.title = nameField.text.trim();
        event.place = placeField.text.trim();
        // Notes, the reminders and the repeat go when they're new or changed (the server keeps them as they are otherwise)
        const notes = notesField.text.trim();
        if (!editing || notes !== (editing.notes ?? "")) event.notes = notes;
        if (!editing || alarms.join() !== alarmsOf(editing).join()) event.alarms = alarms;
        if (!editing && repeat !== "") event.repeat = builtRepeat();
        if (editing && repeatEditable && JSON.stringify(builtRepeat()) !== origRepeat) event.repeat = builtRepeat();
        if (editing ? bornSaved !== (editing.born ?? 0) : bornSaved > 0) event.born = bornSaved;
        job = editing ? CalendarService.edit(editing, event, scope) : CalendarService.add(calendar, event);
        if (job === "") error = Translation.tr("It's being sent right now. Try again in a moment");
    }
    Connections {
        target: CalendarService
        function onSaved(job, ok, error) {
            if (job !== root.job) return;
            root.job = "";
            if (ok) root.done();
            else root.error = error;
        }
    }

    // ── Name suggestions: a new one's name, as it's typed, offers events made before with that name, each with its
    // usual day, time and place. Picking one (a click, or Tab for the first) fills in its time, length, place,
    // calendar and reminders; the day stays the one chosen ──
    property bool filling: false // The name being put in from a suggestion, not typed
    property bool suggestionsShut: false // Esc, or one picked: shut until the name's typed again
    property string filledFrom: "" // The name a suggestion filled it in from
    property int suggestionIndex: 0
    // Every name in what's loaded, once: how often, the latest time it was on (gone by first), its usual weekday
    readonly property var history: {
        const byName = {};
        for (const e of CalendarService.shown) {
            const k = e.title.trim().toLowerCase();
            if (k === "") continue;
            const h = byName[k] ?? (byName[k] = { title: e.title.trim(), count: 0, last: null, days: [0, 0, 0, 0, 0, 0, 0] });
            h.count++;
            h.days[new Date(e.first).getDay()]++;
            const past = e.start <= now, lastPast = h.last && h.last.start <= now;
            if (!h.last || (past && (!lastPast || e.start > h.last.start)) || (!past && !lastPast && e.start < h.last.start)) h.last = e;
        }
        return Object.values(byName);
    }
    readonly property var suggestions: {
        const typed = nameField.text.trim().toLowerCase();
        if (editing || typed === "") return [];
        const starts = h => h.title.toLowerCase().startsWith(typed) ? 0 : h.title.toLowerCase().split(/\s+/).some(w => w.startsWith(typed)) ? 1 : 2;
        return history.filter(h => starts(h) < 2 && !(h.title.toLowerCase() === typed && filledFrom.toLowerCase() === typed))
            .sort((a, b) => starts(a) - starts(b) || b.count - a.count || b.last.start - a.last.start)
            .slice(0, 4);
    }
    readonly property bool suggesting: suggestions.length > 0 && !suggestionsShut && nameField.activeFocus && listOpen === ""
    onSuggestionsChanged: suggestionIndex = 0
    function usualLine(h) { // "Usually Wed, 6 – 7:30 PM · Anytime Fitness"; once, "Wed 9 Dec, …"
        const e = h.last;
        const most = h.days.indexOf(Math.max(...h.days));
        const day = h.count > 1 && h.days[most] >= 2 ? Translation.tr("Usually %1").arg(Qt.locale().dayName(most, Locale.ShortFormat))
            : Qt.formatDate(new Date(e.first), "ddd d MMM");
        const when = e.allDay ? Translation.tr("all day") : rangeText(e.start, e.end);
        return [day + ", " + when, e.place ?? ""].filter(x => x !== "").join(" · ");
    }
    function rangeText(a, b) {
        const twelve = /AP/i.test(Config.options.time.format);
        if (!twelve) return `${Qt.formatTime(new Date(a), Config.options.time.format)} – ${Qt.formatTime(new Date(b), Config.options.time.format)}`;
        const hm = ms => { const d = new Date(ms); return d.getMinutes() ? `${d.getHours() % 12 || 12}:${String(d.getMinutes()).padStart(2, "0")}` : `${d.getHours() % 12 || 12}`; };
        const ap = ms => new Date(ms).getHours() < 12 ? "AM" : "PM";
        return ap(a) === ap(b) ? `${hm(a)} – ${hm(b)} ${ap(b)}` : `${hm(a)} ${ap(a)} – ${hm(b)} ${ap(b)}`;
    }
    function useSuggestion(h) {
        const e = h.last;
        filling = true;
        nameField.text = h.title;
        filling = false;
        filledFrom = h.title;
        suggestionsShut = true;
        allDay = e.allDay;
        spanDays = Math.round((e.last - e.first) / 86400000);
        if (!e.allDay) {
            startMinutes = minutesOf(e.start);
            endMinutes = minutesOf(e.end) || 1440;
        }
        placeField.text = e.place ?? "";
        if (CalendarService.writable.some(c => c.href === e.calendar)) calendar = e.calendar;
        alarms = alarmsOf(e);
        nameField.cursorPosition = nameField.text.length;
    }

    // ── A list open over the card: "remind", "repeat" or "calendar" ──
    property string listOpen: ""
    function openList(which, under) {
        if (listOpen === which) { listOpen = ""; return; }
        listOpen = which;
        listAnchor = under;
        placeList();
    }
    property Item listAnchor: null
    function placeList() { // Under what opened it, or over it when there's no room below
        if (!listAnchor || !list.item) return;
        const p = listAnchor.mapToItem(root, 0, listAnchor.height);
        list.x = Math.max(8, Math.min(p.x, root.width - list.width - 8));
        list.y = p.y + list.item.height + 6 > root.height - 8 ? Math.max(8, p.y - listAnchor.height - list.item.height - 6) : p.y + 6;
    }
    function back() {
        if (listOpen !== "") listOpen = "";
        else if (pickingLast) pickingLast = false;
        else root.done();
    }

    Keys.onEscapePressed: root.back()
    Component.onCompleted: {
        stripStart = weekOf(when);
        if (editing?.repeats) CalendarService.fetchRule(editing); // Its repeat, for Every repeat
        nameField.forceActiveFocus();
        suggestionsShut = source !== null; // A duplicate's name is already in: nothing to suggest until it's typed
    }

    Rectangle { // The window dimmed; a click on it cancels
        anchors.fill: parent
        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
        MouseArea {
            anchors.fill: parent
            onClicked: root.done()
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: 560
        height: Math.min(form.implicitHeight + 44, root.height - 32)
        radius: 24
        color: Appearance.colors.colLayer1
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent } // Clicks on the card stay on it
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 40; rightMargin: 40; topMargin: 1 }
            strength: 0.45
        }
        Flickable { // Scrolls only when the window is shorter than the card
            anchors { fill: parent; margins: 1 }
            clip: true
            contentHeight: form.implicitHeight + 42
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            onContentYChanged: root.listOpen = ""
            Column {
                id: form
                x: 21
                y: 21
                width: card.width - 44
                spacing: 12

                Item { // The title, the calendar by it
                    width: parent.width
                    height: 40
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            height: 40
                            radius: 20
                            color: Appearance.colors.colPrimary
                            EdgeLight {
                                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 8; rightMargin: 8; topMargin: 1 }
                                strength: 0.6
                            }
                            MaterialSymbol { anchors.centerIn: parent; text: root.editing ? "edit_calendar" : root.copyOf ? "content_copy" : "event"; iconSize: 21; fill: 1; color: Appearance.colors.colOnPrimary }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.editing ? Translation.tr("Edit event") : root.copyOf ? Translation.tr("Duplicate event") : Translation.tr("New event")
                            font.pixelSize: 20
                            font.weight: Font.Bold
                            color: Appearance.colors.colOnLayer0
                        }
                    }
                    RippleButton { // Its calendar: a list of them when there's a choice
                        id: calendarChip
                        readonly property bool choice: !root.editing && CalendarService.writable.length > 1
                        readonly property color colour: CalendarService.colourOf(root.calendar)
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        implicitHeight: 30
                        implicitWidth: calRow.implicitWidth + 22
                        buttonRadius: 15
                        padding: 0
                        colBackground: ColorUtils.transparentize(colour, root.listOpen === "calendar" ? 0.66 : 0.8)
                        colBackgroundHover: choice ? ColorUtils.transparentize(colour, 0.7) : colBackground
                        colRipple: choice ? ColorUtils.transparentize(colour, 0.6) : "transparent"
                        rippleEnabled: choice
                        pointingHandCursor: choice
                        onClicked: if (choice) root.openList("calendar", calendarChip)
                        Rectangle { anchors.fill: parent; radius: 15; color: "transparent"; border { width: 1; color: ColorUtils.transparentize(calendarChip.colour, 0.45) } }
                        contentItem: Item {
                            Row {
                                id: calRow
                                anchors.centerIn: parent
                                spacing: 6
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: calendarChip.colour }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: CalendarService.nameOf(root.calendar)
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer0
                                }
                                MaterialSymbol {
                                    visible: calendarChip.choice
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.listOpen === "calendar" ? "expand_less" : "expand_more"
                                    iconSize: 16
                                    color: Appearance.colors.colOnLayer0
                                }
                            }
                        }
                    }
                }

                TextField {
                    id: nameField
                    width: parent.width
                    height: 48
                    leftPadding: 18
                    rightPadding: 14
                    verticalAlignment: TextInput.AlignVCenter
                    placeholderText: Translation.tr("Name")
                    text: root.source?.title ?? ""
                    color: Appearance.colors.colOnLayer0
                    placeholderTextColor: Appearance.colors.colSubtextGlass
                    selectionColor: Appearance.colors.colSecondaryContainer
                    selectedTextColor: Appearance.colors.colOnSecondaryContainer
                    font.family: Appearance.font.family.main
                    font.pixelSize: Appearance.font.pixelSize.normal
                    renderType: Text.QtRendering
                    onAccepted: root.save()
                    onTextChanged: if (!root.filling) { root.suggestionsShut = false; root.filledFrom = ""; }
                    Keys.onEscapePressed: { if (root.suggesting) root.suggestionsShut = true; else root.back(); }
                    Keys.onTabPressed: event => { if (root.suggesting) root.useSuggestion(root.suggestions[root.suggestionIndex]); else event.accepted = false; }
                    Keys.onDownPressed: event => { if (root.suggesting) root.suggestionIndex = Math.min(root.suggestions.length - 1, root.suggestionIndex + 1); else event.accepted = false; }
                    Keys.onUpPressed: event => { if (root.suggesting) root.suggestionIndex = Math.max(0, root.suggestionIndex - 1); else event.accepted = false; }
                    Rectangle { // Filled in from a suggestion: said at its right end
                        visible: root.filledFrom !== "" && nameField.text === root.filledFrom
                        anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
                        width: filledRow.implicitWidth + 18
                        height: 30
                        radius: 15
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                        Row {
                            id: filledRow
                            anchors.centerIn: parent
                            spacing: 5
                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "history"; iconSize: 15; color: Appearance.colors.colPrimary }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Translation.tr("Filled in from your last one")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colPrimary
                            }
                        }
                    }
                    background: Rectangle {
                        radius: height / 2
                        color: Appearance.ink(nameField.activeFocus ? 0.09 : 0.06)
                        border { width: 1; color: nameField.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4) : Appearance.ink(0.1) }
                    }
                }

                Row { // One that repeats: this day, or every repeat
                    visible: root.repeats
                    spacing: 10
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "repeat"; iconSize: 18; color: Appearance.colors.colPrimary }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("It repeats. Change")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                    SegmentBar {
                        choices: [{ value: "one", label: Translation.tr("Just this one") }, { value: "all", label: Translation.tr("Every repeat") }]
                        value: root.scope
                        onPicked: v => root.scope = v
                    }
                }

                Well { // ── When ──
                    WellRow {
                        symbol: root.spanDays > 0 ? "date_range" : "calendar_month"
                        label: root.spanDays > 0 ? Translation.tr("Days") : Translation.tr("Day")
                        Value {
                            text: root.spanDays > 0 ? Translation.tr("%1 → %2").arg(Qt.formatDate(root.when, "ddd d")).arg(root.dayText(root.lastDay)) : root.dayText(root.when)
                            font.weight: Font.DemiBold
                        }
                        Value {
                            text: root.pickingLast ? Translation.tr("now its last day") : root.spanDays > 0 ? Translation.tr("%1 days").arg(root.spanDays + 1) : root.relative(root.when)
                            color: root.pickingLast ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                        }
                    }
                    DayStrip { x: 52; width: parent.width - 64 }
                    Hairline_ {}
                    WellRow {
                        symbol: "schedule"
                        label: Translation.tr("Time")
                        Rectangle { // Start | end, to type in (the ruler under them drags)
                            visible: !root.allDay
                            anchors.verticalCenter: parent.verticalCenter
                            width: 161
                            height: 32
                            radius: 16
                            color: Appearance.ink(startField.activeFocus || endField.activeFocus ? 0.09 : 0.06)
                            border {
                                width: 1
                                color: startField.bad || endField.bad ? Appearance.colors.colError
                                    : startField.activeFocus || endField.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4) : Appearance.ink(0.1)
                            }
                            TimeField {
                                id: startField
                                x: 0
                                next: endField
                                minutes: root.startMinutes
                                onPicked: m => root.setStart(m)
                            }
                            Rectangle { x: 80; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 16; color: Appearance.ink(0.14) }
                            TimeField {
                                id: endField
                                x: 81
                                minutes: root.endMinutes
                                onPicked: m => root.setEnd(m)
                            }
                        }
                        Value { visible: !root.allDay; text: root.lengthText(root.length); color: Appearance.colors.colSubtextGlass }
                        Rectangle { visible: !root.allDay; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 18; color: Appearance.ink(0.12) }
                        Value { text: Translation.tr("All day"); color: root.allDay ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass }
                        StyledSwitch {
                            anchors.verticalCenter: parent.verticalCenter
                            checked: root.allDay
                            enabled: !root.repeats // One that repeats stays as it is
                            onClicked: root.setAllDay(checked)
                        }
                    }
                    HourRuler { visible: !root.allDay; x: 52; width: parent.width - 66 }
                }

                Row { // ── Remind me | Repeats ──
                    spacing: 8
                    Tile {
                        id: remindTile
                        width: root.repeatShown ? (form.width - 8) / 2 : form.width
                        symbol: "notifications"
                        label: Translation.tr("Remind me")
                        value: root.alarms.length === 0 ? root.alarmText(-1) : root.alarms.length === 1 ? root.alarmText(root.alarms[0])
                            : Translation.tr("%1 + %2 more").arg(root.alarmText(root.alarms[0])).arg(root.alarms.length - 1)
                        note: root.alarms.length ? Translation.tr("at %1").arg(root.alarms.map(m => root.alarmWhen(m)).join(", ")) : Translation.tr("Click for the choices")
                        set: root.alarms.length > 0
                        stepping: root.alarms.length <= 1
                        open: root.listOpen === "remind"
                        onClicked: root.openList("remind", remindTile)
                        onStep: by => root.stepAlarm(by)
                    }
                    Tile {
                        id: repeatTile
                        visible: root.repeatShown
                        enabled: root.repeatEditable
                        stepping: root.repeatEditable
                        width: (form.width - 8) / 2
                        symbol: "repeat"
                        label: Translation.tr("Repeats")
                        value: !root.ruleReady ? Translation.tr("Checking") : !root.ruleSupported ? Translation.tr("Its own rules")
                            : root.repeat === "" ? Translation.tr("Doesn't repeat") : root.repeatName(root.repeatKind)
                        note: !root.ruleReady ? Translation.tr("Asking the server") : !root.ruleSupported ? Translation.tr("Change it in the app that made it") : root.repeatLine
                        set: root.ruleReady && root.repeat !== ""
                        open: root.listOpen === "repeat"
                        onClicked: root.openList("repeat", repeatTile)
                        onStep: by => {
                            const c = root.repeatChoices, i = c.indexOf(root.repeatKind);
                            root.pickRepeat(c[Math.max(0, Math.min(c.length - 1, i + by))]);
                        }
                    }
                }

                Well { // ── Birthday, Where, Notes ──
                    WellRow {
                        visible: root.birthdayShown
                        symbol: "cake"
                        label: Translation.tr("Birthday")
                        onClicked: bornField.forceActiveFocus()
                        StyledText {
                            visible: root.born > 0 && root.when.getFullYear() - root.born > 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("turns %1").arg(root.when.getFullYear() - root.born)
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colPrimary
                        }
                        TextField {
                            id: bornField
                            anchors.verticalCenter: parent.verticalCenter
                            width: text === "" ? 110 : 44 // Room for its hint, then for the year
                            padding: 0
                            horizontalAlignment: TextInput.AlignRight
                            placeholderText: Translation.tr("Year born")
                            text: root.born > 0 ? String(root.born) : ""
                            validator: IntValidator { bottom: 0; top: 9999 }
                            maximumLength: 4
                            color: Appearance.colors.colOnLayer0
                            placeholderTextColor: Appearance.colors.colSubtextGlass
                            selectionColor: Appearance.colors.colSecondaryContainer
                            selectedTextColor: Appearance.colors.colOnSecondaryContainer
                            font.family: Appearance.font.family.main
                            font.pixelSize: Appearance.font.pixelSize.small
                            renderType: Text.QtRendering
                            background: null
                            onTextEdited: {
                                const year = text.length === 4 ? parseInt(text) : 0;
                                root.born = year > 1800 && year <= root.when.getFullYear() ? year : 0;
                                if (root.born > 0 && root.repeat !== "YEARLY" && root.repeatEditable) root.pickRepeat("YEARLY");
                            }
                            onAccepted: root.save()
                            Keys.onEscapePressed: root.back()
                        }
                    }
                    Hairline_ { visible: root.birthdayShown }
                    WellRow {
                        symbol: "location_on"
                        label: Translation.tr("Where")
                        onClicked: placeField.forceActiveFocus()
                        TextField {
                            id: placeField
                            anchors.verticalCenter: parent.verticalCenter
                            width: 330
                            padding: 0
                            horizontalAlignment: TextInput.AlignRight
                            placeholderText: Translation.tr("Add a place")
                            text: root.source?.place ?? ""
                            color: Appearance.colors.colOnLayer0
                            placeholderTextColor: Appearance.colors.colSubtextGlass
                            selectionColor: Appearance.colors.colSecondaryContainer
                            selectedTextColor: Appearance.colors.colOnSecondaryContainer
                            font.family: Appearance.font.family.main
                            font.pixelSize: Appearance.font.pixelSize.small
                            renderType: Text.QtRendering
                            background: null
                            onAccepted: root.save()
                            Keys.onEscapePressed: root.back()
                        }
                    }
                    Hairline_ {}
                    WellRow {
                        symbol: "notes"
                        label: Translation.tr("Notes")
                        implicitHeight: Math.max(46, notesField.height + 20)
                        onClicked: notesField.forceActiveFocus()
                        TextArea { // Grows as it wraps; Enter is a new line here
                            id: notesField
                            anchors.verticalCenter: parent.verticalCenter
                            width: 330
                            padding: 0
                            wrapMode: TextEdit.Wrap
                            horizontalAlignment: TextEdit.AlignRight
                            placeholderText: Translation.tr("Add notes")
                            text: root.source?.notes ?? ""
                            color: Appearance.colors.colOnLayer0
                            placeholderTextColor: Appearance.colors.colSubtextGlass
                            selectionColor: Appearance.colors.colSecondaryContainer
                            selectedTextColor: Appearance.colors.colOnSecondaryContainer
                            font.family: Appearance.font.family.main
                            font.pixelSize: Appearance.font.pixelSize.small
                            renderType: Text.QtRendering
                            background: null
                            Keys.onEscapePressed: root.back()
                        }
                    }
                }

                StyledText {
                    width: parent.width
                    visible: root.error !== ""
                    wrapMode: Text.Wrap
                    text: root.error
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colError
                }

                Item {
                    width: parent.width
                    height: 38
                    Row { // What it clashes with
                        visible: root.clashText !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - buttons.width - 12
                        spacing: 6
                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "error"; iconSize: 17; color: Appearance.colors.colTertiary }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 24
                            elide: Text.ElideRight
                            text: root.clashText
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colTertiary
                        }
                    }
                    Row { // Cancel | Save, joined, Save in the accent
                        id: buttons
                        anchors.right: parent.right
                        spacing: 3
                        RippleButtonWithIcon {
                            buttonRadiusRight: 4
                            materialIcon: "close"
                            mainText: Translation.tr("Cancel")
                            onClicked: root.done()
                        }
                        LitButton {
                            joinedLeft: true
                            ready: root.valid && root.job === ""
                            symbol: "check"
                            label: root.job !== "" ? Translation.tr("Saving") : Translation.tr("Save")
                            onClicked: root.save()
                        }
                    }
                }
            }
        }
    }

    MouseArea { // Over the card while a list is open: a click beside it closes it
        anchors.fill: parent
        visible: root.listOpen !== ""
        onClicked: root.listOpen = ""
    }

    Popover { // Names made before, under the name as it's typed
        visible: root.suggesting
        readonly property point at: root.suggesting ? nameField.mapToItem(root, 0, nameField.height) : Qt.point(0, 0) // Worked out as it opens
        x: at.x
        y: at.y + 6
        z: 5
        width: nameField.width
        height: suggestionCol.implicitHeight + 12
        Column {
            id: suggestionCol
            x: 6
            y: 6
            width: parent.width - 12
            Repeater {
                model: root.suggesting ? root.suggestions : []
                RippleButton {
                    id: suggestionRow
                    required property var modelData
                    required property int index
                    readonly property bool chosen: index === root.suggestionIndex
                    width: suggestionCol.width
                    implicitHeight: 48
                    buttonRadius: 14
                    padding: 0
                    toggled: chosen
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.ink(0.1)
                    colBackgroundToggled: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                    colBackgroundToggledHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
                    colRipple: Appearance.ink(0.2)
                    onClicked: { root.useSuggestion(modelData); nameField.forceActiveFocus(); }
                    onHoveredChanged: if (hovered) root.suggestionIndex = index
                    contentItem: Item {
                        Rectangle {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 4
                            height: 26
                            radius: 2
                            color: suggestionRow.modelData.last.colour
                        }
                        Column {
                            x: 26
                            width: parent.width - x - (tabHint.visible ? tabHint.implicitWidth + 24 : 12)
                            anchors.verticalCenter: parent.verticalCenter
                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: suggestionRow.modelData.title
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: root.usualLine(suggestionRow.modelData)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                        StyledText {
                            id: tabHint
                            visible: suggestionRow.chosen
                            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            text: Translation.tr("Tab fills it in")
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colPrimary
                        }
                    }
                }
            }
        }
    }

    Loader { // The list a tile (or the calendar) drops: each choice with what it means, the chosen one checked
        id: list
        active: root.listOpen !== ""
        width: 290
        onLoaded: root.placeList()
        Connections {
            target: list.item
            function onHeightChanged() { root.placeList(); }
        }
        readonly property var rows: root.listOpen === "remind" ? root.alarmChoices.map(m => ({ value: m, label: root.alarmText(m), note: root.alarmWhen(m) }))
            : root.listOpen === "repeat" ? root.repeatChoices.map(k => ({ value: k, label: root.repeatName(k), note: k === "" ? "" : root.repeatMeaning(k, k === "DAILY" ? [] : root.skipDays) }))
            : root.listOpen === "calendar" ? CalendarService.writable.map(c => ({ value: c.href, label: c.name, note: "", colour: CalendarService.colourOf(c.href) }))
            : []
        function isChosen(v) {
            if (root.listOpen === "remind") return v < 0 ? root.alarms.length === 0 : root.alarms.includes(v);
            return v === (root.listOpen === "repeat" ? root.repeatKind : root.calendar);
        }
        function pick(v) {
            if (root.listOpen === "remind") root.toggleAlarm(v);
            else if (root.listOpen === "repeat") root.pickRepeat(v);
            else root.calendar = v;
            // Remind me stays open (several can be ticked), and Repeats (how many times, the days)
            if (root.listOpen === "calendar" || v === "" || v === -1) root.listOpen = "";
        }
        sourceComponent: Popover {
            width: list.width
            height: listCol.implicitHeight + 12
            Column {
                id: listCol
                x: 6
                y: 6
                width: parent.width - 12
                Repeater {
                    model: list.rows
                    RippleButton {
                        id: listRow
                        required property var modelData
                        readonly property bool chosen: list.isChosen(modelData.value)
                        width: listCol.width
                        implicitHeight: 36
                        buttonRadius: 12
                        padding: 0
                        toggled: chosen
                        colBackground: "transparent"
                        colBackgroundHover: Appearance.ink(0.1)
                        colBackgroundToggled: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                        colBackgroundToggledHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
                        colRipple: Appearance.ink(0.2)
                        onClicked: list.pick(modelData.value)
                        contentItem: Item {
                            Row {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                Rectangle { visible: !!listRow.modelData.colour; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: listRow.modelData.colour ?? "transparent" }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: listRow.modelData.label
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: listRow.chosen ? Font.DemiBold : Font.Normal
                                    color: Appearance.colors.colOnLayer0
                                }
                            }
                            Row {
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                spacing: 6
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: listRow.modelData.note
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtextGlass
                                }
                                MaterialSymbol {
                                    visible: listRow.chosen
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "check"
                                    iconSize: 16
                                    color: Appearance.colors.colPrimary
                                }
                            }
                        }
                    }
                }
                Column { // Repeats: a daily one's days, and how many times
                    visible: root.listOpen === "repeat" && root.repeat !== ""
                    width: parent.width
                    topPadding: 6
                    spacing: 8
                    Rectangle { x: 8; width: parent.width - 16; height: 1; color: Appearance.ink(0.08) }
                    Row {
                        x: 6
                        visible: root.repeat === "DAILY"
                        spacing: 4
                        Repeater {
                            model: 7
                            DayToggle {
                                required property int index
                                day: (root.weekStart + index) % 7
                            }
                        }
                    }
                    Item {
                        width: parent.width
                        height: 34
                        StyledText { x: 12; anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("How many times"); font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colSubtextGlass }
                        Rectangle { // − Forever / N times +
                            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                            width: timesRow.implicitWidth + 8
                            height: 32
                            radius: 16
                            color: Appearance.ink(0.06)
                            border { width: 1; color: Appearance.ink(0.1) }
                            Row {
                                id: timesRow
                                anchors.centerIn: parent
                                spacing: 2
                                StepButton { symbol: "remove"; onClicked: { if (root.times === 0) root.untilRaw = ""; else root.times = root.times <= 2 ? 0 : root.times - 1; } }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 64
                                    horizontalAlignment: Text.AlignHCenter
                                    text: root.times > 0 ? Translation.tr("%1 times").arg(root.times)
                                        : root.untilDay ? Translation.tr("To %1").arg(Qt.formatDate(root.untilDay, "d MMM")) : Translation.tr("Forever")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: Appearance.colors.colOnLayer0
                                }
                                StepButton { symbol: "add"; onClicked: { root.times = root.times === 0 ? 2 : root.times + 1; root.untilRaw = ""; } }
                            }
                        }
                    }
                }
            }
        }
    }

    // ───────── Pieces ─────────

    // Two weeks of days: the chosen lit, the days between tinted, today ringed, a dot under a day with events
    component DayStrip: Column {
        id: strip
        readonly property real cell: width / 7
        spacing: 2
        bottomPadding: 6
        Item {
            width: parent.width
            height: 28
            StyledText {
                x: 4
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    if (!root.stripStart) return "";
                    const a = root.stripStart, b = root.addDays(root.stripStart, 13);
                    return a.getMonth() === b.getMonth() ? Qt.formatDate(a, "MMMM yyyy") : `${Qt.formatDate(a, "MMM")} – ${Qt.formatDate(b, "MMM yyyy")}`;
                }
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colSubtextGlass
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                StepButton { symbol: "chevron_left"; onClicked: root.stripStart = root.addDays(root.stripStart, -14) }
                StepButton { symbol: "chevron_right"; onClicked: root.stripStart = root.addDays(root.stripStart, 14) }
            }
        }
        Row {
            Repeater {
                model: 7
                StyledText {
                    required property int index
                    width: strip.cell
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.locale().dayName((root.weekStart + index) % 7, Locale.ShortFormat)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
        Grid {
            columns: 7
            Repeater {
                model: root.stripStart ? 14 : 0
                RippleButton {
                    id: dayDisc
                    required property int index
                    readonly property var date: root.addDays(root.stripStart, index)
                    readonly property bool isFirst: CalendarService.sameDay(date, root.when)
                    readonly property bool isLast: root.spanDays > 0 && CalendarService.sameDay(date, root.lastDay)
                    readonly property bool chosen: isFirst || isLast
                    readonly property bool between: root.spanDays > 0 && date > root.when && date < root.lastDay
                    readonly property bool isToday: CalendarService.sameDay(date, root.today)
                    readonly property bool busy: (CalendarService.byDay[CalendarService.key(date)] ?? []).length > 0
                    readonly property bool past: date < root.today
                    implicitWidth: strip.cell
                    implicitHeight: 38
                    buttonRadius: 17
                    padding: 0
                    colBackground: "transparent"
                    colBackgroundHover: "transparent"
                    colRipple: "transparent"
                    rippleEnabled: false
                    onClicked: root.pickDay(date)
                    Rectangle { // The days between, a band
                        visible: dayDisc.between || dayDisc.chosen && root.spanDays > 0
                        anchors.verticalCenter: parent.verticalCenter
                        x: dayDisc.isFirst ? parent.width / 2 : 0
                        width: dayDisc.chosen ? parent.width / 2 : parent.width
                        height: 32
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                    }
                    Rectangle { // The day: lit when chosen, a glass disc under the pointer, today ringed
                        anchors.centerIn: parent
                        width: 34
                        height: 34
                        radius: 17
                        color: dayDisc.chosen ? (dayDisc.hovered ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
                            : dayDisc.hovered ? Appearance.ink(0.1) : "transparent"
                        border { width: dayDisc.isToday && !dayDisc.chosen ? 1.5 : 0; color: Appearance.colors.colOnLayer0 }
                    }
                    Rectangle { // A day with events: a dot
                        visible: dayDisc.busy
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                        width: 4
                        height: 4
                        radius: 2
                        color: dayDisc.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                    }
                    contentItem: StyledText {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: dayDisc.date.getDate()
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: dayDisc.chosen ? Font.Bold : Font.Normal
                        color: dayDisc.chosen ? Appearance.colors.colOnPrimary
                            : ColorUtils.transparentize(Appearance.colors.colOnLayer0, dayDisc.past ? 0.55 : 0)
                    }
                }
            }
        }
    }

    // The hours: its time as a block to drag, by its ends or the middle; 15 minutes a step (5 with Shift)
    component HourRuler: Item {
        id: ruler
        readonly property int endM: root.endMinutes > root.startMinutes ? root.endMinutes : 1440
        readonly property real fromH: Math.max(0, Math.min(6, Math.floor(root.startMinutes / 60) - 1))
        readonly property real toH: Math.min(24, Math.max(22, Math.ceil(endM / 60) + 1))
        function xOf(m) { return (m / 60 - fromH) / (toH - fromH) * width; }
        function mOf(x, fine) {
            const step = fine ? 5 : 15;
            return Math.round(((x / width) * (toH - fromH) + fromH) * 60 / step) * step;
        }
        function moveTo(s, len) { // Starts at s, keeping its length, inside the day
            s = Math.max(0, Math.min(1440 - len, s));
            root.startMinutes = s;
            root.endMinutes = s + len;
        }
        height: 62
        Rectangle { // The track: a click on it starts it there
            y: 10
            width: parent.width
            height: 24
            radius: 12
            color: Appearance.ink(0.06)
            border { width: 1; color: Appearance.ink(0.08) }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => ruler.moveTo(ruler.mOf(mouse.x, mouse.modifiers & Qt.ShiftModifier), root.length)
            }
        }
        Repeater { // A tick every two hours, named under it
            model: Math.floor((ruler.toH - ruler.fromH) / 2) + 1
            Item {
                required property int index
                readonly property real h: Math.ceil(ruler.fromH / 2) * 2 + index * 2
                visible: h <= ruler.toH
                x: ruler.xOf(h * 60)
                Rectangle { y: 38; width: 1; height: 4; color: Appearance.ink(0.2) }
                StyledText {
                    y: 44
                    x: -width / 2
                    text: Qt.formatTime(new Date(2000, 0, 1, parent.h % 24), /a/i.test(Config.options.time.format) ? "h ap" : "HH")
                    font.pixelSize: 10
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
        Rectangle { // It: the middle moves it
            id: block
            x: ruler.xOf(root.startMinutes)
            y: 10
            width: Math.max(6, ruler.xOf(ruler.endM) - x)
            height: 24
            radius: 12
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, blockDrag.pressed || startDrag.pressed || endDrag.pressed ? 0.3 : 0.45)
            border { width: 1.5; color: Appearance.colors.colPrimary }
            MouseArea {
                id: blockDrag
                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                preventStealing: true
                property int grab: 0
                property int len: 0
                onPressed: mouse => {
                    grab = ruler.mOf(mapToItem(ruler, mouse.x, 0).x, true) - root.startMinutes;
                    len = root.length;
                }
                onPositionChanged: mouse => ruler.moveTo(ruler.mOf(mapToItem(ruler, mouse.x, 0).x, mouse.modifiers & Qt.ShiftModifier) - grab, len)
            }
        }
        Handle {
            x: block.x - width / 2
            MouseArea {
                id: startDrag
                anchors { fill: parent; margins: -6 }
                cursorShape: Qt.SizeHorCursor
                preventStealing: true
                onPositionChanged: mouse => root.startMinutes = Math.max(0, Math.min(ruler.endM - 15, ruler.mOf(mapToItem(ruler, mouse.x, 0).x, mouse.modifiers & Qt.ShiftModifier)))
            }
        }
        Handle {
            x: block.x + block.width - width / 2
            MouseArea {
                id: endDrag
                anchors { fill: parent; margins: -6 }
                cursorShape: Qt.SizeHorCursor
                preventStealing: true
                onPositionChanged: mouse => root.endMinutes = Math.min(1440, Math.max(root.startMinutes + 15, ruler.mOf(mapToItem(ruler, mouse.x, 0).x, mouse.modifiers & Qt.ShiftModifier)))
            }
        }
    }
    component Handle: Rectangle { y: 5; width: 10; height: 34; radius: 5; color: Appearance.colors.colPrimary; border { width: 2; color: Appearance.colors.colLayer1 } }

    // Remind me, Repeats: lit when set; ‹ › step through the choices, a click drops them all
    component Tile: RippleButton {
        id: tile
        property string symbol
        property string label
        property string value
        property string note
        property bool set: false
        property bool open: false
        property bool stepping: true // ‹ › shown
        signal step(int by)
        implicitHeight: 96
        buttonRadius: 20
        padding: 0
        colBackground: set ? ColorUtils.transparentize(Appearance.colors.colPrimary, open ? 0.76 : 0.84) : open ? Appearance.ink(0.08) : ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
        colBackgroundHover: set ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78) : Appearance.ink(0.08)
        colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
        Rectangle {
            anchors.fill: parent
            radius: 20
            color: "transparent"
            border { width: 1; color: tile.set ? ColorUtils.transparentize(Appearance.colors.colPrimary, tile.open ? 0.2 : 0.45) : ColorUtils.transparentize(Appearance.colors.colInk, tile.open ? 0.8 : 0.9) }
        }
        EdgeLight {
            visible: tile.set
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 24; rightMargin: 24; topMargin: 1 }
            strength: 0.5
        }
        contentItem: Item {
            Row {
                x: 14
                y: 13
                spacing: 8
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: tile.symbol; iconSize: 17; fill: tile.set ? 1 : 0; color: tile.set ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass }
                StyledText { anchors.verticalCenter: parent.verticalCenter; text: tile.label; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colSubtextGlass }
            }
            StyledText {
                x: 14
                y: 40
                width: parent.width - 28
                elide: Text.ElideRight
                text: tile.value
                font.pixelSize: Appearance.font.pixelSize.larger
                font.weight: tile.set ? Font.Bold : Font.Normal
                color: tile.set ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass
            }
            StyledText {
                x: 14
                y: 68
                width: parent.width - 28
                elide: Text.ElideRight
                text: tile.note
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
            Rectangle { // ‹ › joined
                visible: tile.stepping
                anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 9 }
                width: arrows.implicitWidth + 4
                height: 30
                radius: 15
                color: Appearance.ink(0.07)
                border { width: 1; color: Appearance.ink(0.1) }
                Row {
                    id: arrows
                    anchors.centerIn: parent
                    StepButton { symbol: "chevron_left"; onClicked: tile.step(-1) }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 14; color: Appearance.ink(0.14) }
                    StepButton { symbol: "chevron_right"; onClicked: tile.step(1) }
                }
            }
        }
    }

    component Well: Rectangle { // A card of rows
        default property alias rows: wellRows.data
        width: parent.width
        height: wellRows.implicitHeight + 8
        radius: 20
        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }
        EdgeLight { anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 30; rightMargin: 30 } strength: 0.2 }
        Column {
            id: wellRows
            y: 4
            width: parent.width
        }
    }

    component Hairline_: Rectangle { x: 52; width: parent.width - 64; height: 1; color: Appearance.ink(0.07) }

    component WellRow: RippleButton { // A row: icon squircle, what it is, its value on the right
        id: wellRow
        property string symbol
        property string label
        default property alias value: valueRow.data
        x: 3
        width: parent.width - 6
        implicitHeight: 46
        padding: 0
        buttonRadius: 14
        colBackground: "transparent"
        colBackgroundHover: "transparent"
        colRipple: "transparent"
        rippleEnabled: false
        pointingHandCursor: false
        contentItem: Item {
            Rectangle {
                x: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30
                radius: 10
                color: Appearance.ink(0.08)
                MaterialSymbol { anchors.centerIn: parent; text: wellRow.symbol; iconSize: 17; color: Appearance.colors.colPrimary }
            }
            StyledText {
                x: 49
                anchors.verticalCenter: parent.verticalCenter
                text: wellRow.label
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer0
            }
            Row {
                id: valueRow
                anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
                spacing: 8
            }
        }
    }

    component Value: StyledText {
        anchors.verticalCenter: parent?.verticalCenter
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colOnLayer0
    }

    component Popover: Rectangle { // A piece over the card: a tile's list
        radius: 20
        color: Appearance.colors.colLayer2
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent } // Clicks on it stay on it
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 24; rightMargin: 24; topMargin: 1 }
            strength: 0.45
        }
    }

    component SegmentBar: Rectangle { // Choices in one glass piece, the chosen lit
        id: bar
        property var choices: [] // { value, label }
        property var value
        signal picked(var value)
        width: barRow.implicitWidth + 8
        height: 38
        radius: 19
        color: Appearance.ink(0.06)
        border { width: 1; color: Appearance.ink(0.1) }
        Row {
            id: barRow
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: bar.choices
                RippleButton {
                    id: segment
                    required property var modelData
                    readonly property bool chosen: bar.value === modelData.value
                    implicitHeight: 30
                    implicitWidth: segText.implicitWidth + 28
                    buttonRadius: 15
                    toggled: chosen
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.ink(0.1)
                    colBackgroundToggled: Appearance.colors.colPrimary
                    colBackgroundToggledHover: Appearance.colors.colPrimaryHover
                    colRipple: Appearance.ink(0.2)
                    colRippleToggled: Appearance.colors.colPrimaryActive
                    onClicked: bar.picked(modelData.value)
                    contentItem: StyledText {
                        id: segText
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: segment.modelData.label
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: segment.chosen ? Font.DemiBold : Font.Normal
                        color: segment.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                    }
                }
            }
        }
    }

    component DayToggle: RippleButton { // A weekday a daily repeat is on (lit) or left out. The day it starts on stays lit
        id: dayToggle
        property int day
        readonly property bool first: day === root.when.getDay()
        readonly property bool on: !root.skipped.includes(day)
        implicitWidth: 34
        implicitHeight: 34
        buttonRadius: 17
        padding: 0
        colBackground: on ? Appearance.colors.colPrimary : Appearance.ink(0.06)
        colBackgroundHover: first ? colBackground : on ? Appearance.colors.colPrimaryHover : Appearance.ink(0.12)
        colRipple: first ? colBackground : on ? Appearance.colors.colPrimaryActive : Appearance.ink(0.2)
        onClicked: if (!first) root.toggleDay(day)
        contentItem: StyledText {
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Qt.locale().dayName(dayToggle.day, Locale.ShortFormat).charAt(0)
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: dayToggle.on ? Font.DemiBold : Font.Normal
            color: dayToggle.on ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtextGlass
        }
        StyledToolTip {
            text: dayToggle.first ? Translation.tr("It starts on a %1").arg(Qt.locale().dayName(dayToggle.day, Locale.LongFormat))
                : Qt.locale().dayName(dayToggle.day, Locale.LongFormat)
        }
    }

    component TimeField: TextField { // A half of the time capsule: follows the ruler, or typed over
        property int minutes
        property TextField next: null // Enter goes on to it (the start to the end), its time ready to type over
        signal picked(int minutes)
        readonly property bool bad: root.parseTime(text) < 0
        width: 80
        height: 32
        padding: 0
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        text: root.timeText(minutes)
        onMinutesChanged: if (!activeFocus) text = root.timeText(minutes)
        color: bad ? Appearance.colors.colError : Appearance.colors.colOnLayer0
        selectionColor: Appearance.colors.colSecondaryContainer
        selectedTextColor: Appearance.colors.colOnSecondaryContainer
        font.family: Appearance.font.family.main
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.DemiBold
        renderType: Text.QtRendering
        background: null
        onActiveFocusChanged: if (activeFocus) selectAll()
        onEditingFinished: { // "9pm" → 9:00 PM; one that isn't a time goes back to what it was
            const m = root.parseTime(text);
            if (m >= 0) picked(m);
            text = root.timeText(minutes);
        }
        // Enter finishes the time, never saves: a time typed and entered doesn't close the card
        onAccepted: {
            if (next) next.forceActiveFocus();
            else root.forceActiveFocus();
        }
        Keys.onEscapePressed: root.back()
    }

    component StepButton: RippleButton { // ‹ › and − +
        id: step
        property string symbol
        anchors.verticalCenter: parent?.verticalCenter
        implicitWidth: 28
        implicitHeight: 28
        buttonRadius: 14
        colBackground: "transparent"
        colBackgroundHover: Appearance.ink(0.12)
        colRipple: Appearance.ink(0.2)
        padding: 0
        contentItem: Item {
            id: stepBox
            TextMetrics { id: ink; font: glyph.font; text: glyph.text }
            MaterialSymbol {
                id: glyph
                x: Math.round((stepBox.width - ink.tightBoundingRect.width) / 2 - ink.tightBoundingRect.x)
                anchors.verticalCenter: parent.verticalCenter
                text: step.symbol
                iconSize: 20
                color: Appearance.colors.colOnLayer0
            }
        }
    }
}
