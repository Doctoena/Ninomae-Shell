import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell

/**
 * Beside the month (R1): the chosen day as a lit card on top (a date tile, its name, how far off and how many, + to add
 * one that day) with its events in it, then what comes after it: six weeks, grouped (This week, Next week, Later in
 * December, January), each group a well with its dates on the right, a day a date column (clicked, shown in the
 * month) beside its events as one-line rows, hairlines between days. Searching (`query`): what was found a year
 * either side, a well a month, in their place. A row: its calendar's colour, its name (and where), when on the right. Today's over dimmed. The next
 * event lit, its time under its name and how long until on the right. An event clicked opens to its dates, how long,
 * where, its calendar and notes, with Edit | Delete (Delete twice: once to arm it, then for one that repeats Just
 * this one | Every repeat) where you can change it. One not on the server yet says it's waiting, its colour bar
 * hollow. Your calendars at the foot as one capsule (their colours, how many show), opening a list upward: each with
 * how many events it has that month and a switch to show or hide it. Before a server is set, Connect your calendar; when it
 * can't be reached, why.
 */
Item {
    id: root
    property var day
    property var today
    property real now
    property var events: []
    property var nextEvent: null
    property string untilText: ""
    property string query: "" // Searching: what was found (CalendarService.found) in place of the day and what's after it
    property string opened: "" // The event that's open (keyOf), one at a time
    signal addClicked()
    signal dayPicked(var day)
    signal editClicked(var event)
    signal duplicateClicked(var event)

    function time(ms) { return Qt.formatTime(new Date(ms), Config.options.time.format); } // As the bar's clock
    // When the chosen day's timed events are over, if that's before the evening: "free after 3 PM" ("free now" today
    // once they're done). Nothing for days gone by, free days, or days busy into the night
    readonly property string freeAfter: {
        if (dayStart < todayStart) return "";
        const timed = events.filter(e => !e.allDay);
        if (timed.length === 0) return "";
        const end = Math.max(...timed.map(e => e.end));
        if (end > dayStart + 22 * 3600000) return "";
        if (end <= now) return Translation.tr("free now");
        const d = new Date(end);
        return Translation.tr("free after %1").arg(twelve ? `${hm(end)} ${d.getHours() < 12 ? "AM" : "PM"}` : time(end));
    }
    // From and to, short: "7 – 9 PM", "11:30 AM – 1 PM"; a 24 hour clock as it is
    readonly property bool twelve: /AP/i.test(Config.options.time.format)
    function hm(ms) { const d = new Date(ms); return d.getMinutes() ? `${d.getHours() % 12 || 12}:${String(d.getMinutes()).padStart(2, "0")}` : `${d.getHours() % 12 || 12}`; }
    function ap(ms) { return new Date(ms).getHours() < 12 ? "AM" : "PM"; }
    function range(s, e) {
        if (!twelve) return `${time(s)} – ${time(e)}`;
        return ap(s) === ap(e) ? `${hm(s)} – ${hm(e)} ${ap(e)}` : `${hm(s)} ${ap(s)} – ${hm(e)} ${ap(e)}`;
    }
    readonly property real dayStart: day.getTime()
    readonly property real todayStart: today.getTime()
    function keyOf(e) { return e ? `${e.calendar}|${e.uid}|${e.start}` : ""; }
    property string armed: "" // The event whose Delete was clicked once (keyOf): a second click deletes it
    property string moving: "" // The event whose Move is open (keyOf): two weeks of days to pick its new one
    onOpenedChanged: { armed = ""; moving = ""; }
    function moveTo(e, day) { // To that day, its times and length kept (one that repeats: that day only)
        const n = Math.round((day - new Date(e.first)) / 86400000);
        moving = "";
        if (n === 0) return;
        const shift = v => { const d = new Date(v); d.setDate(d.getDate() + n); return d; };
        const times = e.allDay ? { start: CalendarService.key(shift(CalendarService.dateOf(e.start))), end: CalendarService.key(shift(CalendarService.dateOf(e.end))) }
            : { start: shift(e.start).getTime(), end: shift(e.end).getTime() };
        opened = "";
        CalendarService.edit(e, Object.assign({ title: e.title, place: e.place ?? "", allDay: e.allDay }, times), "one");
    }
    Timer { interval: 4000; running: root.armed !== ""; onTriggered: root.armed = "" }
    function same(a, b) { return a !== null && b !== null && keyOf(a) === keyOf(b); }
    function daysFromToday(ms) { return Math.round((ms - todayStart) / 86400000); }
    function relative(ms) { // "Today", "Tomorrow", "in 3 days", "Yesterday", "4 days ago"
        const n = daysFromToday(ms);
        return n === 0 ? Translation.tr("Today") : n === 1 ? Translation.tr("Tomorrow") : n === -1 ? Translation.tr("Yesterday")
            : n > 1 ? Translation.tr("in %1 days").arg(n) : Translation.tr("%1 days ago").arg(-n);
    }
    function span(e) { // Its dates and times in full, and how long
        const first = new Date(e.first), last = new Date(e.last);
        if (e.allDay) {
            const days = Math.round((e.last - e.first) / 86400000) + 1;
            return days === 1 ? Translation.tr("%1, all day").arg(Qt.formatDate(first, "dddd d MMMM"))
                : Translation.tr("%1 to %2 · %3 days").arg(Qt.formatDate(first, "ddd d")).arg(Qt.formatDate(last, "ddd d MMMM")).arg(days);
        }
        const minutes = Math.round((e.end - e.start) / 60000);
        const length = minutes < 60 ? Translation.tr("%1 min").arg(minutes)
            : minutes % 60 === 0 ? Translation.tr("%1 h").arg(minutes / 60) : Translation.tr("%1 h %2 min").arg(Math.floor(minutes / 60)).arg(minutes % 60);
        return e.first === e.last ? `${Qt.formatDate(first, "dddd d MMMM")}, ${time(e.start)} – ${time(e.end)} · ${length}`
            : `${Qt.formatDate(first, "ddd d")} ${time(e.start)} – ${Qt.formatDate(last, "ddd d MMMM")} ${time(e.end)} · ${length}`;
    }

    // Not set up, or nothing yet from a server that can't be reached: a disc, a line, what to do
    readonly property bool needsSetup: !CalendarService.setUp
    readonly property bool failed: CalendarService.setUp && !CalendarService.loadedOnce && CalendarService.error !== ""

    // After the chosen day: six weeks, the days with something starting on them (24 events at most), grouped by week:
    // This week, Next week, Later in (its month), then the months after. Each group says the dates it runs over
    readonly property var sections: {
        CalendarService.byDay;
        const ws = Config.options.calendar.weekStart;
        const weekOf = d => new Date(d.getFullYear(), d.getMonth(), d.getDate() - (d.getDay() - ws + 7) % 7).getTime();
        const out = [];
        let count = 0;
        for (let n = 1; n <= 42 && count < 24; n++) {
            const d = new Date(day.getFullYear(), day.getMonth(), day.getDate() + n);
            const starting = CalendarService.eventsOn(d).filter(e => e.first === d.getTime()).slice(0, 24 - count);
            if (starting.length === 0) continue;
            const w = Math.round((weekOf(d) - weekOf(day)) / (7 * 86400000));
            const name = w === 0 ? Translation.tr("This week") : w === 1 ? Translation.tr("Next week")
                : d.getMonth() === day.getMonth() ? Translation.tr("Later in %1").arg(Qt.formatDate(d, "MMMM"))
                : Qt.formatDate(d, d.getFullYear() === day.getFullYear() ? "MMMM" : "MMMM yyyy");
            if (out.length === 0 || out[out.length - 1].name !== name) out.push({ name: name, days: [] });
            out[out.length - 1].days.push({ day: d, events: starting });
            count += starting.length;
        }
        for (const sec of out) { // "Fri 18 Dec", "21 – 31 Dec", "28 Dec – 3 Jan"
            const f = sec.days[0].day, l = sec.days[sec.days.length - 1].day;
            sec.span = f.getTime() === l.getTime() ? Qt.formatDate(f, "ddd d MMM")
                : `${f.getDate()}${f.getMonth() !== l.getMonth() ? " " + Qt.formatDate(f, "MMM") : ""} – ${l.getDate()} ${Qt.formatDate(l, "MMM")}`;
        }
        return out;
    }

    // What was found, as the weeks are shown: a well a month, a day a date column
    readonly property var foundSections: {
        const out = [];
        for (const e of CalendarService.found) {
            const d = new Date(e.first), name = Qt.formatDate(d, d.getFullYear() === today.getFullYear() ? "MMMM" : "MMMM yyyy");
            if (out.length === 0 || out[out.length - 1].name !== name) out.push({ name: name, days: [], count: 0 });
            const sec = out[out.length - 1], last = sec.days[sec.days.length - 1];
            if (last && last.day.getTime() === e.first) last.events.push(e);
            else sec.days.push({ day: d, events: [e] });
            sec.count++;
        }
        for (const sec of out) sec.span = sec.count === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(sec.count);
        return out;
    }

    StyledFlickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: calendarsButton.top; margins: 8 }
        visible: !root.needsSetup && !root.failed
        contentHeight: list.implicitHeight + 8
        clip: true
        Column {
            id: list
            width: flick.width
            spacing: 2

            Item { // Searching: what for, and how it went
                visible: root.query !== ""
                width: list.width
                height: 52
                Column {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    StyledText {
                        text: Translation.tr("“%1”").arg(root.query)
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        text: CalendarService.searching ? Translation.tr("Looking a year either side")
                            : CalendarService.searchError !== "" ? CalendarService.searchError
                            : CalendarService.found.length === 0 ? Translation.tr("Nothing found a year either side")
                            : CalendarService.found.length === 1 ? Translation.tr("1 event, a year either side")
                            : Translation.tr("%1 events, a year either side").arg(CalendarService.found.length)
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: CalendarService.searchError !== "" ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                    }
                }
            }
            Rectangle { // The chosen day: a lit card, its events in it
                visible: root.query === ""
                width: list.width
                height: dayCard.implicitHeight + 24
                radius: 20
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86)
                border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55) }
                EdgeLight {
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 30; rightMargin: 30; topMargin: 1 }
                    strength: 0.5
                }
                Column {
                    id: dayCard
                    x: 8
                    y: 12
                    width: parent.width - 16
                    spacing: 6
                    Item { // Its date tile, its name, how far off and how many; + to add one that day
                        width: parent.width
                        height: 56
                        Rectangle {
                            x: 6
                            width: 56
                            height: 56
                            radius: 18
                            color: Appearance.colors.colPrimary
                            Column {
                                anchors.centerIn: parent
                                spacing: -3
                                StyledText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Qt.formatDate(root.day, "MMM").toUpperCase()
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: Appearance.colors.colOnPrimary
                                }
                                StyledText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.day.getDate()
                                    font.pixelSize: 24
                                    font.weight: Font.Bold
                                    color: Appearance.colors.colOnPrimary
                                }
                            }
                        }
                        Column {
                            x: 76
                            width: parent.width - x - 50
                            anchors.verticalCenter: parent.verticalCenter
                            Row { // Its name, and its forecast beside it
                                width: parent.width
                                spacing: 10
                                StyledText {
                                    id: dayTitle
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, parent.width - (dayForecast.visible ? dayForecast.width + 10 : 0))
                                    elide: Text.ElideRight
                                    text: Qt.formatDate(root.day, root.day.getFullYear() === root.today.getFullYear() ? "dddd" : "dddd yyyy")
                                    font.pixelSize: 20
                                    font.weight: Font.Bold
                                    color: Appearance.colors.colOnLayer0
                                }
                                Rectangle {
                                    id: dayForecast
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: dayWeather.forecast !== null
                                    width: dayWeather.width + 16
                                    height: 24
                                    radius: 12
                                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                                    DayWeather { id: dayWeather; anchors.centerIn: parent; day: root.day; withLow: true }
                                }
                            }
                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                // When it frees up, else how many (the list under it counts them anyway)
                                text: root.relative(root.dayStart) + " · " + (root.freeAfter !== "" ? root.freeAfter
                                    : root.events.length === 0 ? Translation.tr("nothing planned")
                                    : root.events.length === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(root.events.length))
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                        RippleButton {
                            visible: CalendarService.writable.length > 0
                            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: 18
                            padding: 0
                            colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78)
                            colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.66)
                            colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55)
                            onClicked: root.addClicked()
                            StyledToolTip { text: Translation.tr("Add an event on this day") }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: "add"
                                iconSize: 20
                                color: Appearance.colors.colPrimary
                            }
                        }
                    }
                    Repeater {
                        model: root.events
                        EventRow {
                            required property var modelData
                            event: modelData
                        }
                    }
                    StyledText { // Nothing that day
                        visible: root.events.length === 0
                        leftPadding: 8
                        bottomPadding: 2
                        text: root.dayStart < root.todayStart ? Translation.tr("Nothing on this day") : Translation.tr("A free day so far")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtextGlass
                    }
                }
            }

            Repeater { // What comes after: a well a week (or a month). Searching, a well a month of what was found
                model: root.query !== "" ? (CalendarService.searching ? [] : root.foundSections) : root.sections
                Column {
                    id: section
                    required property var modelData
                    width: list.width
                    topPadding: 10
                    spacing: 6
                    Item {
                        width: parent.width
                        height: 14
                        StyledText {
                            x: 8
                            text: section.modelData.name.toUpperCase()
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1.2
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            anchors { right: parent.right; rightMargin: 8 }
                            text: section.modelData.span
                            font.pixelSize: 10
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                    Rectangle {
                        width: parent.width
                        height: sectionDays.implicitHeight + 8
                        radius: 16
                        color: Appearance.ink(0.04)
                        border { width: 1; color: Appearance.ink(0.08) }
                        Column {
                            id: sectionDays
                            y: 4
                            width: parent.width
                            Repeater {
                                model: section.modelData.days
                                Column {
                                    id: comingDay
                                    required property var modelData
                                    required property int index
                                    width: parent.width
                                    Rectangle { // Between days
                                        visible: comingDay.index > 0
                                        x: 54
                                        width: parent.width - 66
                                        height: 1
                                        color: Appearance.ink(0.07)
                                    }
                                    Row { // A date column (clicked, shown in the month), its events beside it
                                        width: parent.width
                                        MouseArea {
                                            id: dateColumn
                                            width: 50
                                            height: dateText.implicitHeight + 12
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.dayPicked(comingDay.modelData.day)
                                            Column {
                                                id: dateText
                                                y: 6
                                                width: parent.width
                                                StyledText {
                                                    width: parent.width
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: Qt.formatDate(comingDay.modelData.day, "ddd").toUpperCase()
                                                    font.pixelSize: 9
                                                    font.weight: Font.DemiBold
                                                    color: dateColumn.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                                                }
                                                StyledText {
                                                    width: parent.width
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: comingDay.modelData.day.getDate()
                                                    font.pixelSize: 17
                                                    font.weight: Font.Bold
                                                    color: dateColumn.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                                                }
                                            }
                                        }
                                        Column {
                                            width: parent.width - 54
                                            topPadding: 2
                                            bottomPadding: 2
                                            Repeater {
                                                model: comingDay.modelData.events
                                                EventRow {
                                                    required property var modelData
                                                    event: modelData
                                                    rowDay: comingDay.modelData.day.getTime()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Your calendars: how many events each has in the chosen day's month (hidden ones too), for the list
    property bool calendarsOpen: false
    readonly property var monthCounts: {
        const counts = {}, y = day.getFullYear(), m = day.getMonth();
        if (!calendarsOpen) return counts; // Only while the list shows them
        for (const e of CalendarService.events) {
            const first = e.allDay ? CalendarService.dateOf(e.start) : new Date(e.start);
            if (first.getFullYear() === y && first.getMonth() === m) counts[e.calendar] = (counts[e.calendar] ?? 0) + 1;
        }
        return counts;
    }
    readonly property var shownCalendars: CalendarService.calendars.filter(c => !CalendarService.hidden.includes(c.href))

    MouseArea { // While the list's open: a click beside it closes it
        anchors.fill: parent
        visible: root.calendarsOpen
        onClicked: root.calendarsOpen = false
    }

    Rectangle { // The list, over the agenda: each calendar's colour, name, events that month and its switch
        visible: root.calendarsOpen
        anchors { left: parent.left; right: parent.right; bottom: calendarsButton.top; margins: 8; bottomMargin: 6 }
        height: calendarRows.implicitHeight + 12
        radius: 18
        color: Appearance.colors.colLayer2
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent } // Clicks on it stay on it
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 24; rightMargin: 24; topMargin: 1 }
            strength: 0.45
        }
        Column {
            id: calendarRows
            x: 6
            y: 6
            width: parent.width - 12
            Repeater {
                model: CalendarService.calendars
                RippleButton {
                    id: calendarRow
                    required property var modelData
                    required property int index
                    readonly property bool off: CalendarService.hidden.includes(modelData.href)
                    readonly property color colour: CalendarService.colourOf(modelData.href)
                    readonly property int count: root.monthCounts[modelData.href] ?? 0
                    width: calendarRows.width
                    implicitHeight: 42
                    buttonRadius: 12
                    padding: 0
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.ink(0.07)
                    colRipple: Appearance.ink(0.15)
                    onClicked: CalendarService.setShown(modelData.href, off)
                    Rectangle { // Between them
                        visible: calendarRow.index > 0
                        x: 40
                        width: parent.width - 52
                        height: 1
                        color: Appearance.ink(0.07)
                    }
                    contentItem: Item {
                        Rectangle { // Its colour: filled when shown
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            radius: 8
                            color: calendarRow.off ? "transparent" : calendarRow.colour
                            border { width: 2; color: calendarRow.colour }
                        }
                        StyledText {
                            x: 40
                            width: parent.width - x - countText.implicitWidth - toggle.width - 28
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: calendarRow.modelData.name + (calendarRow.modelData.readOnly ? " · " + Translation.tr("read only") : "")
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: calendarRow.off ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            id: countText
                            anchors { right: toggle.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: Translation.tr("%1 in %2").arg(calendarRow.count).arg(Qt.formatDate(root.day, "MMMM"))
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtextGlass
                        }
                        StyledSwitch {
                            id: toggle
                            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                            scale: 0.8
                            checked: !calendarRow.off
                            onClicked: CalendarService.setShown(calendarRow.modelData.href, checked)
                        }
                    }
                }
            }
        }
    }

    RippleButton { // Your calendars, in one capsule: the shown ones' colours, how many show; opens the list
        id: calendarsButton
        // As wide as the wells above it, lined up with them: the colours and words on the left, the arrow at the far end
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8; bottomMargin: 10 }
        visible: !root.needsSetup && CalendarService.calendars.length > 0
        height: visible ? 38 : 0
        implicitHeight: 38
        buttonRadius: 19
        colBackground: root.calendarsOpen ? Appearance.ink(0.12) : Appearance.ink(0.07)
        colBackgroundHover: Appearance.ink(0.11)
        colRipple: Appearance.ink(0.18)
        onClicked: root.calendarsOpen = !root.calendarsOpen
        Rectangle {
            anchors.fill: parent
            radius: 19
            color: "transparent"
            border { width: 1; color: root.calendarsOpen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.3) : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6) }
        }
        contentItem: Item {
            Row {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Row { // The shown ones' colours, overlapping
                    visible: root.shownCalendars.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: -5
                    Repeater {
                        model: root.shownCalendars
                        Rectangle {
                            required property var modelData
                            width: 18
                            height: 18
                            radius: 9
                            color: CalendarService.colourOf(modelData.href)
                            border { width: 2; color: Appearance.colors.colLayer1 }
                        }
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property int all: CalendarService.calendars.length
                    text: all === 1 ? CalendarService.calendars[0].name
                        : root.shownCalendars.length === all ? (all === 2 ? Translation.tr("Both calendars") : Translation.tr("All %1 calendars").arg(all))
                        : Translation.tr("%1 of %2 calendars").arg(root.shownCalendars.length).arg(all)
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
            }
            MaterialSymbol {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                text: root.calendarsOpen ? "expand_more" : "expand_less"
                iconSize: 18
                color: Appearance.colors.colSubtextGlass
            }
        }
    }

    Column { // Connect your calendar / Can't reach it
        anchors.centerIn: parent
        width: parent.width - 60
        visible: root.needsSetup || root.failed
        spacing: 12
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 64
            height: 64
            radius: 32
            color: root.failed ? Appearance.ink(0.1) : Appearance.colors.colPrimary
            EdgeLight {
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 12; topMargin: 1 }
                strength: 0.6
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.failed ? "cloud_off" : "cloud_sync"
                iconSize: 32
                fill: 1
                color: root.failed ? Appearance.colors.colOnLayer0 : Appearance.colors.colOnPrimary
            }
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.needsSetup ? Translation.tr("Connect your calendar") : Translation.tr("Couldn't get your calendars")
            font.pixelSize: Appearance.font.pixelSize.huge
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.needsSetup ? Translation.tr("Add your CalDAV server in Settings. Radicale, Nextcloud, iCloud or any other, with its address, your username and password.")
                : CalendarService.error
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtextGlass
        }
        Item { width: 1; height: 2 }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            RippleButtonWithIcon {
                visible: root.failed
                materialIcon: "refresh"
                mainText: Translation.tr("Try again")
                onClicked: CalendarService.sync()
            }
            LitButton {
                symbol: "settings"
                label: Translation.tr("Open Settings")
                onClicked: {
                    Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh"), "Calendar"]);
                    GlobalStates.calendarOpen = false;
                }
            }
        }
    }

    component EventRow: MouseArea { // One line; clicked, it opens to its details (and closes again)
        id: row
        property var event
        property real rowDay: root.dayStart // The day it's listed under (midnight, ms)
        readonly property real rowDayEnd: { const d = new Date(rowDay); d.setDate(d.getDate() + 1); return d.getTime(); }
        readonly property bool startsHere: event.allDay || event.start >= rowDay
        readonly property bool endsHere: event.allDay || event.end <= rowDayEnd
        readonly property bool over: !event.allDay && event.end <= root.now && rowDay === root.todayStart
        readonly property bool next: root.same(event, root.nextEvent)
        readonly property bool open: root.opened === root.keyOf(event)
        // When, on the right: all day (or how many days), from – to, or until / from when it runs over another day
        readonly property string when: {
            if (event.allDay) {
                const days = Math.round((event.last - event.first) / 86400000) + 1;
                return days > 1 ? Translation.tr("%1 days").arg(days) : Translation.tr("All day");
            }
            if (!startsHere && !endsHere) return Translation.tr("All day");
            if (!startsHere) return Translation.tr("Until %1").arg(root.time(event.end));
            if (!endsHere) return Translation.tr("From %1").arg(root.time(event.start));
            return root.range(event.start, event.end);
        }
        // Under its name: waiting, its calendar (with more than one), where; the next one, when too
        readonly property string sub: [event.waiting ? Translation.tr("Waiting to send") : "", next ? when : "",
            CalendarService.calendars.length > 1 ? CalendarService.nameOf(event.calendar) : "", event.place ?? ""].filter(s => s).join(" · ")
        width: parent.width
        height: head.height + (open ? details.implicitHeight + 10 : 0)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.opened = open ? "" : root.keyOf(event)
        opacity: over && !open ? 0.45 : 1

        Rectangle { // Lit when it's next; a soft card when open or under the pointer
            anchors.fill: parent
            radius: 14
            visible: row.next || row.open || row.containsMouse
            color: row.next ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                : Appearance.ink(row.open ? 0.07 : 0.05)
            border { width: row.next || row.open ? 1 : 0; color: row.next ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55) : Appearance.ink(0.08) }
        }
        Item {
            id: head
            width: parent.width
            height: row.sub !== "" ? 48 : 34
            Rectangle { // Its calendar's colour; hollow while it waits to be sent
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                height: row.sub !== "" ? 30 : 18
                radius: 2
                color: row.event.waiting ? "transparent" : row.event.colour
                border { width: row.event.waiting ? 1 : 0; color: row.event.colour }
            }
            Column {
                x: 24
                width: parent.width - x - 10 - (row.next ? chip.width : whenText.implicitWidth) - 10
                anchors.verticalCenter: parent.verticalCenter
                StyledText {
                    width: Math.min(implicitWidth, parent.width)
                    elide: Text.ElideRight
                    text: row.event.title
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: row.next ? Font.DemiBold : Font.Normal
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    width: parent.width
                    visible: row.sub !== ""
                    elide: Text.ElideRight
                    text: row.sub
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
            }
            StyledText { // When
                id: whenText
                visible: !row.next
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: row.when
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtextGlass
            }
            Rectangle { // The next one: how long until it starts, or that it's on now
                id: chip
                visible: row.next
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                width: chipText.implicitWidth + 16
                height: 22
                radius: 11
                color: Appearance.colors.colPrimary
                StyledText {
                    id: chipText
                    anchors.centerIn: parent
                    text: root.untilText
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnPrimary
                }
            }
        }
        Column { // Open: when in full and how long, where, its calendar, its notes; Show in month for a day not shown
            id: details
            visible: row.open
            x: 24
            y: head.height - 2
            width: parent.width - x - 14
            spacing: 6
            Detail { symbol: "schedule"; text: root.span(row.event) }
            Detail { symbol: "location_on"; text: row.event.place ?? "" }
            Detail { symbol: "calendar_today"; text: CalendarService.nameOf(row.event.calendar) + (CalendarService.calendars.find(c => c.href === row.event.calendar)?.readOnly ? " · " + Translation.tr("read only") : "") }
            Detail { symbol: "notes"; text: row.event.notes ?? ""; maxLines: 6 }
            Item { width: 1; height: 2 }
            Flow { // Join (a meeting link), lit; Edit | Move | Delete, joined; Duplicate, Count down and Show in month on their own
                width: parent.width
                spacing: 8
                LitButton {
                    readonly property string link: CalendarService.meetingLink(row.event)
                    visible: link !== ""
                    implicitHeight: 32 // As the capsules beside it
                    symbol: "videocam"
                    label: Translation.tr("Join")
                    onClicked: Qt.openUrlExternally(link)
                }
                Row {
                    visible: CalendarService.calendars.some(c => c.href === row.event.calendar && !c.readOnly)
                    spacing: 3
                    ActionButton {
                        visible: !deleteButton.both // Delete's two choices on their own
                        buttonRadiusRight: 4
                        symbol: "edit"
                        label: Translation.tr("Edit")
                        onClicked: root.editClicked(row.event)
                    }
                    ActionButton {
                        visible: !deleteButton.both
                        buttonRadiusLeft: 4
                        buttonRadiusRight: 4
                        active: root.moving === root.keyOf(row.event)
                        symbol: "event_upcoming"
                        label: Translation.tr("Move")
                        onClicked: root.moving = active ? "" : root.keyOf(row.event)
                    }
                    ActionButton { // Delete; clicked, armed: Delete it, or for one that repeats Just this one | Every repeat
                        id: deleteButton
                        readonly property bool sure: root.armed === root.keyOf(row.event)
                        readonly property bool both: sure && (row.event.repeats ?? false)
                        buttonRadiusLeft: both ? -1 : 4
                        buttonRadiusRight: both ? 4 : -1
                        danger: sure
                        symbol: "delete"
                        label: !sure ? Translation.tr("Delete") : both ? Translation.tr("Just this one") : Translation.tr("Delete it")
                        onClicked: {
                            if (!sure) { root.armed = root.keyOf(row.event); return; }
                            root.armed = "";
                            root.opened = "";
                            CalendarService.remove(row.event, "one");
                        }
                    }
                    ActionButton {
                        visible: deleteButton.both
                        buttonRadiusLeft: 4
                        danger: true
                        symbol: "event_repeat"
                        label: Translation.tr("Every repeat")
                        onClicked: {
                            root.armed = "";
                            root.opened = "";
                            CalendarService.remove(row.event, "all");
                        }
                    }
                }
                ActionButton {
                    visible: CalendarService.writable.length > 0
                    symbol: "content_copy"
                    label: Translation.tr("Duplicate")
                    onClicked: root.duplicateClicked(row.event)
                }
                ActionButton { // Pinned: counted down to in the header and the clock's drop-down
                    visible: row.event.last >= root.today.getTime()
                    active: CalendarService.isCountdown(row.event)
                    symbol: "hourglass_top"
                    label: active ? Translation.tr("Counting down") : Translation.tr("Count down")
                    onClicked: CalendarService.toggleCountdown(row.event)
                }
                ActionButton {
                    visible: row.rowDay !== root.dayStart
                    symbol: "calendar_month"
                    label: Translation.tr("Show in month")
                    onClicked: root.dayPicked(new Date(row.rowDay))
                }
            }
            Column { // Move: its new day
                visible: root.moving === root.keyOf(row.event)
                width: parent.width
                spacing: 4
                StyledText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: row.event.repeats ? Translation.tr("Pick its new day. Only this day of the repeat moves") : Translation.tr("Pick its new day, its times stay")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
                Loader { // Built only while it's open
                    width: parent.width
                    active: parent.visible
                    sourceComponent: DayPicker {
                        chosen: new Date(row.event.first)
                        today: root.today
                        onPicked: day => root.moveTo(row.event, day)
                    }
                }
            }
            Item { width: 1; height: 2 }
        }
    }
    component ActionButton: RippleButtonWithIcon { // A glass capsule; `danger`, red (Delete, armed); `active`, lit (Move, open)
        id: action
        property string symbol
        property string label
        property bool danger: false
        property bool active: false
        implicitHeight: 32
        toggled: danger || active
        colBackgroundToggled: danger ? Appearance.colors.colError : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
        colBackgroundToggledHover: danger ? Appearance.colors.colError : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.64)
        colRippleToggled: danger ? Appearance.colors.colErrorContainer : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5)
        contentItem: Row {
            spacing: 6
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: action.symbol
                iconSize: 16
                color: action.danger ? Appearance.colors.colOnError : Appearance.colors.colPrimary
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: action.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: action.danger ? Font.DemiBold : Font.Normal
                color: action.danger ? Appearance.colors.colOnError : Appearance.colors.colOnLayer1
            }
        }
    }
    component Detail: Row {
        property string symbol
        property string text
        property int maxLines: 2
        visible: text !== ""
        spacing: 8
        MaterialSymbol { text: parent.symbol; iconSize: 15; color: Appearance.colors.colSubtextGlass }
        StyledText {
            width: parent.parent.width - 24
            wrapMode: Text.Wrap
            maximumLineCount: parent.maxLines
            elide: Text.ElideRight
            text: parent.text
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnLayer0
        }
    }
}
