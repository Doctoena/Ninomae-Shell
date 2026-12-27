import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
// The bar clock's drawer, opened by a click: three pages in one well, all as tall, and under the well the pages' names.
// - Today: a dial of the whole day (ClockDial) set into a round seat cut into a long bar, the weather now on its left and
//   the next sunset or sunrise on its right, the same 24 hours' weather as a line (ClockHours), and what's on and coming
//   up in your calendars. Point at an hour, on the dial's ring or on the line, and all of it but the events tells you
//   about then
// - Week (ClockWeekPage) and Month (ClockMonthPage): the dial shrinks into a small ring (ClockRing) beside the time, or
//   beside the day chosen there. With the weather and the events both off there's no Week
// It opens on Today, or the page picked in Settings → Bar (Clock opens on), and on now.
BarDrawerPopup {
    id: root
    // Whole minutes: with second precision (lock screen, or the seconds option) nothing below re-runs each second. Closed,
    // it stands still: the drawer is kept, and would redo its hours and events every minute for nobody
    readonly property real minuteMs: Math.floor(DateTime.clock.date.getTime() / 60000) * 60000
    property real nowMs: 0
    function catchUp() { nowMs = minuteMs; }
    onMinuteMsChanged: if (wanted || active || nowMs === 0) catchUp()
    Component.onCompleted: catchUp()
    readonly property date now: new Date(nowMs)
    readonly property int currentHour: now.getHours()
    readonly property real nowH: currentHour + now.getMinutes() / 60
    readonly property string greeting: {
        if (currentHour < 6 || currentHour >= 22) return Translation.tr("Good night");
        if (currentHour < 12) return Translation.tr("Good morning");
        if (currentHour < 18) return Translation.tr("Good afternoon");
        return Translation.tr("Good evening");
    }
    function clockTime(date) { return Qt.locale().toString(date, DateTime.is12Hour ? "h:mm AP" : "HH:mm"); }
    function hourName(date) { return Qt.locale().toString(date, DateTime.is12Hour ? "h AP" : "HH"); } // "9 AM", "09"
    function timeOnly(date) { return DateTime.is12Hour ? `${date.getHours() % 12 || 12}:${String(date.getMinutes()).padStart(2, "0")}` : Qt.locale().toString(date, "HH:mm"); }
    function hourTime(h) { const d = new Date(now); d.setHours(Math.floor(h), Math.round(h % 1 * 60), 0, 0); return timeOnly(d); } // 17.22 → "5:13"
    function hoursOf(date) { return date.getHours() + date.getMinutes() / 60; }
    function sameDay(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
    function duration(ms) { return CalendarService.soon(ms); } // "1 h 28 min", "28 min": as the calendar says it
    function shortDuration(ms) { return duration(ms >= 36000000 ? Math.round(ms / 3600000) * 3600000 : ms); } // Ten hours and more: whole hours, to fit
    function degrees(text) { const match = String(text ?? "").match(/^(-?\d+)/); return match ? parseInt(match[1]) : NaN; }

    // ═══════ The sun ═══════
    readonly property var sunEvents: Weather.data.sunEvents ?? []
    // Today's sunrise and sunset in hours (a guess at 6 and 18 until the weather has loaded, or with it off)
    readonly property real riseH: { const e = sunEvents.find(e => e.sunrise && sameDay(e.time, now)); return e ? hoursOf(e.time) : 6; }
    readonly property real setH: { const e = sunEvents.find(e => !e.sunrise && sameDay(e.time, now)); return e ? hoursOf(e.time) : 18; }
    readonly property bool night: nowH < riseH || nowH >= setH
    readonly property var nextSunEvent: sunEvents.find(e => e.time > now) ?? null
    readonly property bool nextIsSunrise: nextSunEvent ? nextSunEvent.sunrise : night

    // ═══════ Weather ═══════
    readonly property bool weatherOn: Weather.enabled
    readonly property int temp: degrees(Weather.data.temp)
    readonly property int high: degrees(Weather.data.high)
    readonly property int low: degrees(Weather.data.low)
    readonly property real hourMs: new Date(now.getFullYear(), now.getMonth(), now.getDate(), currentHour).getTime()
    // The hours still to come, a whole turn of the dial (the current one counts as now)
    readonly property var dayAhead: {
        const list = (Weather.data.hourly ?? []).filter(h => h.time.getTime() >= hourMs).slice(0, 24);
        // This hour as it is, not as forecast: the same as beside the dial
        if (list.length > 0 && !isNaN(temp)) list[0] = Object.assign({}, list[0], { temp: temp + "°", icon: Weather.data.icon, condition: Weather.data.condition });
        return list;
    }
    function isSnow(icon) { return /snow|hail/.test(icon); }
    // What's coming: the first rain, snow or storm likely in the hours ahead
    readonly property var wetHour: dayAhead.slice(0, 12).find(h => h.pop >= 30) ?? null
    readonly property string nextLine: {
        if (!wetHour) return "";
        const what = wetHour.icon === "thunderstorm" ? Translation.tr("Storms") : isSnow(wetHour.icon) ? Translation.tr("Snow") : Translation.tr("Rain");
        return wetHour === dayAhead[0] ? Translation.tr("%1 now").arg(what) : Translation.tr("%1 from %2").arg(what).arg(Qt.locale().toString(wetHour.time, DateTime.is12Hour ? "h AP" : "HH:00"));
    }
    readonly property string nextIcon: !wetHour ? "" : wetHour.icon === "thunderstorm" ? "thunderstorm" : isSnow(wetHour.icon) ? "ac_unit" : "umbrella"
    // Stretches of rain or snow likely, { from, to }, in `hours`: [{ h: its place, pop }] in order
    function wetRuns(hours) {
        const runs = [];
        for (const h of hours) {
            if (h.pop < 30) continue;
            const run = runs[runs.length - 1];
            if (run && run.to === h.h) run.to++;
            else runs.push({ from: h.h, to: h.h + 1 });
        }
        return runs;
    }
    // ═══════ Pointing at an hour: how many ahead of this one, -1 for now ═══════
    property int dialPointed: -1 // Each its own: leaving one for the other, its last word came after the other's first
    property int stripPointed: -1
    readonly property int pointed: dialPointed > 0 ? dialPointed : stripPointed
    function unpoint() { dialPointed = stripPointed = -1; }
    readonly property var pointedTime: pointed > 0 ? new Date(now.getFullYear(), now.getMonth(), now.getDate(), currentHour + pointed) : null
    readonly property var pointedHour: weatherOn && pointed > 0 ? dayAhead[pointed] ?? null : null
    readonly property var pointedEvent: !pointedTime || !hasEvents ? null
        : CalendarService.shown.find(e => !e.allDay && e.start < pointedTime.getTime() + 3600000 && e.end > pointedTime.getTime()) ?? null

    // ═══════ The pages ═══════
    property string page: "today" // today, week, month
    property real chosenMs: dayStartMs // The day chosen in Week and Month
    readonly property date chosen: new Date(chosenMs)
    readonly property bool onToday: chosenMs === dayStartMs
    readonly property int daysOff: Math.round((chosenMs - dayStartMs) / 86400000)
    readonly property var forecast: weatherOn ? Weather.forecastOn(CalendarService.key(chosen)) : null
    readonly property var pages: [["today", "schedule", Translation.tr("Today")], ["week", "view_week", Translation.tr("Week")],
        ["month", "calendar_month", Translation.tr("Month")]].filter(p => p[0] !== "week" || weatherOn || hasEvents)
    readonly property string opensOn: Config.options.bar.clockPage === "last" ? Persistent.states.clock.page : Config.options.bar.clockPage
    function goHome() { page = pages.some(p => p[0] === opensOn) ? opensOn : "today"; }
    onOpensOnChanged: if (!active) goHome()
    onPagesChanged: if (!active || !pages.some(p => p[0] === page)) goHome() // The calendars or the weather came, or went
    onDayStartMsChanged: chosenMs = dayStartMs // Midnight went by
    function choose(ms) { chosenMs = ms; }
    function show(name) {
        // The week holds the next seven days: one chosen in the month beyond them isn't in it
        if (name === "week" && (daysOff < 0 || daysOff > 6)) chosenMs = dayStartMs;
        unpoint();
        page = Persistent.states.clock.page = name;
    }
    property string pickedKey // The event told about in Week, under its day's hours (eventKey)
    function openEvent(e) { // In Week, or in Month when it's past it
        const ms = Math.max(new Date(e.first).setHours(0, 0, 0, 0), dayStartMs);
        show(ms - dayStartMs < 6.5 * 86400000 ? "week" : "month");
        choose(ms);
        pickedKey = eventKey(e);
    }
    // Tab: the next page. Arrows: the hour pointed at in Today (Enter: what's on then), the day in Week and Month.
    // Page Up / Down: a month. Home or T: now. (Escape closes the drawer)
    onKeyPressed: event => {
        const k = event.key, days = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: page === "week" ? -1 : -7, [Qt.Key_Down]: page === "week" ? 1 : 7 }[k];
        if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
            const at = pages.findIndex(p => p[0] === page);
            show(pages[(at + (k === Qt.Key_Tab ? 1 : pages.length - 1)) % pages.length][0]);
        } else if (k === Qt.Key_Home || k === Qt.Key_T) {
            unpoint();
            choose(dayStartMs);
        } else if (page === "today" && (k === Qt.Key_Return || k === Qt.Key_Enter)) {
            if (!pointedEvent) return;
            openEvent(pointedEvent);
        } else if (page === "today") {
            if (k !== Qt.Key_Left && k !== Qt.Key_Right) return;
            const to = Math.max(0, pointed) + days;
            unpoint();
            if (to > 0) stripPointed = Math.min(23, to);
        } else if (days !== undefined) {
            const to = new Date(chosen.getFullYear(), chosen.getMonth(), chosen.getDate() + days), n = Math.round((to - dayStartMs) / 86400000);
            if (page === "week" ? n >= 0 && n <= 6 : Math.abs(n) <= 365) choose(to.getTime());
        } else if (page === "month" && (k === Qt.Key_PageUp || k === Qt.Key_PageDown)) {
            stepMonth(k === Qt.Key_PageUp ? -1 : 1);
        } else return;
        event.accepted = true;
    }
    // Another month, a year either way: its first day chosen, or today. What's below the month is always of the one shown
    readonly property int monthsOff: (chosen.getFullYear() - now.getFullYear()) * 12 + chosen.getMonth() - now.getMonth()
    function stepMonth(n) {
        if (Math.abs(monthsOff + n) <= 12) choose(monthsOff + n === 0 ? dayStartMs : new Date(chosen.getFullYear(), chosen.getMonth() + n, 1).getTime());
    }
    onActiveChanged: if (!active) { // Slid away: the next opening starts on now
        goHome();
        unpoint();
        chosenMs = dayStartMs;
    }
    // A day's sunrise and sunset in hours, null past the forecast
    function sunOn(ms) {
        const day = new Date(ms), rise = sunEvents.find(e => e.sunrise && sameDay(e.time, day)), set = sunEvents.find(e => !e.sunrise && sameDay(e.time, day));
        return rise && set ? { rise: hoursOf(rise.time), set: hoursOf(set.time), light: set.time - rise.time } : null;
    }
    // A day's timed events on the 24 hours of a ring: { from, to, colour }
    function arcsBetween(startMs, endMs) {
        if (!hasEvents) return [];
        return CalendarService.shown.filter(e => !e.allDay && e.start < endMs && e.end > startMs).map(e => {
            const from = new Date(Math.max(e.start, startMs)), to = Math.min(e.end, endMs), h = hoursOf(from);
            return { from: h, to: h + Math.max(0.5, (to - from) / 3600000), colour: e.colour };
        });
    }
    function daysWords(n) { // "In 3 days", "2 days ago"
        return n === 1 ? Translation.tr("Tomorrow") : n === -1 ? Translation.tr("Yesterday") : n > 0 ? Translation.tr("In %1 days").arg(n) : Translation.tr("%1 days ago").arg(-n);
    }
    function dayName(date, long) { return Qt.locale().toString(date, DateTime.monthFirst ? (long ? "MMMM d" : "MMM d") : (long ? "d MMMM" : "d MMM")); }
    function inkOn(c) { return c.r * 0.299 + c.g * 0.587 + c.b * 0.114 > 0.55 ? Qt.rgba(0.08, 0.06, 0.12, 0.92) : "white"; }

    // The content lives as long as the bar, so refresh on opening (skipped while the data is fresh)
    onWantedChanged: if (wanted) {
        catchUp();
        Weather.getData();
        if (showEvents) CalendarService.loadAlso(new Date(dayStartMs), new Date(dayStartMs + 8 * 86400000));
    }

    // ═══════ Your calendars: the events of the week ahead (today's all day ones too) ═══════
    readonly property real dayStartMs: new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    readonly property bool showEvents: Config.options.calendar.clockEvents // Settings → Calendar: off, none of this
    readonly property bool hasEvents: showEvents && CalendarService.setUp && CalendarService.loadedOnce
    readonly property var upcoming: {
        if (!hasEvents) return [];
        const until = dayStartMs + 8 * 86400000;
        return CalendarService.shown.filter(e => (e.allDay ? e.last >= dayStartMs : e.end > nowMs) && e.first < until)
            .sort((a, b) => (a.allDay ? a.first : a.start) - (b.allDay ? b.first : b.start));
    }
    function eventKey(e) { return `${e.uid}|${e.start}`; }
    function shortTime(date) { return DateTime.is12Hour ? clockTime(date).replace(":00", "") : clockTime(date); } // "9 AM", "9:30 AM"
    function shortHours(e) { // "9 AM – 5 PM", "6:30 – 9:30 PM"
        const from = shortTime(new Date(e.start)), to = shortTime(new Date(e.end)), half = from.slice(-3);
        return DateTime.is12Hour && to.endsWith(half) ? `${from.slice(0, -3)} – ${to}` : `${from} – ${to}`;
    }
    readonly property color accent: Appearance.colors.colPrimary
    readonly property color cold: Appearance.m3colors.darkmode ? "#7fb0ff" : "#2f6fd6" // Rain, snow and frost
    function tint(alpha) { return Qt.rgba(accent.r, accent.g, accent.b, alpha); }

    Item { // Fixed-width wrapper: the drawer sizes itself from this (a layout ignores a set implicitWidth)
        id: wrap
        readonly property real inner: 420 // Inside the well's padding
        // Every page as tall as Today with three events, so the pages' names stay put; more with countdowns, less without events
        readonly property real pageHeight: (root.hasEvents ? 502 : root.weatherOn ? 424 : 362) + countdowns.space
        implicitWidth: inner + 24
        implicitHeight: well.height + 8 + 34

        property real shrink: root.page === "today" ? 0 : 1 // The dial (0) into the small ring (1)
        Behavior on shrink { enabled: root.wanted; NumberAnimation { duration: Appearance.durations.large; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel } }

        GlassWell {
            id: well
            width: parent.width
            height: wrap.pageHeight + 28
        }
        Item {
            id: pageArea
            x: 12
            y: 14
            width: wrap.inner
            height: wrap.pageHeight

            // ═══════ Today: the bar with the dial set into it ═══════
            Item {
                id: barRow
                readonly property real seat: 196 // The dial's round seat
                readonly property real shown: width / 2 - seat / 2 // What shows of each half beside the seat: the words sit in its middle
                width: parent.width
                height: seat
                opacity: Math.max(0, 1 - wrap.shrink * 2.5)
                visible: root.weatherOn && opacity > 0
                BarSegment { // The weather now, or at the hour pointed at
                    id: weatherSide
                    readonly property var day: root.pointedTime ? Weather.forecastOn(CalendarService.key(root.pointedTime)) : null
                    readonly property int lo: day ? root.degrees(day.low) : root.low
                    readonly property int hi: day ? root.degrees(day.high) : root.high
                    readonly property int temp: root.pointedHour ? root.degrees(root.pointedHour.temp) : root.temp
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width / 2 - 16
                    height: 136
                    roundStart: true
                    cap: 18
                    SideStack {
                        x: barRow.shown / 2 - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        textWidth: barRow.shown - 16
                        glyph: (root.pointedHour ?? Weather.data).icon || "cloud"
                        value: isNaN(weatherSide.temp) ? "--°" : weatherSide.temp + "°"
                        caption: (root.pointedHour ?? Weather.data).condition || Translation.tr("Unknown")
                        showBar: !isNaN(weatherSide.hi) && !isNaN(weatherSide.lo) && weatherSide.hi > weatherSide.lo
                        lo: weatherSide.lo + "°"
                        hi: weatherSide.hi + "°"
                        at: isNaN(weatherSide.temp) ? -1 : (weatherSide.temp - weatherSide.lo) / (weatherSide.hi - weatherSide.lo)
                    }
                }
                BarSegment { // The next sunset or sunrise, or what's on at the hour pointed at, lit
                    id: sunSide
                    readonly property var event: root.pointedEvent
                    visible: root.nextSunEvent !== null || event !== null
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: parent.width / 2 - 16
                    height: 136
                    roundEnd: true
                    lit: true
                    tone: event ? event.colour : root.accent
                    cap: 18
                    SideStack {
                        readonly property var at_: sunSide.event ? new Date(sunSide.event.start) : root.nextSunEvent?.time ?? null
                        x: parent.width - barRow.shown / 2 - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        lit: true
                        tone: sunSide.tone
                        textWidth: barRow.shown - 16
                        glyph: sunSide.event ? "event" : root.nextIsSunrise ? "wb_twilight" : "nights_stay"
                        value: at_ ? root.timeOnly(at_) : ""
                        suffix: at_ && DateTime.is12Hour ? Qt.locale().toString(at_, "AP") : ""
                        caption: sunSide.event ? (sunSide.event.label ?? sunSide.event.title) : !root.nextSunEvent ? ""
                            : (root.nextIsSunrise ? Translation.tr("sunrise in %1") : Translation.tr("sunset in %1"))
                                .arg(root.shortDuration(root.nextSunEvent.time.getTime() - root.nowMs))
                        showBar: !sunSide.event
                        // The night since sunset (or the daylight since sunrise), now on it
                        lo: root.hourTime(root.night ? root.setH : root.riseH)
                        hi: root.nextSunEvent ? root.timeOnly(root.nextSunEvent.time) : "" // The same time as above it
                        at: !root.night ? (root.nowH - root.riseH) / (root.setH - root.riseH)
                            : ((root.nowH < root.riseH ? root.nowH + 24 : root.nowH) - root.setH) / (root.riseH + 24 - root.setH)
                    }
                }
            }

            // ═══════ The small header: the ring, the time or the chosen day, and its weather ═══════
            Item {
                id: header
                width: parent.width
                height: 66
                opacity: Math.max(0, wrap.shrink * 5 - 4) // Once the ring is out of its way
                visible: opacity > 0
                Column {
                    x: 80
                    anchors.verticalCenter: parent.verticalCenter
                    width: headerSide.x - x - 8
                    Row {
                        spacing: 4
                        StyledText {
                            id: headerTitle
                            text: root.onToday ? DateTime.timeNoAmPm : Qt.locale().toString(root.chosen, "dddd")
                            font.family: Appearance.font.family.expressive
                            font.pixelSize: root.onToday ? 36 : 28
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            visible: root.onToday && text !== ""
                            anchors.baseline: headerTitle.baseline
                            text: DateTime.amPm
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                    StyledText {
                        readonly property var sun: root.onToday || !root.weatherOn ? null : root.sunOn(root.chosenMs)
                        readonly property int events: root.onToday || !root.hasEvents ? 0 : CalendarService.eventsOn(root.chosen).length
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.onToday ? Qt.locale().toString(root.now, DateTime.monthFirst ? "dddd, MMMM d" : "dddd, d MMMM")
                            : `${root.dayName(root.chosen, true)} · ${events > 2 ? Translation.tr("%1 events").arg(events) : sun ? Translation.tr("%1 of light").arg(root.duration(sun.light)) : root.daysWords(root.daysOff)}`
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                }
                Column {
                    id: headerSide
                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    spacing: root.onToday ? 0 : 4
                    Row {
                        visible: root.onToday ? root.weatherOn : !!root.forecast
                        anchors.right: parent.right
                        spacing: 6
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (root.onToday ? Weather.data.icon : root.forecast?.icon) || "cloud"
                            iconSize: 20
                            fill: 1
                            color: root.accent
                        }
                        StyledText {
                            text: root.onToday ? (isNaN(root.temp) ? "--°" : root.temp + "°") : root.forecast?.high ?? ""
                            font.pixelSize: root.onToday ? 28 : 24
                            font.family: Appearance.font.family.numbers
                            font.variableAxes: Appearance.font.variableAxes.numbersLight
                            color: Appearance.colors.colOnLayer0
                        }
                    }
                    StyledText {
                        visible: root.onToday && root.weatherOn
                        anchors.right: parent.right
                        text: root.nextLine || Weather.data.condition
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                    Rectangle { // Back to today, its time on it
                        visible: !root.onToday
                        anchors.right: parent.right
                        width: backRow.implicitWidth + 22
                        height: 24
                        radius: 12
                        color: root.tint(backArea.containsMouse ? 0.3 : 0.2)
                        Row {
                            id: backRow
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "undo"
                                iconSize: 13
                                color: root.accent
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: DateTime.is12Hour ? `${DateTime.timeNoAmPm} ${DateTime.amPm}` : DateTime.timeNoAmPm
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: root.accent
                            }
                        }
                        MouseArea {
                            id: backArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.choose(root.dayStartMs)
                        }
                    }
                }
            }

            // The dial and the ring it becomes: one place and size between them, the one fading into the other
            Item {
                id: dialPlace
                readonly property real size: barRow.seat + (66 - barRow.seat) * wrap.shrink
                x: (wrap.inner - barRow.seat) / 2 * (1 - wrap.shrink)
                // With nothing under it (no weather, no events), in the middle of the page
                y: (root.weatherOn || root.hasEvents ? 0 : (wrap.pageHeight - barRow.seat) / 2) * (1 - wrap.shrink)
                width: size
                height: size
                ClockDial {
                    clock: root
                    transformOrigin: Item.TopLeft
                    scale: dialPlace.size / width
                    opacity: Math.max(0, Math.min(1, 1.6 - wrap.shrink * 2))
                    visible: opacity > 0
                }
                ClockRing {
                    clock: root
                    transformOrigin: Item.TopLeft
                    scale: dialPlace.size / width
                    opacity: Math.max(0, Math.min(1, wrap.shrink * 2 - 0.6))
                    visible: opacity > 0
                }
            }

            // ═══════ Today, under the dial ═══════
            Item {
                id: todayBody
                y: barRow.seat + 12
                width: parent.width
                height: parent.height - y
                opacity: Math.max(0, 1 - wrap.shrink * 2.5)
                visible: opacity > 0
                ClockHours {
                    clock: root
                    visible: root.weatherOn && hours.length > 0
                    width: parent.width
                    height: todayBody.height - countdowns.space - (root.hasEvents ? todayList.height + 14 : 0)
                }
                ClockEventLines { // Today's still to come, then the week's, three or as many as fit without the weather
                    id: todayList
                    readonly property var own: root.upcoming.filter(e => e.first < root.dayStartMs + 86400000)
                    readonly property var later: root.upcoming.filter(e => e.first >= root.dayStartMs + 86400000)
                    readonly property int most: root.weatherOn ? 3 : 7
                    visible: root.hasEvents
                    y: root.weatherOn ? parent.height - height - countdowns.space : 0
                    width: parent.width
                    height: heightOf(Math.min(most, root.upcoming.length))
                    clock: root
                    lines: most
                    events: own
                    coming: later.map(e => ({ event: e, ms: new Date(e.first).setHours(0, 0, 0, 0) }))
                    title: own.length > 0 ? Translation.tr("Today")
                        : CalendarService.eventsOn(root.now).length > 0 ? Translation.tr("Nothing more today")
                        : root.currentHour >= 18 ? Translation.tr("Nothing tonight") : Translation.tr("Nothing today")
                    note: own.length > 1 ? Translation.tr("%1 events").arg(own.length) : own.length === 1 ? Translation.tr("1 event")
                        : later.length > 0 ? Translation.tr("Coming up") : Translation.tr("Nothing coming up this week")
                    onPicked: event => root.openEvent(event)
                }
                Flow { // The events pinned in the calendar to count down to, capsules
                    id: countdowns
                    readonly property bool any: root.showEvents && CalendarService.countdowns.length > 0 // Not `visible`: that's off on the other pages
                    readonly property real space: any ? implicitHeight + 12 : 0
                    visible: any
                    anchors.bottom: parent.bottom
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: CalendarService.countdowns.slice(0, 4)
                        Rectangle {
                            id: countdown
                            required property var modelData
                            width: Math.min(countdownRow.implicitWidth + 24, parent.width)
                            height: 30
                            radius: 15
                            color: countdownArea.containsMouse ? Appearance.ink(0.1) : Appearance.ink(0.07)
                            border { width: 1; color: Appearance.ink(0.1) }
                            Row {
                                id: countdownRow
                                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                spacing: 6
                                MaterialSymbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "hourglass_top"
                                    iconSize: 15
                                    color: countdown.modelData.colour
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 220)
                                    elide: Text.ElideRight
                                    text: countdown.modelData.title
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer0
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: CalendarService.countdownText(countdown.modelData)
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtextGlass
                                }
                            }
                            MouseArea {
                                id: countdownArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    CalendarService.openOn(new Date(countdown.modelData.day));
                                    root.dismissed();
                                }
                            }
                        }
                    }
                }
            }

            // ═══════ Week and Month: made when first looked at, gone with the drawer ═══════
            ClockPage {
                clock: root
                name: "week"
                sourceComponent: ClockWeekPage { clock: root }
            }
            ClockPage {
                clock: root
                name: "month"
                sourceComponent: ClockMonthPage { clock: root }
            }
        }

        RowLayout { // The pages' names, the drawer's foot
            y: well.height + 8
            width: parent.width
            height: 34
            spacing: 3
            Repeater {
                model: root.pages
                ClockButton {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    symbol: modelData[1]
                    label: modelData[2]
                    main: root.page === modelData[0]
                    roundStart: index === 0
                    roundEnd: index === root.pages.length - 1
                    onClicked: root.show(modelData[0])
                }
            }
        }
    }

    // A side of the bar beside the dial: a disc, a big value, a caption and a bar with its ends named, now on it
    component SideStack: ColumnLayout {
        id: side
        property bool lit: false
        property color tone: root.accent
        property string glyph
        property string value
        property string suffix: ""
        property string caption
        property real textWidth: 120 // What shows of its half beside the dial
        property bool showBar: true
        property string lo
        property string hi
        property real at: -1 // Where now is along the bar (0–1), or none
        spacing: 2
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 26
            implicitHeight: 26
            radius: 13
            color: side.lit ? side.tone : Appearance.ink(0.12)
            MaterialSymbol {
                anchors.centerIn: parent
                text: side.glyph
                iconSize: 16
                fill: 1
                color: side.lit ? root.inkOn(side.tone) : Appearance.colors.colOnLayer0
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            spacing: 3
            StyledText {
                text: side.value
                font.pixelSize: 26
                font.family: Appearance.font.family.numbers
                font.variableAxes: Appearance.font.variableAxes.numbersLight
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                visible: side.suffix !== ""
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 5
                text: side.suffix
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtextGlass
            }
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: side.textWidth
            elide: Text.ElideRight
            text: side.caption
            font.pixelSize: Appearance.font.pixelSize.smallest
            fontSizeMode: Text.HorizontalFit // A long time left ("sunset in 2 h 40 min") a touch smaller, not cut off
            minimumPixelSize: 10
            font.weight: Font.DemiBold
            color: side.lit ? Appearance.readable(side.tone) : Appearance.colors.colOnLayer0 // A pale calendar's colour, on a light theme too
        }
        Item {
            visible: side.showBar
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 5
            implicitWidth: 88
            implicitHeight: 20
            StyledText {
                anchors { left: parent.left; top: parent.top }
                text: side.lo
                font.pixelSize: 11
                color: Appearance.colors.colSubtextGlass
            }
            StyledText {
                anchors { right: parent.right; top: parent.top }
                text: side.hi
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            Rectangle {
                id: track
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 5
                radius: 2.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: root.tint(0.3) }
                    GradientStop { position: 1; color: root.accent }
                }
            }
            Rectangle {
                visible: side.at >= 0
                x: track.width * Math.max(0, Math.min(1, side.at)) - width / 2
                anchors.verticalCenter: track.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: Appearance.colors.colInk
                border { width: 2; color: Appearance.colors.colLayer0 }
            }
        }
    }
}
