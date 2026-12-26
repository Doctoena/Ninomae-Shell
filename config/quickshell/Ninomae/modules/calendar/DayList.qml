import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.gameLauncher
import QtQuick
import Quickshell

/**
 * Beside the month: the chosen day as one card lit from its top (the accent on today): a big number, its weekday and
 * month, how it stands by a dot, its forecast on the right; its events in a well (a free day says so, with Add an
 * event); at its foot what's next, lit in its calendar's colour (when, how long to go; clicked, its day with it
 * open). Then the nearest countdowns and birthdays as three even tiles, and the six
 * weeks after the day: a week's name, each day a card (its date clicked shows it in the month) with its events as
 * one-line rows. Searching (`query`): what was found a year either side, a month at a time, in their place. A row: its
 * calendar's dot, its name (and where), when on the right; today's over dimmed. An event clicked opens to its dates,
 * how long, where, its calendar and notes, with Edit | Move | Delete where you can change it. One not on the server
 * yet says it's waiting, its dot hollow. Your calendars at the foot, named by their dots, opening a list upward: each
 * with how many events it has that month and a switch to show or hide it. Before a server is set, Connect your
 * calendar; when it can't be reached, why.
 */
Item {
    id: root
    property var day
    property var today
    property real now
    property var events: []
    property var nextEvent: null
    property string query: "" // Searching: what was found (CalendarService.found) in place of the day and what's after it
    property string opened: "" // The event that's open (keyOf), one at a time
    signal dayPicked(var day)
    signal addClicked(var day)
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
            // The next event aside: it's on its own card above
            const starting = CalendarService.eventsOn(d).filter(e => e.first === d.getTime() && !same(e, nextEvent)).slice(0, 24 - count);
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

    // The nearest few to look forward to: the countdowns pinned, then birthdays in the next month, three at most
    readonly property var tiles: {
        const out = CalendarService.countdowns.map(c => ({ uid: c.uid, title: c.title, colour: c.colour, days: c.days, day: c.day, symbol: "hourglass_top" }));
        const horizon = todayStart + 31 * 86400000;
        for (const e of CalendarService.shown) {
            if (!(e.born > 0) || e.first < todayStart || e.first > horizon || out.some(c => c.uid === e.uid)) continue;
            out.push({ uid: e.uid, title: e.label ?? e.title, colour: e.colour, days: daysFromToday(e.first), day: e.first, symbol: "cake" });
        }
        return out.sort((a, b) => a.day - b.day).slice(0, 3);
    }
    // How long to the next event, big on its card, and what's under it: "9 h 51 min" to go, "3 days" to go, Now until 6 PM
    readonly property bool nextOn: nextEvent !== null && !nextEvent.allDay && nextEvent.start <= now
    readonly property string nextLeft: {
        const e = nextEvent;
        if (!e) return "";
        if (nextOn) return Translation.tr("Now");
        const days = daysFromToday(e.first);
        if (e.allDay || e.start - now >= 24 * 3600000) return days === 1 ? Translation.tr("1 day") : Translation.tr("%1 days").arg(days);
        return CalendarService.soon(e.start - now);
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
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: calendarsButton.top; bottomMargin: 12 }
        visible: !root.needsSetup && !root.failed
        contentHeight: list.implicitHeight + 8
        clip: true
        layer.enabled: true // Its rows fade out at the edges while there's more to scroll to, not sliced through
        layer.effect: ScrollFadeMask { topActive: !flick.atYBeginning; bottomActive: !flick.atYEnd }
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
            Column { // The chosen day as a joined stack of pieces: its date, its events, then what's next at its foot
                visible: root.query === ""
                width: list.width
                spacing: 3
                Rectangle { // Its date
                    width: parent.width
                    height: 62
                    topLeftRadius: 15
                    topRightRadius: 15
                    bottomLeftRadius: 4
                    bottomRightRadius: 4
                    color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
                    border { width: 1; color: Appearance.ink(0.08) }
                    Item { // The chosen day: a big number, its weekday and date, how it stands by a dot; its forecast on the right
                        x: 4
                        width: parent.width - 8
                        height: parent.height
                        StyledText {
                            id: bigDay
                            x: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.day.getDate()
                            font.pixelSize: 44
                            font.family: Appearance.font.family.numbers
                            font.variableAxes: Appearance.font.variableAxes.numbersLight
                            color: root.dayStart === root.todayStart ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                        }
                        Column {
                            anchors { left: bigDay.right; leftMargin: 12; right: dayWeather.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: Qt.formatDate(root.day, root.day.getFullYear() === root.today.getFullYear() ? "dddd, d MMMM" : "dddd, d MMMM yyyy")
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                            Row {
                                width: parent.width
                                spacing: 6
                                Rectangle { // Free (green), busy (the accent), gone by (dim)
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: root.dayStart < root.todayStart ? Appearance.colors.colFaded
                                        : root.events.length === 0 || root.freeAfter === Translation.tr("free now") ? Appearance.readable("#7ad59a")
                                        : Appearance.colors.colPrimary
                                }
                                StyledText {
                                    width: parent.width - 13
                                    elide: Text.ElideRight
                                    // When it frees up, else how many (the rows under it count them anyway)
                                    text: root.relative(root.dayStart) + " · " + (root.freeAfter !== "" ? root.freeAfter
                                        : root.events.length === 0 ? (root.dayStart < root.todayStart ? Translation.tr("nothing that day") : Translation.tr("a free day so far"))
                                        : root.events.length === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(root.events.length))
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtextGlass
                                }
                            }
                        }
                        Item { // Its forecast: the icon and high, the low under
                            id: dayWeather
                            readonly property var forecast: Weather.enabled ? Weather.forecastOn(CalendarService.key(root.day)) : null
                            visible: forecast !== null
                            width: visible ? weatherCol.implicitWidth : 0
                            height: weatherCol.implicitHeight
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            Column {
                                id: weatherCol
                                anchors.right: parent.right
                                Row {
                                    anchors.right: parent.right
                                    spacing: 4
                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: dayWeather.forecast?.icon ?? ""
                                        iconSize: 18
                                        fill: 1
                                        color: Appearance.colors.colOnLayer0
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: dayWeather.forecast?.high ?? ""
                                        font.pixelSize: 16
                                        color: Appearance.colors.colOnLayer0
                                    }
                                }
                                StyledText {
                                    anchors.right: parent.right
                                    text: Translation.tr("low %1").arg(dayWeather.forecast?.low ?? "")
                                    font.pixelSize: 11
                                    color: Appearance.colors.colSubtextGlass
                                }
                            }
                            MouseArea { // Hover only
                                id: weatherHover
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                hoverEnabled: true
                                StyledToolTip {
                                    extraVisibleCondition: weatherHover.containsMouse
                                    text: dayWeather.forecast ? Translation.tr("%1, %2 % chance of rain").arg(dayWeather.forecast.condition).arg(dayWeather.forecast.pop) : ""
                                }
                            }
                        }
                    }
                }
                Rectangle { // Its events; a free day says so, with Add
                        width: parent.width
                        height: wellCol.implicitHeight + 8
                        radius: 4
                        bottomLeftRadius: nextCard.visible ? 4 : 15
                        bottomRightRadius: bottomLeftRadius
                        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
                        border { width: 1; color: Appearance.ink(0.08) }
                        Column {
                            id: wellCol
                            x: 4; y: 4; width: parent.width - 8
                            Repeater {
                                model: root.query === "" ? root.events : []
                                EventRow {
                                    required property var modelData
                                    event: modelData
                                }
                            }
                            Item { // Nothing on: said, and Add on a day not gone by
                                visible: root.events.length === 0
                                width: parent.width
                                height: 40
                                StyledText {
                                    x: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.dayStart < root.todayStart ? Translation.tr("Nothing that day") : Translation.tr("Nothing on yet")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: Appearance.colors.colSubtextGlass
                                }
                                RippleButton {
                                    visible: root.dayStart >= root.todayStart && CalendarService.writable.length > 0
                                    anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                                    implicitHeight: 30
                                    implicitWidth: addRow.implicitWidth + 24
                                    buttonRadius: 15
                                    padding: 0
                                    colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                                    colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
                                    colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
                                    onClicked: root.addClicked(root.day)
                                    Rectangle { anchors.fill: parent; radius: 15; color: "transparent"; border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55) } }
                                    contentItem: Item { Row {
                                        id: addRow
                                        anchors.centerIn: parent
                                        spacing: 4
                                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "add"; iconSize: 16; color: Appearance.colors.colPrimary }
                                        StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Add an event"); font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold; color: Appearance.colors.colPrimary }
                                    } }
                                }
                            }
                        }
                    }
                    RippleButton { // What's next: a piece tinted in its calendar's colour, its kind on a solid disc in a glow
                        // ring, how long to go in a solid pill. Clicked, its day with it open
                        id: nextCard
                        readonly property var event: root.nextEvent
                        readonly property color colour: event?.colour ?? Appearance.colors.colPrimary
                        // Ink on its solid colour: dark on a light colour, white on a deep one
                        readonly property color inkOnColour: (colour.r * 0.299 + colour.g * 0.587 + colour.b * 0.114) > 0.55 ? Qt.rgba(0.08, 0.06, 0.12, 0.92) : "white"
                        visible: root.query === "" && event !== null
                        width: parent.width
                        implicitHeight: 68
                        buttonRadiusTop: 4
                        buttonRadiusBottom: 15
                        padding: 0
                        colBackground: ColorUtils.transparentize(colour, 0.84)
                        colBackgroundHover: ColorUtils.transparentize(colour, 0.78)
                        colRipple: ColorUtils.transparentize(colour, 0.65)
                        Rectangle { // Its rim, in its colour
                            anchors.fill: parent
                            topLeftRadius: 4
                            topRightRadius: 4
                            bottomLeftRadius: 15
                            bottomRightRadius: 15
                            color: "transparent"
                            border { width: 1; color: ColorUtils.transparentize(nextCard.colour, nextCard.hovered ? 0.45 : 0.65) }
                        }
                        onClicked: {
                            root.dayPicked(new Date(event.first));
                            root.opened = root.keyOf(event);
                        }
                        contentItem: Item {
                            Item { // Its kind on a solid disc in its colour, in a glow ring
                                id: nextDisc
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: 34
                                height: 34
                                Rectangle { anchors { fill: parent; margins: -3 } radius: width / 2; color: ColorUtils.transparentize(nextCard.colour, 0.72) }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: width / 2
                                    color: nextCard.colour
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: !nextCard.event ? "" : nextCard.event.born > 0 ? "cake" : root.nextOn ? "play_arrow" : nextCard.event.allDay ? "today" : "schedule"
                                        iconSize: 18
                                        fill: 1
                                        color: nextCard.inkOnColour
                                    }
                                }
                            }
                            Column {
                                anchors { left: nextDisc.right; leftMargin: 12; right: nextLeft.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                spacing: 0
                                StyledText {
                                    text: !nextCard.event ? "" : root.nextOn ? Translation.tr("On now") : Translation.tr("Next up") // How long: the pill beside
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: ColorUtils.mix(Appearance.readable(nextCard.colour), Appearance.colors.colInk, 0.5) // A deep colour is lost on its own tint
                                }
                                StyledText {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: nextCard.event ? (nextCard.event.label ?? nextCard.event.title) : ""
                                    font.pixelSize: 19
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer0
                                }
                                StyledText {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: !nextCard.event ? "" : [nextCard.event.allDay ? Translation.tr("All day") : root.range(nextCard.event.start, nextCard.event.end),
                                        nextCard.event.place ?? ""].filter(s => s).join(" · ")
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtextGlass
                                }
                            }
                            Rectangle { // How long to go, in a solid pill in its colour
                                id: nextLeft
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: Math.max(68, leftCol.implicitWidth + 24)
                                height: 38
                                radius: 19
                                color: nextCard.colour
                                Column {
                                    id: leftCol
                                    anchors.centerIn: parent
                                    spacing: -3
                                    StyledText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: root.nextLeft
                                        font.pixelSize: 14
                                        font.weight: Font.Bold
                                        color: nextCard.inkOnColour
                                    }
                                    StyledText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: root.nextOn ? Translation.tr("until %1").arg(root.time(nextCard.event.end)) : Translation.tr("to go")
                                        font.pixelSize: 11
                                        color: nextCard.inkOnColour
                                    }
                                }
                            }
                        }
                    }
            }
            Item { width: 1; height: 9; visible: root.query === "" }

            Row { // The countdowns and birthdays coming: even pieces joined in a row, how long in bold, what under it. Clicked, its day
                visible: root.query === "" && root.tiles.length > 0
                spacing: 3
                Repeater {
                    model: root.tiles
                    RippleButton {
                        id: tile
                        required property var modelData
                        required property int index
                        implicitWidth: (list.width - 6) / 3
                        implicitHeight: 48
                        buttonRadiusLeft: index === 0 ? 15 : 4
                        buttonRadiusRight: index === root.tiles.length - 1 ? 15 : 4
                        padding: 0
                        colBackground: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
                        colBackgroundHover: Appearance.ink(0.08)
                        colRipple: Appearance.ink(0.12)
                        onClicked: root.dayPicked(new Date(modelData.day))
                        Rectangle { // The fine rim, brighter when pointed at
                            anchors.fill: parent
                            topLeftRadius: tile.buttonRadiusLeft; bottomLeftRadius: tile.buttonRadiusLeft
                            topRightRadius: tile.buttonRadiusRight; bottomRightRadius: tile.buttonRadiusRight
                            color: "transparent"
                            border { width: 1; color: Appearance.ink(tile.hovered ? 0.14 : 0.08) }
                        }
                        contentItem: Column {
                            topPadding: 7
                            spacing: 0
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 4
                                MaterialSymbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tile.modelData.symbol
                                    iconSize: 13
                                    fill: 1
                                    color: tile.modelData.colour
                                }
                                StyledText {
                                    text: tile.modelData.days === 0 ? Translation.tr("Today") : tile.modelData.days === 1 ? Translation.tr("Tomorrow")
                                        : Translation.tr("%1 days").arg(tile.modelData.days)
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer0
                                }
                            }
                            StyledText {
                                width: tile.width - 12
                                anchors.horizontalCenter: parent.horizontalCenter
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: tile.modelData.title
                                font.pixelSize: 11
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                }
            }

            Repeater { // What comes after: a week's name, its days joined in one stack. Searching, what was found, a month at a time
                model: root.query !== "" ? (CalendarService.searching ? [] : root.foundSections) : root.sections
                Column {
                    id: section
                    required property var modelData
                    width: list.width
                    topPadding: 8
                    spacing: 3
                    Item {
                        width: parent.width
                        height: 19
                        StyledText {
                            x: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: section.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colSubtextGlass
                        }
                        StyledText {
                            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                            text: section.modelData.span
                            font.pixelSize: 11
                            color: Appearance.colors.colFaded
                        }
                    }
                    Repeater {
                        model: section.modelData.days
                        Item { // A day: its date a piece (clicked, shown in the month) joined to its events; the stack's ends round
                            id: comingDay
                            required property var modelData
                            required property int index
                            readonly property bool first: index === 0
                            readonly property bool last: index === section.modelData.days.length - 1
                            width: section.width
                            height: Math.max(dayEvents.implicitHeight, 44) + 6
                            Rectangle { // The date's piece
                                width: 46
                                height: parent.height
                                topLeftRadius: comingDay.first ? 15 : 4
                                bottomLeftRadius: comingDay.last ? 15 : 4
                                topRightRadius: 4
                                bottomRightRadius: 4
                                color: ColorUtils.transparentize(Appearance.m3colors.m3background, dateColumn.containsMouse ? 0.2 : 0.4)
                                border { width: 1; color: Appearance.ink(0.08) }
                            }
                            Rectangle { // The events' piece
                                x: 49
                                width: parent.width - x
                                height: parent.height
                                topRightRadius: comingDay.first ? 15 : 4
                                bottomRightRadius: comingDay.last ? 15 : 4
                                topLeftRadius: 4
                                bottomLeftRadius: 4
                                color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
                                border { width: 1; color: Appearance.ink(0.08) }
                            }
                            MouseArea {
                                id: dateColumn
                                width: 46
                                height: parent.height
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.dayPicked(comingDay.modelData.day)
                                Column {
                                    anchors.centerIn: parent
                                    StyledText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: Qt.formatDate(comingDay.modelData.day, "ddd").toUpperCase()
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        color: dateColumn.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                                    }
                                    StyledText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: comingDay.modelData.day.getDate()
                                        font.pixelSize: 16
                                        font.weight: Font.DemiBold
                                        color: dateColumn.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                                    }
                                }
                            }
                            Column {
                                id: dayEvents
                                x: 52
                                anchors.verticalCenter: parent.verticalCenter // In the middle, as its date is
                                width: parent.width - x - 3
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
        border { width: 1; color: Appearance.ink(0.12) } // Over the agenda: the fine rim keeps it apart
        MouseArea { anchors.fill: parent } // Clicks on it stay on it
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

    MouseArea { // Your calendars at the foot: named by their dots (the shown ones), tune at the end; opens the list
        id: calendarsButton
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: !root.needsSetup && CalendarService.calendars.length > 0
        height: visible ? 36 : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.calendarsOpen = !root.calendarsOpen
        readonly property int hiddenCount: CalendarService.calendars.length - root.shownCalendars.length
        Rectangle { // The calendars' piece
            width: parent.width - 39
            height: parent.height
            topLeftRadius: 18; bottomLeftRadius: 18; topRightRadius: 4; bottomRightRadius: 4
            color: root.calendarsOpen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.88) : Appearance.ink(calendarsButton.containsMouse ? 0.08 : 0.045)
            border { width: 1; color: root.calendarsOpen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.68) : Appearance.ink(0.08) }
        }
        Rectangle { // Tune's piece
            anchors.right: parent.right
            width: 36
            height: parent.height
            topLeftRadius: 4; bottomLeftRadius: 4; topRightRadius: 18; bottomRightRadius: 18
            color: root.calendarsOpen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.88) : Appearance.ink(calendarsButton.containsMouse ? 0.08 : 0.045)
            border { width: 1; color: root.calendarsOpen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.68) : Appearance.ink(0.08) }
        }
        readonly property bool named: calendarNames.implicitWidth <= width - 39 - 28
        Row { // Named, while they fit
            id: calendarNames
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            opacity: calendarsButton.named ? 1 : 0
            Repeater {
                model: root.shownCalendars
                Row {
                    required property var modelData
                    spacing: 5
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: CalendarService.colourOf(parent.modelData.href) }
                    StyledText {
                        text: parent.modelData.name
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
            StyledText {
                visible: calendarsButton.hiddenCount > 0
                text: Translation.tr("%1 hidden").arg(calendarsButton.hiddenCount)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
        }
        Row { // Else their dots, overlapping, and how many show
            visible: !calendarsButton.named
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: -4
                Repeater {
                    model: root.shownCalendars
                    Rectangle {
                        required property var modelData
                        width: 14
                        height: 14
                        radius: 7
                        color: CalendarService.colourOf(modelData.href)
                        border { width: 2; color: Appearance.colors.colLayer1 }
                    }
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                readonly property int all: CalendarService.calendars.length
                text: root.shownCalendars.length === all ? (all === 2 ? Translation.tr("Both calendars") : Translation.tr("All %1 calendars").arg(all))
                    : Translation.tr("%1 of %2 calendars").arg(root.shownCalendars.length).arg(all)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer0
            }
        }
        MaterialSymbol {
            id: tune
            anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
            text: root.calendarsOpen ? "expand_more" : "tune"
            iconSize: 17
            color: root.calendarsOpen ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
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
        // Under its name: waiting, where (its calendar says itself by its dot, and in it opened)
        readonly property string sub: [event.waiting ? Translation.tr("Waiting to send") : "", event.place ?? ""].filter(s => s).join(" · ")
        width: parent.width
        height: head.height + (open ? details.implicitHeight + 14 : 0)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.opened = open ? "" : root.keyOf(event)
        opacity: over && !open ? Appearance.fadePast : 1

        Rectangle { // Open: tinted in the accent, its rim in it; under the pointer, washed
            anchors.fill: parent
            radius: 12
            visible: row.open || row.containsMouse
            color: row.open ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.88) : Appearance.ink(0.05)
            border { width: 1; color: row.open ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.68) : Appearance.ink(0.08) }
        }
        Item {
            id: head
            width: parent.width
            height: row.sub !== "" ? 44 : 32
            Rectangle { // Its calendar's dot; hollow while it waits to be sent
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: row.sub !== "" ? -7 : 0
                width: 8
                height: 8
                radius: 4
                color: row.event.waiting ? "transparent" : row.event.colour
                border { width: row.event.waiting ? 1.5 : 0; color: row.event.colour }
            }
            Column {
                x: 26
                width: parent.width - x - 10 - whenText.implicitWidth - 10
                anchors.verticalCenter: parent.verticalCenter
                StyledText {
                    width: Math.min(implicitWidth, parent.width)
                    elide: Text.ElideRight
                    text: row.event.label ?? row.event.title
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: row.next || row.open ? Font.DemiBold : Font.Normal
                    color: row.open ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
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
            StyledText { // When; the next one's in its colour
                id: whenText
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                text: row.when
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: row.next ? ColorUtils.mix(Appearance.readable(row.event.colour), Appearance.colors.colInk, 0.5) : Appearance.colors.colSubtextGlass
            }
        }
        Rectangle { // Open: its details set in a well
            visible: row.open
            x: 16
            y: head.height - 6
            width: parent.width - 28
            height: detailLines.implicitHeight + 16
            radius: 12
            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }
        }
        Column { // Open: when in full and how long, where, its calendar, its notes; Show in month for a day not shown
            id: details
            visible: row.open
            x: 26
            y: head.height + 2 // 8 px inside the well, as below its last line
            width: parent.width - x - 14
            spacing: 6
            Column {
                id: detailLines
                width: parent.width
                spacing: 6
                Detail { symbol: "schedule"; text: root.span(row.event) }
                Detail { symbol: "location_on"; text: row.event.place ?? ""; url: CalendarService.placeUrl(row.event.place) }
                Detail { symbol: "cake"; text: row.event.born > 0 ? Translation.tr("Born in %1").arg(row.event.born) : "" }
                Detail { symbol: "calendar_today"; text: CalendarService.nameOf(row.event.calendar) + (CalendarService.calendars.find(c => c.href === row.event.calendar)?.readOnly ? " · " + Translation.tr("read only") : "") }
                Detail { symbol: "notes"; text: row.event.notes ?? ""; maxLines: 6; links: true }
            }
            Item { width: 1; height: 10 }
            Column { // The actions on two even rows: what changes it, joined (Edit | Move | Delete); then the rest
                width: parent.width
                spacing: 6
                Row {
                    id: changeRow
                    visible: CalendarService.calendars.some(c => c.href === row.event.calendar && !c.readOnly)
                    width: parent.width
                    spacing: 3
                    readonly property int n: deleteButton.both ? 2 : 3
                    readonly property real w: (width - spacing * (n - 1)) / n
                    ActionButton {
                        visible: !deleteButton.both
                        width: changeRow.w
                        buttonRadiusRight: 4
                        symbol: "edit"
                        label: Translation.tr("Edit")
                        onClicked: root.editClicked(row.event)
                    }
                    ActionButton {
                        visible: !deleteButton.both
                        width: changeRow.w
                        buttonRadiusLeft: 4
                        buttonRadiusRight: 4
                        active: root.moving === root.keyOf(row.event)
                        symbol: "event_upcoming"
                        label: Translation.tr("Move")
                        onClicked: root.moving = active ? "" : root.keyOf(row.event)
                    }
                    ActionButton {
                        id: deleteButton
                        readonly property bool sure: root.armed === root.keyOf(row.event)
                        readonly property bool both: sure && (row.event.repeats ?? false)
                        width: changeRow.w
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
                        width: changeRow.w
                        buttonRadiusLeft: 4
                        danger: true
                        symbol: "event_repeat"
                        label: Translation.tr("Every repeat")
                        onClicked: { root.armed = ""; root.opened = ""; CalendarService.remove(row.event, "all"); }
                    }
                }
                Row {
                    id: moreRow
                    width: parent.width
                    spacing: 6
                    readonly property string join: CalendarService.meetingLink(row.event)
                    readonly property string directions: CalendarService.directionsUrl(row.event.place)
                    readonly property var shown: [join !== "", directions !== "", CalendarService.writable.length > 0,
                        row.event.last >= root.today.getTime(), row.rowDay !== root.dayStart]
                    readonly property int n: Math.max(1, shown.filter(x => x).length)
                    readonly property real w: (width - spacing * (n - 1)) / n
                    // Four or more, or a name too long for its share of the row: their icons, named in a tooltip
                    readonly property bool iconsOnly: n > 3 || [joinB, directionsB, duplicateB, countdownB, showB].some(b => b.visible && b.fullWidth > w)
                    QuietButton { id: joinB; iconsOnly: moreRow.iconsOnly; visible: moreRow.shown[0]; width: moreRow.w; lit: true; symbol: "videocam"; label: Translation.tr("Join"); onClicked: Qt.openUrlExternally(moreRow.join) }
                    QuietButton { id: directionsB; iconsOnly: moreRow.iconsOnly; visible: moreRow.shown[1]; width: moreRow.w; symbol: "directions"; label: Translation.tr("Directions"); onClicked: Qt.openUrlExternally(moreRow.directions) }
                    QuietButton { id: duplicateB; iconsOnly: moreRow.iconsOnly; visible: moreRow.shown[2]; width: moreRow.w; symbol: "content_copy"; label: Translation.tr("Duplicate"); onClicked: root.duplicateClicked(row.event) }
                    QuietButton {
                        id: countdownB
                        iconsOnly: moreRow.iconsOnly
                        visible: moreRow.shown[3]; width: moreRow.w
                        lit: CalendarService.isCountdown(row.event)
                        symbol: "hourglass_top"; label: lit ? Translation.tr("Counting down") : Translation.tr("Count down")
                        onClicked: CalendarService.toggleCountdown(row.event)
                    }
                    QuietButton { id: showB; iconsOnly: moreRow.iconsOnly; visible: moreRow.shown[4]; width: moreRow.w; symbol: "calendar_month"; label: Translation.tr("Show in month"); onClicked: root.dayPicked(new Date(row.rowDay)) }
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
        colBackground: Appearance.ink(0.045)
        colBackgroundHover: Appearance.ink(0.08)
        colRipple: Appearance.ink(0.12)
        Rectangle { // The fine rim, round its own corners; the accent's on Move while open, none on Delete armed
            anchors.fill: parent
            topLeftRadius: action.background.topLeftRadius; bottomLeftRadius: action.background.bottomLeftRadius
            topRightRadius: action.background.topRightRadius; bottomRightRadius: action.background.bottomRightRadius
            color: "transparent"
            border { width: action.danger ? 0 : 1; color: action.active ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6) : Appearance.ink(action.hovered ? 0.14 : 0.08) }
        }
        colBackgroundToggled: danger ? Appearance.colors.colError : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
        colBackgroundToggledHover: danger ? Appearance.colors.colError : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.64)
        colRippleToggled: danger ? Appearance.colors.colErrorContainer : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5)
        contentItem: Item { Row {
            anchors.centerIn: parent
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
        } }
    }
    component QuietButton: RippleButton { // The rest of an event's actions: a rimmed glass piece; `lit`, in the accent
        id: quiet
        property string symbol
        property string label
        property bool lit: false
        property bool iconsOnly: false
        readonly property real fullWidth: 16 + 5 + labelText.implicitWidth + 24 // Icon and name, with room at the ends
        implicitHeight: 32
        buttonRadius: 16
        padding: 0
        colBackground: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84) : Appearance.ink(0.045)
        colBackgroundHover: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78) : Appearance.ink(0.08)
        colRipple: Appearance.ink(0.12)
        StyledToolTip { text: quiet.label; extraVisibleCondition: quiet.iconsOnly && quiet.hovered }
        Rectangle { anchors.fill: parent; radius: 16; color: "transparent"; border { width: 1; color: quiet.lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6) : Appearance.ink(quiet.hovered ? 0.14 : 0.08) } }
        contentItem: Item {
            Row {
                anchors.centerIn: parent
                spacing: 5
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: quiet.symbol; iconSize: 16; color: Appearance.colors.colPrimary }
                StyledText { id: labelText; visible: !quiet.iconsOnly; anchors.verticalCenter: parent.verticalCenter; text: quiet.label; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer1 }
            }
        }
    }
    component Detail: Row { // A line of the details: `url` opens on a click on it, `links` makes links in it open
        id: detail
        property string symbol
        property string text
        property int maxLines: 2
        property string url: ""
        property bool links: false
        visible: text !== ""
        spacing: 8
        Item { // The icon, centred on the text's first line
            width: 16
            height: detailText.contentHeight / Math.max(1, detailText.lineCount)
            MaterialSymbol { anchors.centerIn: parent; text: detail.symbol; iconSize: 15; color: Appearance.colors.colSubtextGlass }
        }
        StyledText {
            id: detailText
            width: detail.parent.width - 24
            wrapMode: Text.Wrap
            maximumLineCount: detail.maxLines
            elide: Text.ElideRight
            textFormat: detail.links ? Text.StyledText : Text.PlainText
            text: detail.links ? CalendarService.linked(detail.text) : detail.text
            linkColor: Appearance.colors.colPrimary
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.underline: detailArea.containsMouse
            color: detailArea.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
            onLinkActivated: link => Qt.openUrlExternally(link)
            HoverHandler { cursorShape: detailText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
            MouseArea {
                id: detailArea
                visible: detail.url !== ""
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Qt.openUrlExternally(detail.url)
            }
        }
    }
}
