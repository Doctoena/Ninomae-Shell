import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * The month: the days' names centred over their columns (today's in the accent), then the days, each of
 * the month a flat piece with a fine rim (fainter once gone by, none for the days either side): today tinted, its
 * number on a solid accent disc in a glow ring; the chosen day outlined, the day under the pointer washed.
 * Under the pointer, + adds an event on that day. Its events as bars in their calendars' colours (a solid block at the
 * start, a soft body; one with a time a quiet card, "8 AM Work"); one over several days is one bar across them, › where
 * it goes on into the next week. A long name on one day takes a second line rather than being cut; "+2 more" when more
 * than fit. Days gone by are quieter in their colours, their words still easy to read.
 */
Item {
    id: root
    property var month
    property var picked
    property var today
    property var gridStart
    property int rows: 5
    property int weekStart: 1
    property var nextEvent: null
    signal dayChosen(var day)
    signal addOn(var day)
    readonly property bool thisMonth: today.getMonth() === month.getMonth() && today.getFullYear() === month.getFullYear()

    Row { // The days' names
        id: dayNames
        anchors { left: grid.left; top: parent.top; topMargin: 12 }
        Repeater {
            model: 7
            StyledText {
                required property int index
                width: grid.cellWidth
                horizontalAlignment: Text.AlignHCenter
                readonly property int wd: (root.weekStart + index) % 7
                text: Qt.locale().dayName(wd, Locale.ShortFormat)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: root.thisMonth && wd === root.today.getDay() ? Appearance.colors.colPrimary
                    : Appearance.colors.colSubtextGlass
            }
        }
    }

    Grid {
        id: grid
        readonly property real cellWidth: Math.floor((root.width - 24) / 7)
        readonly property real cellHeight: Math.floor((root.height - 12 - y) / root.rows)
        anchors { horizontalCenter: parent.horizontalCenter; top: dayNames.bottom; topMargin: 6 }
        columns: 7
        Repeater {
            model: root.rows * 7
            MouseArea {
                id: cell
                required property int index
                readonly property var day: new Date(root.gridStart.getFullYear(), root.gridStart.getMonth(), root.gridStart.getDate() + index)
                readonly property bool inMonth: day.getMonth() === root.month.getMonth()
                readonly property bool isToday: CalendarService.sameDay(day, root.today)
                readonly property bool isPicked: CalendarService.sameDay(day, root.picked)
                readonly property bool past: day < root.today
                readonly property bool hot: containsMouse
                readonly property int more: root.weeks[Math.floor(index / 7)]?.more[index % 7] ?? 0
                width: grid.cellWidth
                height: grid.cellHeight
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.dayChosen(day)
                Rectangle { // A flat piece a day of the month, none for the days either side
                    visible: cell.inMonth
                    anchors { fill: parent; margins: 3 }
                    radius: 12
                    color: Appearance.ink(cell.past ? 0.04 : 0.075)
                    border { width: 1; color: Appearance.ink(cell.past ? 0.06 : 0.11) }
                }
                Rectangle { // No tile a day: today tinted, the chosen day outlined, the one under the pointer washed
                    visible: cell.isToday || cell.isPicked || cell.hot
                    anchors { fill: parent; margins: 3 }
                    radius: 12
                    color: cell.isToday ? ColorUtils.transparentize(Appearance.colors.colPrimary, cell.hot ? 0.84 : 0.9)
                        : Appearance.ink(cell.hot ? 0.05 : 0)
                    border { // Today's tint rimmed in the accent too
                        width: cell.isPicked && !cell.isToday ? 1.5 : cell.isToday ? 1 : 0
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, cell.isToday ? 0.6 : 0.35)
                    }
                }
                Rectangle { // The day's number: today's on a solid accent disc in a glow ring, the chosen day's in the accent
                    x: 7
                    y: 7
                    width: 26
                    height: 26
                    radius: 13
                    color: cell.isToday ? Appearance.colors.colPrimary : "transparent"
                    Rectangle {
                        visible: cell.isToday
                        z: -1
                        anchors { fill: parent; margins: -3 }
                        radius: width / 2
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78)
                    }
                    StyledText {
                        anchors.centerIn: parent
                        text: cell.day.getDate()
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: cell.isToday || cell.isPicked ? Font.Bold : Font.Medium
                        color: cell.isToday ? Appearance.colors.colOnPrimary
                            : cell.isPicked ? Appearance.colors.colPrimary
                            : cell.past ? Appearance.colors.colSubtextGlass
                            : cell.inMonth ? Appearance.colors.colOnLayer0 : Appearance.colors.colFaded
                    }
                }
                RippleButton { // Under the pointer: add an event that day
                    visible: cell.hot && CalendarService.writable.length > 0 && !cell.past
                    anchors { right: parent.right; rightMargin: 6; top: parent.top; topMargin: 6 }
                    implicitWidth: 26
                    implicitHeight: 26
                    buttonRadius: 13
                    padding: 0
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    colRipple: Appearance.colors.colPrimaryActive
                    onClicked: root.addOn(cell.day)
                    contentItem: Item { // A + drawn, not the symbol font's: that one sits up and left of centre at this size
                        Rectangle { anchors.centerIn: parent; width: 12; height: 2; radius: 1; color: Appearance.colors.colOnPrimary }
                        Rectangle { anchors.centerIn: parent; width: 2; height: 12; radius: 1; color: Appearance.colors.colOnPrimary }
                    }
                }
                Rectangle { // More than fit: a small capsule
                    id: moreChip
                    visible: cell.more > 0 && !cell.hot
                    anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 10 }
                    width: moreText.implicitWidth + 12
                    height: 18
                    radius: 9
                    color: Appearance.ink(0.1)
                    StyledText {
                        id: moreText
                        anchors.centerIn: parent
                        text: Translation.tr("+%1 more").arg(cell.more)
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                }
                DayWeather { // The forecast, left of what's in the corner; none when there's no room beside the number
                    readonly property real corner: cell.hot && !cell.past ? 38 : moreChip.visible ? moreChip.width + 14 : 8
                    anchors { right: parent.right; rightMargin: corner; top: parent.top; topMargin: 11 }
                    day: cell.day
                    colour: Appearance.colors.colSubtextGlass
                    visible: forecast !== null && cell.width - corner - width >= 42
                }
            }
        }
    }

    readonly property int barHeight: 24
    readonly property int tallBar: 38 // Its name on two lines
    FontMetrics { id: barFont; font.family: Appearance.font.family.main; font.pixelSize: 13; font.weight: Font.DemiBold }
    function short(ms) { return Qt.formatTime(new Date(ms), new Date(ms).getMinutes() || !/AP/i.test(Config.options.time.format) ? Config.options.time.format : "h AP"); } // "8 AM", "2:30 PM"
    function label(e, timed) { return (timed ? root.short(e.start) + " " : "") + (e.label ?? e.title); }
    // A one-day bar whose name won't fit on one line: two lines
    function tall(e, a, b) {
        if (a !== b) return false;
        return barFont.advanceWidth(label(e, !e.allDay)) > grid.cellWidth - 12 - 17;
    }

    // Each week's events as bars over its days: one over several days is one bar across them (its ends square where
    // it goes on into the week before or after), each in the first lane free on all its days. A lane is as tall as its
    // tallest bar that week; lanes that don't fit under the days' numbers go to +N
    readonly property var weeks: {
        const list = CalendarService.shown;
        const room = grid.cellHeight - 41;
        const out = [];
        for (let r = 0; r < rows; r++) {
            const start = new Date(gridStart.getFullYear(), gridStart.getMonth(), gridStart.getDate() + r * 7).getTime();
            const end = new Date(gridStart.getFullYear(), gridStart.getMonth(), gridStart.getDate() + r * 7 + 6).getTime();
            const lanes = [], placed = [], tallLane = [];
            for (const e of list) {
                if (e.last < start || e.first > end) continue;
                const a = Math.max(0, Math.round((e.first - start) / 86400000));
                const b = Math.min(6, Math.round((e.last - start) / 86400000));
                let lane = 0;
                while (lanes[lane] && lanes[lane].slice(a, b + 1).some(busy => busy)) lane++;
                if (!lanes[lane]) lanes[lane] = [false, false, false, false, false, false, false];
                for (let d = a; d <= b; d++) lanes[lane][d] = true;
                const isTall = tall(e, a, b);
                if (isTall) tallLane[lane] = true;
                placed.push({ event: e, row: r, a: a, b: b, lane: lane, tall: isTall, before: e.first < start, after: e.last > end });
            }
            // Where each lane starts, and how many fit
            const laneY = [];
            let y = 0, fit = 0;
            for (let l = 0; l < lanes.length; l++) {
                const h = tallLane[l] ? root.tallBar : root.barHeight;
                if (y + h > room) break;
                laneY.push(y);
                y += h + 3;
                fit++;
            }
            const bars = [], more = [0, 0, 0, 0, 0, 0, 0];
            for (const p of placed) {
                if (p.lane < fit) bars.push(Object.assign(p, { y: laneY[p.lane], h: tallLane[p.lane] && p.tall ? root.tallBar : root.barHeight }));
                else for (let d = p.a; d <= p.b; d++) more[d]++;
            }
            out.push({ bars: bars, more: more });
        }
        return out;
    }
    Item {
        x: grid.x
        y: grid.y
        width: grid.width
        height: grid.height
        Repeater {
            model: root.weeks.reduce((all, week) => all.concat(week.bars), [])
            Item {
                id: bar
                required property var modelData
                readonly property var event: modelData.event
                // Out of the month (the weeks either side), or gone by: quieter
                readonly property bool outside: new Date(event.last).getMonth() !== root.month.getMonth()
                    && new Date(event.first).getMonth() !== root.month.getMonth()
                readonly property bool past: event.last < root.today.getTime()
                readonly property bool lit: root.nextEvent !== null && event.uid === root.nextEvent.uid && event.start === root.nextEvent.start
                // A solid block of its calendar's colour at its start and a soft body in it; one day with a time, a
                // quiet card with the block. Its ends square where it goes on into the week before or after (› at its end).
                // The next event's body stronger. Waiting to be sent: its block hollow
                readonly property bool timed: !event.allDay && modelData.a === modelData.b
                readonly property color colour: event.colour
                x: modelData.a * grid.cellWidth + (modelData.before ? 0 : 6)
                y: modelData.row * grid.cellHeight + 38 + modelData.y
                width: (modelData.b - modelData.a + 1) * grid.cellWidth - (modelData.before ? 0 : 6) - (modelData.after ? 0 : 6)
                height: modelData.h
                readonly property real fade: outside || past ? Appearance.fadeOff : 1 // Its colours only, never its words
                clip: modelData.before || modelData.after
                Rectangle { // Its body: square where it goes on (wider than the bar on that side, cut off by the clip)
                    anchors.fill: parent
                    anchors.leftMargin: bar.modelData.before ? -14 : 0
                    anchors.rightMargin: bar.modelData.after ? -14 : 0
                    opacity: bar.fade
                    radius: 7
                    color: bar.timed ? (bar.lit ? ColorUtils.transparentize(bar.colour, 0.6) : Appearance.ink(0.08))
                        : ColorUtils.transparentize(bar.colour, bar.lit ? 0.45 : bar.event.waiting ? 0.88 : 0.7)
                    // A fine rim: in its calendar's colour, light on a timed one's quiet card
                    border {
                        width: 1
                        color: bar.timed && !bar.lit ? ColorUtils.transparentize(Appearance.colors.colInk, 0.88)
                            : ColorUtils.transparentize(bar.colour, bar.lit ? 0.2 : 0.55)
                    }
                }
                Rectangle { // Its block
                    visible: !bar.modelData.before
                    width: 5
                    height: parent.height
                    radius: 2.5
                    opacity: bar.fade
                    color: bar.event.waiting ? "transparent" : bar.colour
                    border { width: bar.event.waiting ? 1 : 0; color: bar.colour }
                }
                MaterialSymbol { // Goes on into the next week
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
                    wrapMode: bar.modelData.h > root.barHeight ? Text.Wrap : Text.NoWrap
                    maximumLineCount: bar.modelData.h > root.barHeight ? 2 : 1
                    lineHeight: 0.92
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: (bar.timed ? `<font color="${Appearance.colors.colSubtextGlass}">${root.short(bar.event.start)}</font> ` : "")
                        + (bar.event.label ?? bar.event.title).replace(/&/g, "&amp;").replace(/</g, "&lt;")
                    font.pixelSize: 13
                    font.weight: bar.timed && !bar.lit ? Font.Medium : Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
            }
        }
    }
}
