import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * The month (W1d): the days' names, then each day as a squircle with its events' names as bars in their calendars'
 * colours, a fine edge at their start; a long name on one day takes a second line rather than being cut. +N when more
 * than fit. Days gone by dimmed; today's number lit, the chosen day outlined, its number in the accent. The next
 * event's bar filled in its colour.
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

    Row { // The days' names
        id: dayNames
        anchors { left: grid.left; top: parent.top; topMargin: 12 }
        Repeater {
            model: 7
            StyledText {
                required property int index
                width: grid.cellWidth
                leftPadding: 10
                text: Qt.locale().dayName((root.weekStart + index) % 7, Locale.ShortFormat)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colSubtextGlass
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
                readonly property int more: root.weeks[Math.floor(index / 7)]?.more[index % 7] ?? 0
                width: grid.cellWidth
                height: grid.cellHeight
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.dayChosen(day)
                Rectangle {
                    anchors { fill: parent; margins: 2 }
                    radius: 12
                    opacity: cell.past && !cell.isPicked ? 0.5 : 1
                    color: cell.isPicked ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.92)
                        : cell.containsMouse ? Appearance.ink(0.07)
                        : cell.inMonth ? Appearance.ink(0.03) : "transparent"
                    border { width: cell.isPicked ? 1.5 : 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.2) }
                }
                Rectangle { // The day's number, lit today; the chosen day's in the accent
                    x: 7
                    y: 7
                    width: 24
                    height: 24
                    radius: 12
                    color: cell.isToday ? Appearance.colors.colPrimary : "transparent"
                    StyledText {
                        anchors.centerIn: parent
                        text: cell.day.getDate()
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: cell.isToday || cell.isPicked ? Font.Bold : Font.Medium
                        color: cell.isToday ? Appearance.colors.colOnPrimary
                            : cell.isPicked ? Appearance.colors.colPrimary
                            : cell.past ? Appearance.ink(0.35)
                            : cell.inMonth ? Appearance.colors.colOnLayer0 : Appearance.ink(0.3)
                    }
                }
                StyledText { // More than fit
                    visible: cell.more > 0
                    anchors { right: parent.right; rightMargin: 9; top: parent.top; topMargin: 11 }
                    text: "+" + cell.more
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
    }

    FontMetrics { id: barFont; font.family: Appearance.font.family.main; font.pixelSize: 11; font.weight: Font.DemiBold }
    function label(e, timed) { return (timed ? Qt.formatTime(new Date(e.start), Config.options.time.format.replace(/\s*AP$/i, "")) + " " : "") + e.title; }
    // A one-day bar whose name won't fit on one line: two lines
    function tall(e, a, b) {
        if (a !== b) return false;
        return barFont.advanceWidth(label(e, !e.allDay)) > grid.cellWidth - 12 - 18;
    }

    // Each week's events as bars over its days: one over several days is one bar across them (its ends square where
    // it goes on into the week before or after), each in the first lane free on all its days. A lane is as tall as its
    // tallest bar that week; lanes that don't fit under the days' numbers go to +N
    readonly property var weeks: {
        const list = CalendarService.shown;
        const room = grid.cellHeight - 38;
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
                const h = tallLane[l] ? 34 : 20;
                if (y + h > room) break;
                laneY.push(y);
                y += h + 3;
                fit++;
            }
            const bars = [], more = [0, 0, 0, 0, 0, 0, 0];
            for (const p of placed) {
                if (p.lane < fit) bars.push(Object.assign(p, { y: laneY[p.lane], h: tallLane[p.lane] && p.tall ? 34 : 20 }));
                else for (let d = p.a; d <= p.b; d++) more[d]++;
            }
            out.push({ bars: bars, more: more });
        }
        return out;
    }
    // Light or dark words on a filled bar, by how light its colour is
    function inkOn(c) { return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b > 0.6 ? "#1a1420" : "#ffffff"; }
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
                // Out of the month (the weeks either side), or gone by: dimmed as their days are
                readonly property bool outside: new Date(event.last).getMonth() !== root.month.getMonth()
                    && new Date(event.first).getMonth() !== root.month.getMonth()
                readonly property bool past: event.last < root.today.getTime()
                readonly property bool lit: root.nextEvent !== null && event.uid === root.nextEvent.uid && event.start === root.nextEvent.start
                x: modelData.a * grid.cellWidth + (modelData.before ? 0 : 6)
                y: modelData.row * grid.cellHeight + 35 + modelData.y
                width: (modelData.b - modelData.a + 1) * grid.cellWidth - (modelData.before ? 0 : 6) - (modelData.after ? 0 : 6)
                height: modelData.h
                opacity: outside || past ? 0.45 : 1
                // One day and a time: its edge, its time and name, no fill. Else a glass capsule in its calendar's colour (a
                // rim, a glint along its top, a fine edge at its start), its ends square where it goes on into the week
                // before or after. The next event: filled. Waiting to be sent: its edge hollow, its fill fainter
                readonly property bool timed: !event.allDay && modelData.a === modelData.b
                readonly property color colour: event.colour
                clip: modelData.before || modelData.after
                Rectangle {
                    visible: !bar.timed || bar.lit
                    anchors.fill: parent
                    // Square where it goes on: wider than the bar on that side, cut off by the clip
                    anchors.leftMargin: bar.modelData.before ? -12 : 0
                    anchors.rightMargin: bar.modelData.after ? -12 : 0
                    radius: Math.min(height / 2, 10)
                    color: bar.lit ? bar.colour : ColorUtils.transparentize(bar.colour, bar.event.waiting ? 0.88 : 0.74)
                    border { width: 1; color: bar.lit ? bar.colour : ColorUtils.transparentize(bar.colour, 0.45) }
                    Rectangle { // A glint along its top, as the glass pieces'
                        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: parent.radius; rightMargin: parent.radius; topMargin: 1 }
                        height: 1
                        color: Appearance.ink(0.18)
                    }
                }
                Rectangle { // The edge at its start: its colour (lit on a capsule); hollow while it waits
                    id: edge
                    visible: !bar.modelData.before
                    x: 4
                    y: 4
                    width: 3
                    height: parent.height - 8
                    radius: 1.5
                    color: bar.event.waiting ? "transparent" : bar.lit ? root.inkOn(bar.colour) : bar.colour
                    border { width: bar.event.waiting ? 1 : 0; color: bar.colour }
                }
                StyledText {
                    x: edge.visible ? 12 : 8
                    width: parent.width - x - 6
                    anchors.verticalCenter: parent.verticalCenter
                    wrapMode: bar.modelData.h > 20 ? Text.Wrap : Text.NoWrap
                    maximumLineCount: bar.modelData.h > 20 ? 2 : 1
                    lineHeight: 0.92
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: (bar.timed ? `<font color="${bar.lit ? root.inkOn(bar.colour) : Appearance.colors.colSubtextGlass}">${Qt.formatTime(new Date(bar.event.start), Config.options.time.format.replace(/\s*AP$/i, ""))}</font> ` : "")
                        + bar.event.title.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                    font.pixelSize: 11
                    font.weight: bar.timed && !bar.lit ? Font.Medium : Font.DemiBold
                    color: bar.lit ? root.inkOn(bar.colour) : Appearance.colors.colOnLayer0
                }
            }
        }
    }
}
