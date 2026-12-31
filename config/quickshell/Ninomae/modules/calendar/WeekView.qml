import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * The week: a tile a day on top (its number, its name or Today, how many events or Free; today's lit, the chosen
 * day outlined), the all-day events as the month's bars in a strip under them, then the hours, 7 AM to 10 PM (wider
 * for an event outside them), every event a block from its start to its end in its calendar's colour. Overlapping
 * ones cascade: the later one over the earlier, set in, so both names show. Time gone by is shaded; now is a faint
 * line across the week and the accent across today, its time in the gutter.
 *
 * An event clicked opens its card beside it (the rest dimmed): when, how long until, where, its calendar, reminders,
 * notes, then Edit | Move | Delete and Duplicate, as the day list's. A free slot under the pointer offers + New event
 * there (an hour); dragging down from it makes it longer.
 */
Item {
    id: root
    property var first // The week's first day
    property var picked
    property var today
    property real now
    property var nextEvent: null
    property string untilText: ""
    signal dayChosen(var day)
    signal addAt(var day, int startMinutes, int endMinutes)
    signal editClicked(var event)
    signal duplicateClicked(var event)

    // The event whose card is open (keyOf), one at a time; Delete armed; Move open
    property string opened: ""
    property var openedEvent: null
    property string armed: ""
    property bool moving: false
    function keyOf(e) { return e ? `${e.calendar}|${e.uid}|${e.start}` : ""; }
    function open(e) {
        const k = keyOf(e);
        armed = "";
        moving = false;
        if (opened === k) { close(); return; }
        opened = k;
        openedEvent = e;
    }
    function close() { opened = ""; openedEvent = null; armed = ""; moving = false; }
    onFirstChanged: close()
    // Synced or changed: the open one as it is now, or closed when it's gone
    Connections {
        target: CalendarService
        function onShownChanged() {
            if (root.opened === "") return;
            const e = CalendarService.shown.find(x => root.keyOf(x) === root.opened);
            if (e) root.openedEvent = e;
            else root.close();
        }
    }
    Timer { interval: 4000; running: root.armed !== ""; onTriggered: root.armed = "" }

    readonly property var days: { const out = []; for (let i = 0; i < 7; i++) out.push(new Date(first.getFullYear(), first.getMonth(), first.getDate() + i)); return out; }
    readonly property real startMs: days[0].getTime()
    readonly property real endMs: days[6].getTime()
    readonly property int todayIndex: days.findIndex(d => CalendarService.sameDay(d, today))

    // All day (and over several days): bars in lanes over the days they cover
    readonly property var allDay: {
        const lanes = [], bars = [];
        for (const e of CalendarService.shown) {
            if (!(e.allDay || e.first !== e.last) || e.last < startMs || e.first > endMs) continue;
            const a = Math.max(0, Math.round((e.first - startMs) / 86400000));
            const b = Math.min(6, Math.round((e.last - startMs) / 86400000));
            let lane = 0;
            while (lanes[lane] && lanes[lane].slice(a, b + 1).some(x => x)) lane++;
            if (!lanes[lane]) lanes[lane] = [false, false, false, false, false, false, false];
            for (let i = a; i <= b; i++) lanes[lane][i] = true;
            bars.push({ event: e, a: a, b: b, lane: lane, before: e.first < startMs, after: e.last > endMs });
        }
        return { bars: bars, lanes: lanes.length };
    }
    // Each day's timed ones, a column each among those it overlaps
    readonly property var timed: {
        const out = [];
        for (const day of days) {
            const t = day.getTime();
            const list = CalendarService.shown.filter(e => !e.allDay && e.first === e.last && e.first === t);
            const placed = [];
            let group = [], groupEnd = 0;
            for (const e of list) {
                if (group.length && e.start >= groupEnd) group = [];
                const used = group.filter(p => p.event.end > e.start).map(p => p.col);
                let col = 0;
                while (used.includes(col)) col++;
                const p = { event: e, col: col, day: out.length };
                group.push(p);
                placed.push(p);
                groupEnd = Math.max(groupEnd, e.end);
            }
            out.push(placed);
        }
        return out;
    }
    readonly property var blocks: timed.reduce((all, day) => all.concat(day), [])
    // The hours shown: 7 AM to 10 PM, wider for an event outside them
    readonly property int fromHour: blocks.reduce((h, p) => Math.min(h, new Date(p.event.start).getHours()), 7)
    readonly property int toHour: Math.min(24, blocks.reduce((h, p) => { const e = new Date(p.event.end); return Math.max(h, e.getHours() + (e.getMinutes() ? 1 : 0) || 24); }, 22))
    function hourOf(ms) { const x = new Date(ms); return x.getHours() + x.getMinutes() / 60; }
    function endHour(e) { return e.end - e.first >= 86400000 ? 24 : hourOf(e.end); } // Ending at midnight: 24
    function hourLabel(h) { return Qt.formatTime(new Date(2000, 0, 1, h % 24), /AP/i.test(Config.options.time.format) ? "h AP" : "HH:mm"); }
    function time(ms) { return Qt.formatTime(new Date(ms), Config.options.time.format); }
    readonly property bool twelve: /AP/i.test(Config.options.time.format)
    function hm(ms) { const d = new Date(ms); return d.getMinutes() ? `${d.getHours() % 12 || 12}:${String(d.getMinutes()).padStart(2, "0")}` : `${d.getHours() % 12 || 12}`; }
    function ap(ms) { return new Date(ms).getHours() < 12 ? "AM" : "PM"; }
    function range(s, e) { // "7 – 9 PM", "11:30 AM – 1 PM"; a 24 hour clock as it is
        if (!twelve) return `${time(s)} – ${time(e)}`;
        return ap(s) === ap(e) ? `${hm(s)} – ${hm(e)} ${ap(e)}` : `${hm(s)} ${ap(s)} – ${hm(e)} ${ap(e)}`;
    }

    readonly property real gutter: 58
    readonly property real colW: (width - gutter - 12) / 7
    readonly property real headH: 62
    readonly property real stripTop: 10 + headH + 6
    readonly property real stripH: Math.max(1, allDay.lanes) * 25 + 6
    readonly property real gridTop: stripTop + stripH + 6
    readonly property real hourH: (height - gridTop - 10) / (toHour - fromHour)
    readonly property real nowH: hourOf(now)
    function yOf(h) { return gridTop + (h - fromHour) * hourH; }

    // A tile a day
    Repeater {
        model: 7
        MouseArea {
            id: head
            required property int index
            readonly property var day: root.days[index]
            readonly property bool isToday: index === root.todayIndex
            readonly property bool isPicked: CalendarService.sameDay(day, root.picked)
            readonly property bool past: day < root.today
            readonly property int count: { CalendarService.byDay; return CalendarService.eventsOn(day).length; }
            x: root.gutter + index * root.colW + 3
            y: 10
            width: root.colW - 6
            height: root.headH
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.dayChosen(day)
            Rectangle {
                anchors.fill: parent
                radius: 14
                color: head.isToday ? Appearance.colors.colPrimary : Appearance.ink(head.containsMouse ? 0.08 : 0.045)
                border {
                    width: head.isPicked && !head.isToday ? 1.5 : 1
                    color: head.isToday ? ColorUtils.transparentize("white", 0.82) : head.isPicked ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.2)
                        : ColorUtils.transparentize(Appearance.colors.colInk, head.containsMouse ? 0.8 : 0.9)
                }
            }
            DayWeather { // The forecast at its right end, when there's room beside the name
                id: headWeather
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                day: head.day
                colour: head.isToday ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                visible: forecast !== null && head.width >= 150
            }
            Row {
                x: 12
                width: parent.width - 20 - (headWeather.visible ? headWeather.width + 6 : 0)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                StyledText {
                    id: dayNumber
                    anchors.verticalCenter: parent.verticalCenter
                    text: head.day.getDate()
                    font.pixelSize: 26
                    font.weight: Font.Bold
                    color: head.isToday ? Appearance.colors.colOnPrimary : head.isPicked ? Appearance.colors.colPrimary
                        : head.past ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - dayNumber.width - 10
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: head.isToday ? Translation.tr("Today") : Qt.locale().dayName(head.day.getDay(), root.colW > 150 ? Locale.LongFormat : Locale.ShortFormat)
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: head.isToday ? Appearance.colors.colOnPrimary : head.past ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: head.count === 0 ? Translation.tr("Free") : head.count === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(head.count)
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: head.isToday ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.25) : Appearance.colors.colSubtextGlass
                    }
                }
            }
        }
    }

    // All day
    StyledText {
        x: 6
        y: root.stripTop + root.stripH / 2 - height / 2
        width: root.gutter - 12
        horizontalAlignment: Text.AlignRight
        text: Translation.tr("All day")
        font.pixelSize: Appearance.font.pixelSize.smallest
        color: Appearance.colors.colSubtextGlass
    }
    Rectangle {
        x: root.gutter
        y: root.stripTop
        width: root.colW * 7
        height: root.stripH
        radius: 10
        color: Appearance.ink(0.03)
        border { width: 1; color: Appearance.ink(0.08) }
    }
    Repeater {
        model: root.allDay.bars
        MouseArea {
            id: bar
            required property var modelData
            readonly property var event: modelData.event
            readonly property bool isOpen: root.opened === root.keyOf(event)
            x: root.gutter + modelData.a * root.colW + (modelData.before ? 0 : 3)
            y: root.stripTop + 3 + modelData.lane * 25
            width: (modelData.b - modelData.a + 1) * root.colW - (modelData.before ? 0 : 3) - (modelData.after ? 0 : 3)
            height: 22
            clip: modelData.before || modelData.after
            readonly property bool past: event.last < root.today.getTime()
            opacity: root.opened !== "" && !isOpen ? Appearance.fadeOff : 1
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.open(event)
            Rectangle { // Square where it goes on into the week before or after
                anchors { fill: parent; leftMargin: bar.modelData.before ? -14 : 0; rightMargin: bar.modelData.after ? -14 : 0 }
                radius: 7
                opacity: bar.past && !bar.isOpen ? Appearance.fadeOff : 1
                color: ColorUtils.transparentize(bar.event.colour, bar.isOpen ? 0.45 : bar.containsMouse ? 0.7 : bar.event.waiting ? 0.88 : 0.78)
            }
            Rectangle {
                visible: !bar.modelData.before
                width: 5
                height: parent.height
                radius: 2.5
                opacity: bar.past && !bar.isOpen ? Appearance.fadeOff : 1
                color: bar.event.waiting ? "transparent" : bar.event.colour
                border { width: bar.event.waiting ? 1 : 0; color: bar.event.colour }
            }
            MaterialSymbol {
                visible: bar.modelData.after
                anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter }
                text: "arrow_forward_ios"
                iconSize: 11
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                x: bar.modelData.before ? 8 : 11
                width: parent.width - x - (bar.modelData.after ? 16 : 6)
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: bar.event.label ?? bar.event.title
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: bar.past && !bar.isOpen ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
            }
        }
    }

    // The hours: a column a day (today washed, weekends a shade), gone by shaded, a line an hour
    Repeater {
        model: 7
        Rectangle {
            required property int index
            readonly property var day: root.days[index]
            x: root.gutter + index * root.colW + 1
            y: root.gridTop
            width: root.colW - 2
            height: root.hourH * (root.toHour - root.fromHour)
            radius: 10
            color: index === root.todayIndex ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.92)
                : Appearance.ink(day.getDay() === 0 || day.getDay() === 6 ? 0.015 : 0.03)
            border { width: 1; color: index === root.todayIndex ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55) : Appearance.ink(0.08) }
            Rectangle {
                readonly property bool gone: parent.day < root.today
                visible: gone || parent.index === root.todayIndex
                width: parent.width
                height: gone ? parent.height : Math.max(0, Math.min(parent.height, (root.nowH - root.fromHour) * root.hourH))
                radius: 10
                color: Qt.rgba(0, 0, 0, 0.3)
            }
        }
    }
    Repeater {
        model: root.toHour - root.fromHour + 1
        Item {
            required property int index
            y: root.gridTop + index * root.hourH
            width: root.width
            Rectangle {
                visible: index > 0 && index < root.toHour - root.fromHour
                x: root.gutter
                width: root.colW * 7
                height: 1
                color: Appearance.ink(0.06)
            }
            StyledText {
                visible: index < root.toHour - root.fromHour && !(root.todayIndex >= 0 && Math.abs(root.fromHour + index - root.nowH) < 0.45)
                x: 6
                y: -height / 2
                width: root.gutter - 14
                horizontalAlignment: Text.AlignRight
                text: root.hourLabel(root.fromHour + index)
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtextGlass
            }
        }
    }

    // A free slot under the pointer: + New event there, an hour; dragged down, longer (half hours)
    MouseArea {
        id: slots
        x: root.gutter
        y: root.gridTop
        width: root.colW * 7
        height: root.hourH * (root.toHour - root.fromHour)
        hoverEnabled: true
        preventStealing: true
        readonly property int col: Math.max(0, Math.min(6, Math.floor(mouseX / root.colW)))
        readonly property int half: Math.max(0, Math.floor(mouseY / (root.hourH / 2))) // Half hours from fromHour
        property int startHalf: -1 // Pressed: where the drag started
        property int endHalf: -1
        readonly property int slotStart: startHalf >= 0 ? startHalf : Math.min(half, (root.toHour - root.fromHour) * 2 - 2)
        readonly property int slotEnd: startHalf >= 0 ? endHalf : slotStart + 2
        readonly property int slotCol: startHalf >= 0 ? pressedCol : col
        property int pressedCol: 0
        function minutes(h) { return root.fromHour * 60 + h * 30; }
        function free(c, a, b) { // Nothing timed in it, and not gone by
            const day = root.days[c];
            const s = new Date(day.getFullYear(), day.getMonth(), day.getDate(), 0, minutes(a)).getTime();
            const e = new Date(day.getFullYear(), day.getMonth(), day.getDate(), 0, minutes(b)).getTime();
            return s >= root.now - 30 * 60000 && !root.timed[c].some(p => p.event.start < e && p.event.end > s);
        }
        readonly property bool offering: CalendarService.writable.length > 0 && root.opened === ""
            && (pressed || (containsMouse && free(col, slotStart, slotEnd)))
        cursorShape: offering ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: mouse => {
            if (root.opened !== "" || !offering) return;
            pressedCol = col;
            startHalf = slotStart;
            endHalf = startHalf + 2;
        }
        onPositionChanged: mouse => {
            if (startHalf < 0) return;
            endHalf = Math.max(startHalf + 1, Math.min((root.toHour - root.fromHour) * 2, Math.ceil(mouseY / (root.hourH / 2))));
        }
        onReleased: {
            if (startHalf < 0) return;
            const a = startHalf, b = endHalf, c = pressedCol;
            startHalf = -1;
            root.addAt(root.days[c], minutes(a), minutes(b));
        }
        onClicked: if (root.opened !== "") root.close() // A click beside the open card closes it
    }
    Item {
        visible: slots.offering
        x: root.gutter + slots.slotCol * root.colW + 4
        y: root.gridTop + slots.slotStart * root.hourH / 2 + 1
        width: root.colW - 8
        height: (slots.slotEnd - slots.slotStart) * root.hourH / 2 - 2
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.85)
            border { width: 1.5; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.3) }
        }
        Row {
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "add"; iconSize: 16; color: Appearance.colors.colPrimary }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                StyledText {
                    text: Translation.tr("New event")
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    readonly property var day: root.days[slots.slotCol]
                    text: root.range(new Date(day.getFullYear(), day.getMonth(), day.getDate(), 0, slots.minutes(slots.slotStart)).getTime(),
                        new Date(day.getFullYear(), day.getMonth(), day.getDate(), 0, slots.minutes(slots.slotEnd)).getTime())
                    font.pixelSize: 11
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
    }

    // The events: blocks from start to end; overlapping ones cascade, the later over the earlier, set in
    Repeater {
        model: root.blocks
        MouseArea {
            id: block
            required property var modelData
            readonly property var event: modelData.event
            readonly property bool lit: root.nextEvent !== null && event.uid === root.nextEvent.uid && event.start === root.nextEvent.start
            readonly property bool isOpen: root.opened === root.keyOf(event)
            readonly property real inner: root.colW - 8
            readonly property real setIn: Math.min(inner * 0.3, 40)
            readonly property bool over: modelData.col > 0
            z: modelData.col + 1
            x: root.gutter + modelData.day * root.colW + 4 + modelData.col * setIn
            y: root.yOf(root.hourOf(event.start)) + 1
            width: inner - modelData.col * setIn
            height: Math.max(20, (root.endHour(event) - root.hourOf(event.start)) * root.hourH - 2)
            readonly property bool past: event.end <= root.now // Its colours quieter, its words still easy to read
            opacity: root.opened !== "" && !isOpen ? Appearance.fadeOff : 1
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.open(event)
            Rectangle { // Cascaded: a rim of the window's glass, standing it off the one under
                visible: block.over
                anchors { fill: parent; margins: -2 }
                radius: 10
                color: Appearance.colors.colWindowGlass
            }
            Rectangle {
                anchors.fill: parent
                radius: 8
                opacity: block.past && !block.over && !block.isOpen ? Appearance.fadeOff : 1
                color: block.isOpen ? ColorUtils.transparentize(block.event.colour, 0.35)
                    : block.over ? Qt.tint(Appearance.colors.colWindowGlass, ColorUtils.transparentize(block.event.colour, block.containsMouse ? 0.5 : 0.6))
                    : ColorUtils.transparentize(block.event.colour, block.lit ? 0.45 : block.containsMouse ? 0.65 : block.event.waiting ? 0.88 : 0.75)
                border { width: block.lit || block.isOpen ? 1.5 : 1; color: block.lit || block.isOpen ? block.event.colour : ColorUtils.transparentize(block.event.colour, 0.55) }
            }
            Rectangle { // Its colour; hollow while it waits to be sent
                width: 4
                height: parent.height
                radius: 2
                opacity: block.past && !block.isOpen ? Appearance.fadeOff : 1
                color: block.event.waiting ? "transparent" : block.event.colour
                border { width: block.event.waiting ? 1 : 0; color: block.event.colour }
            }
            Column {
                x: 10
                y: block.height > 30 ? 4 : (block.height - implicitHeight) / 2
                width: parent.width - 14
                spacing: 1
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    wrapMode: block.height > 50 ? Text.Wrap : Text.NoWrap
                    maximumLineCount: block.height > 50 ? 2 : 1
                    text: block.event.label ?? block.event.title
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: block.past && !block.isOpen ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
                }
                StyledText {
                    visible: block.height > 34
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.range(block.event.start, block.event.end)
                    font.pixelSize: 12
                    color: Appearance.colors.colSubtextGlass
                }
                StyledText {
                    visible: block.height > 70 && (block.event.place ?? "") !== ""
                    width: parent.width
                    elide: Text.ElideRight
                    text: block.event.place ?? ""
                    font.pixelSize: 11
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
    }

    // Now: faint across the week, the accent across today, its time in the gutter
    Item {
        visible: root.todayIndex >= 0 && root.nowH >= root.fromHour && root.nowH <= root.toHour
        y: root.yOf(root.nowH)
        z: 20
        Rectangle { x: root.gutter; width: root.colW * 7; height: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55) }
        Rectangle { x: root.gutter + root.todayIndex * root.colW; y: -1; width: root.colW; height: 2; color: Appearance.colors.colPrimary }
        Rectangle { x: root.gutter + root.todayIndex * root.colW - 5; y: -5; width: 10; height: 10; radius: 5; color: Appearance.colors.colPrimary }
        Rectangle {
            x: root.gutter - width - 8
            y: -9
            width: nowText.implicitWidth + 10
            height: 18
            radius: 9
            color: Appearance.colors.colPrimary
            StyledText {
                id: nowText
                anchors.centerIn: parent
                text: Qt.formatTime(new Date(root.now), root.twelve ? "h:mm" : "HH:mm")
                font.pixelSize: 11
                font.weight: Font.Bold
                color: Appearance.colors.colOnPrimary
            }
        }
    }

    // The open event's card, beside it (the other side near the edge); for an all-day one, under its bar
    Rectangle {
        id: card
        readonly property var event: root.openedEvent
        visible: !!event
        z: 30
        readonly property bool inStrip: !!event && (event.allDay || event.first !== event.last)
        readonly property int day: event ? Math.max(0, Math.min(6, Math.round((event.first - root.startMs) / 86400000))) : 0
        readonly property real edgeX: root.gutter + (day + 1) * root.colW
        x: inStrip ? Math.min(root.gutter + day * root.colW + 3, root.width - width - 10)
            : edgeX + 6 + width > root.width - 6 ? Math.max(6, edgeX - root.colW - width - 6) : edgeX + 6
        y: !event ? 0 : inStrip ? root.stripTop + root.stripH + 4
            : Math.max(root.gridTop, Math.min(root.yOf(root.hourOf(event.start)) - 12, root.height - height - 10))
        width: 372 // Edit | Move | Delete and Duplicate on one line
        height: cardCol.implicitHeight + 32
        radius: 18
        color: Appearance.colors.colLayer1
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent } // Clicks on it stay on it
        Rectangle { // Its calendar's colour along the top
            x: 18
            y: 0
            width: 44
            height: 4
            radius: 2
            color: card.event?.colour ?? "transparent"
        }
        Column {
            id: cardCol
            x: 18
            y: 16
            width: parent.width - 36
            spacing: 10
            Item {
                width: parent.width
                height: Math.max(titleCol.implicitHeight, 30)
                Column {
                    id: titleCol
                    width: parent.width - 40
                    spacing: 2
                    StyledText {
                        width: parent.width
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        text: card.event?.label ?? card.event?.title ?? ""
                        font.pixelSize: 18
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: card.event ? root.span(card.event) : ""
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                }
                RippleButton {
                    anchors.right: parent.right
                    implicitWidth: 30
                    implicitHeight: 30
                    buttonRadius: 15
                    padding: 0
                    colBackground: Appearance.ink(0.08)
                    colBackgroundHover: Appearance.colors.colWellRowActive
                    onClicked: root.close()
                    contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "close"; iconSize: 16; color: Appearance.colors.colOnSurfaceVariant }
                }
            }
            Row {
                spacing: 6
                Rectangle { // The next one: how long until
                    visible: !!card.event && root.nextEvent !== null && card.event.uid === root.nextEvent.uid && card.event.start === root.nextEvent.start
                    width: untilText.implicitWidth + 16
                    height: 22
                    radius: 11
                    color: Appearance.colors.colPrimary
                    StyledText {
                        id: untilText
                        anchors.centerIn: parent
                        text: root.untilText
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnPrimary
                    }
                }
                Rectangle { // Not on the server yet
                    visible: card.event?.waiting ?? false
                    width: waitText.implicitWidth + 16
                    height: 22
                    radius: 11
                    color: Appearance.ink(0.1)
                    StyledText {
                        id: waitText
                        anchors.centerIn: parent
                        text: Translation.tr("Waiting to send")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
            Rectangle { width: parent.width; height: 1; color: Appearance.ink(0.08) }
            Detail { symbol: "location_on"; text: card.event?.place ?? ""; url: CalendarService.placeUrl(card.event?.place) }
            Detail { symbol: "cake"; text: card.event?.born > 0 ? Translation.tr("Born in %1").arg(card.event.born) : "" }
            Detail {
                symbol: "calendar_today"
                text: card.event ? CalendarService.nameOf(card.event.calendar) + (CalendarService.calendars.find(c => c.href === card.event.calendar)?.readOnly ? " · " + Translation.tr("read only") : "") : ""
            }
            Detail { symbol: "notifications"; text: card.event ? root.alarmsText(card.event) : "" }
            Detail { symbol: "notes"; text: card.event?.notes ?? ""; maxLines: 6; links: true }
            Column { // The actions on two even rows: Edit | Move | Delete joined, then the rest (Join lit, Directions, Duplicate, Count down)
                visible: !!card.event
                width: parent.width
                spacing: 6
                Row {
                    visible: !!card.event && CalendarService.calendars.some(c => c.href === card.event.calendar && !c.readOnly)
                    id: changeRow
                    width: parent.width
                    spacing: 3
                    readonly property real w: (width - 6) / 3
                    ActionButton {
                        width: deleteButton.both ? (changeRow.width - 3) / 2 : changeRow.w
                        visible: !deleteButton.both
                        buttonRadiusRight: 4
                        symbol: "edit"
                        label: Translation.tr("Edit")
                        onClicked: { const e = card.event; root.close(); root.editClicked(e); }
                    }
                    ActionButton {
                        width: deleteButton.both ? (changeRow.width - 3) / 2 : changeRow.w
                        visible: !deleteButton.both
                        buttonRadiusLeft: 4
                        buttonRadiusRight: 4
                        active: root.moving
                        symbol: "event_upcoming"
                        label: Translation.tr("Move")
                        onClicked: root.moving = !root.moving
                    }
                    ActionButton { // Delete; clicked, armed: Delete it, or for one that repeats Just this one | Every repeat
                        id: deleteButton
                        width: both ? (changeRow.width - 3) / 2 : changeRow.w
                        readonly property bool sure: !!card.event && root.armed === root.keyOf(card.event)
                        readonly property bool both: sure && (card.event.repeats ?? false)
                        buttonRadiusLeft: both ? -1 : 4
                        buttonRadiusRight: both ? 4 : -1
                        danger: sure
                        symbol: "delete"
                        label: !sure ? Translation.tr("Delete") : both ? Translation.tr("Just this one") : Translation.tr("Delete it")
                        onClicked: {
                            if (!sure) { root.armed = root.keyOf(card.event); return; }
                            const e = card.event;
                            root.close();
                            CalendarService.remove(e, "one");
                        }
                    }
                    ActionButton {
                        width: (changeRow.width - 3) / 2
                        visible: deleteButton.both
                        buttonRadiusLeft: 4
                        danger: true
                        symbol: "event_repeat"
                        label: Translation.tr("Every repeat")
                        onClicked: {
                            const e = card.event;
                            root.close();
                            CalendarService.remove(e, "all");
                        }
                    }
                }
            Row { // The rest, as wide as each other
                id: moreRow
                width: parent.width
                spacing: 6
                readonly property real w: (width - 6 * (Math.max(1, visibleChildren.length) - 1)) / Math.max(1, visibleChildren.length)
                readonly property bool iconsOnly: visibleChildren.length > 3 // Four: their icons, named in a tooltip
                LitButton {
                    width: moreRow.w
                    readonly property string link: CalendarService.meetingLink(card.event)
                    visible: link !== ""
                    implicitHeight: 32 // As the capsules beside it
                    symbol: "videocam"
                    label: Translation.tr("Join")
                    onClicked: Qt.openUrlExternally(link)
                }
                ActionButton { // A place: the way there, in Maps
                    width: moreRow.w
                    iconsOnly: moreRow.iconsOnly
                    readonly property string link: CalendarService.directionsUrl(card.event?.place)
                    visible: link !== ""
                    symbol: "directions"
                    label: Translation.tr("Directions")
                    onClicked: Qt.openUrlExternally(link)
                }
                ActionButton {
                    width: moreRow.w
                    iconsOnly: moreRow.iconsOnly
                    visible: CalendarService.writable.length > 0
                    symbol: "content_copy"
                    label: Translation.tr("Duplicate")
                    onClicked: { const e = card.event; root.close(); root.duplicateClicked(e); }
                }
                ActionButton { // Pinned: counted down to in the header and the clock's drop-down
                    width: moreRow.w
                    iconsOnly: moreRow.iconsOnly
                    visible: !!card.event && card.event.last >= root.today.getTime()
                    active: CalendarService.isCountdown(card.event)
                    symbol: "hourglass_top"
                    label: active ? Translation.tr("Counting down") : Translation.tr("Count down")
                    onClicked: CalendarService.toggleCountdown(card.event)
                }
            }
            }
            Column { // Move: its new day
                visible: root.moving && !!card.event
                width: parent.width
                spacing: 4
                StyledText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: card.event?.repeats ? Translation.tr("Pick its new day. Only this day of the repeat moves") : Translation.tr("Pick its new day, its times stay")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
                Loader { // Built only while it's open
                    width: parent.width
                    active: parent.visible
                    sourceComponent: DayPicker {
                        chosen: new Date(card.event.first)
                        today: root.today
                        onPicked: day => root.moveTo(card.event, day)
                    }
                }
            }
        }
    }

    function moveTo(e, day) { // To that day, its times and length kept (one that repeats: that day only)
        const n = Math.round((day - new Date(e.first)) / 86400000);
        moving = false;
        if (n === 0) return;
        const shift = v => { const d = new Date(v); d.setDate(d.getDate() + n); return d; };
        const times = e.allDay ? { start: CalendarService.key(shift(CalendarService.dateOf(e.start))), end: CalendarService.key(shift(CalendarService.dateOf(e.end))) }
            : { start: shift(e.start).getTime(), end: shift(e.end).getTime() };
        close();
        CalendarService.edit(e, Object.assign({ title: e.title, place: e.place ?? "", allDay: e.allDay }, times), "one");
    }
    function span(e) { // Its dates and times in full, and how long
        const first = new Date(e.first), last = new Date(e.last);
        if (e.allDay) {
            const n = Math.round((e.last - e.first) / 86400000) + 1;
            return n === 1 ? Translation.tr("%1, all day").arg(Qt.formatDate(first, "dddd d MMMM"))
                : Translation.tr("%1 to %2 · %3 days").arg(Qt.formatDate(first, "ddd d")).arg(Qt.formatDate(last, "ddd d MMMM")).arg(n);
        }
        const length = CalendarService.soon(e.end - e.start);
        return e.first === e.last ? `${Qt.formatDate(first, "dddd d MMMM")}, ${range(e.start, e.end)} · ${length}`
            : `${Qt.formatDate(first, "ddd d")} ${time(e.start)} – ${Qt.formatDate(last, "ddd d MMMM")} ${time(e.end)} · ${length}`;
    }
    function alarmsText(e) { // "10 min before", "1 h before, 1 day before"
        const list = (e.alarms ?? (e.alarm >= 0 ? [e.alarm] : [])).slice().sort((a, b) => a - b);
        return list.map(m => m === 0 ? Translation.tr("When it starts")
            : m % 1440 === 0 ? (m === 1440 ? Translation.tr("1 day before") : Translation.tr("%1 days before").arg(m / 1440))
            : m % 60 === 0 ? Translation.tr("%1 h before").arg(m / 60)
            : Translation.tr("%1 min before").arg(m)).join(", ");
    }

    component ActionButton: RippleButtonWithIcon { // As the day list's: a glass capsule; `danger`, red; `active`, lit
        id: action
        property string symbol
        property string label
        property bool danger: false
        property bool active: false
        property bool iconsOnly: false // Short of room: the icon alone, its name in a tooltip
        implicitHeight: 32
        toggled: danger || active
        StyledToolTip { text: action.label; extraVisibleCondition: action.iconsOnly && action.hovered }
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
                visible: !action.iconsOnly
                anchors.verticalCenter: parent.verticalCenter
                text: action.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: action.danger ? Font.DemiBold : Font.Normal
                color: action.danger ? Appearance.colors.colOnError : Appearance.colors.colOnLayer1
            }
        } }
    }
    component Detail: Row { // A line of the details: `url` opens on a click on it, `links` makes links in it open
        id: detail
        property string symbol
        property string text
        property int maxLines: 2
        property string url: ""
        property bool links: false
        visible: text !== ""
        spacing: 10
        MaterialSymbol { text: detail.symbol; iconSize: 16; color: Appearance.colors.colSubtextGlass }
        StyledText {
            id: detailText
            width: detail.parent.width - 26
            wrapMode: Text.Wrap
            maximumLineCount: detail.maxLines
            elide: Text.ElideRight
            textFormat: detail.links ? Text.StyledText : Text.PlainText
            text: detail.links ? CalendarService.linked(detail.text) : detail.text
            linkColor: Appearance.colors.colPrimary
            font.pixelSize: Appearance.font.pixelSize.small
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
