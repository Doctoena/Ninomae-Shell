import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * The month (K1b): its name and ‹ › at the top, then each day as a squircle with its events' names as small bars in
 * their calendars' colours (all day ones fuller), +N when more than fit. Today's number lit, the chosen day outlined.
 * Your calendars at the foot as chips: one clicked hides or shows its events.
 */
Item {
    id: root
    property var month
    property var picked
    property var today
    property var gridStart
    property int rows: 5
    property int weekStart: 1
    signal dayChosen(var day)
    signal monthStepped(int step)

    Item { // Its name, ‹ ›
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 50
        StyledText {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDate(root.month, "MMMM yyyy")
            font.pixelSize: Appearance.font.pixelSize.large
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        Rectangle { // The arrows in one glass piece, as the wallpaper carousel's
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            implicitWidth: arrows.implicitWidth + 10
            implicitHeight: 38
            radius: 19
            color: Appearance.colors.colGlassOverArt
            border { width: 1; color: Appearance.ink(0.14) }
            Row {
                id: arrows
                anchors.centerIn: parent
                spacing: 8
                ArrowButton { symbol: "chevron_left"; onClicked: root.monthStepped(-1) }
                ArrowButton { symbol: "chevron_right"; onClicked: root.monthStepped(1) }
            }
        }
    }

    Row { // The days' names
        id: dayNames
        anchors { left: grid.left; top: head.bottom }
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
        readonly property real cellHeight: Math.floor((chips.y - 10 - y) / root.rows)
        // How many events' bars fit under a day's number
        readonly property int bars: Math.max(0, Math.floor((cellHeight - 36) / 23))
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
                readonly property int more: root.weeks[Math.floor(index / 7)]?.more[index % 7] ?? 0
                width: grid.cellWidth
                height: grid.cellHeight
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.dayChosen(day)
                Rectangle {
                    anchors { fill: parent; margins: 2 }
                    radius: 12
                    color: cell.isPicked ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86)
                        : cell.containsMouse ? Appearance.ink(0.07)
                        : cell.inMonth ? Appearance.ink(0.03) : "transparent"
                    border { width: cell.isPicked ? 1 : 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6) }
                }
                Rectangle { // The day's number, lit today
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
                        font.weight: cell.isToday ? Font.Bold : Font.Medium
                        color: cell.isToday ? Appearance.colors.colOnPrimary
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

    // Each week's events as bars over its days: one over several days is one bar across them (its ends square where
    // it goes on into the week before or after), each in the first lane free on all its days
    readonly property var weeks: {
        const list = CalendarService.shown;
        const out = [];
        for (let r = 0; r < rows; r++) {
            const start = new Date(gridStart.getFullYear(), gridStart.getMonth(), gridStart.getDate() + r * 7).getTime();
            const end = new Date(gridStart.getFullYear(), gridStart.getMonth(), gridStart.getDate() + r * 7 + 6).getTime();
            const lanes = [], bars = [], more = [0, 0, 0, 0, 0, 0, 0];
            for (const e of list) {
                if (e.last < start || e.first > end) continue;
                const a = Math.max(0, Math.round((e.first - start) / 86400000));
                const b = Math.min(6, Math.round((e.last - start) / 86400000));
                let lane = 0;
                while (lanes[lane] && lanes[lane].slice(a, b + 1).some(busy => busy)) lane++;
                if (!lanes[lane]) lanes[lane] = [false, false, false, false, false, false, false];
                for (let d = a; d <= b; d++) lanes[lane][d] = true;
                if (lane < grid.bars) bars.push({ event: e, row: r, a: a, b: b, lane: lane, before: e.first < start, after: e.last > end });
                else for (let d = a; d <= b; d++) more[d]++;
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
                // Out of the month (the weeks either side), dimmed as their days are
                readonly property bool outside: new Date(event.last).getMonth() !== root.month.getMonth()
                    && new Date(event.first).getMonth() !== root.month.getMonth()
                x: modelData.a * grid.cellWidth + (modelData.before ? 0 : 6)
                y: modelData.row * grid.cellHeight + 35 + modelData.lane * 23
                width: (modelData.b - modelData.a + 1) * grid.cellWidth - (modelData.before ? 0 : 6) - (modelData.after ? 0 : 6)
                height: 20
                opacity: outside ? 0.5 : 1
                // One day and a time: a dot, its time and name, no fill. Else a glass capsule in its calendar's colour (a rim, a
                // glint along its top, a lit dot at its start), its ends square where it goes on into the week before or after.
                // Waiting to be sent: its dot hollow, its fill fainter
                readonly property bool timed: !event.allDay && modelData.a === modelData.b
                readonly property color colour: event.colour
                clip: modelData.before || modelData.after
                Rectangle {
                    id: capsule
                    visible: !bar.timed
                    anchors.fill: parent
                    // Square where it goes on: wider than the bar on that side, cut off by the clip
                    anchors.leftMargin: bar.modelData.before ? -12 : 0
                    anchors.rightMargin: bar.modelData.after ? -12 : 0
                    radius: height / 2
                    color: ColorUtils.transparentize(bar.colour, bar.event.waiting ? 0.84 : 0.62)
                    border { width: 1; color: ColorUtils.transparentize(bar.colour, 0.35) }
                    Rectangle { // A glint along its top, as the glass pieces'
                        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: parent.radius; rightMargin: parent.radius; topMargin: 1 }
                        height: 1
                        color: Appearance.ink(0.18)
                    }
                }
                Rectangle { // The dot: a time's in its colour, a bar's lit at its start
                    id: dot
                    visible: bar.timed || !bar.modelData.before
                    x: bar.timed ? 4 : 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    radius: 4
                    color: bar.event.waiting ? "transparent" : bar.timed ? bar.colour : Qt.lighter(bar.colour, 1.35)
                    border { width: bar.timed && !bar.event.waiting ? 0 : 1.5; color: bar.event.waiting ? Qt.lighter(bar.colour, 1.35) : Appearance.ink(0.35) }
                }
                StyledText {
                    x: dot.visible ? (bar.timed ? 16 : 18) : 8
                    width: parent.width - x - 6
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: (bar.timed ? `<font color="${Appearance.colors.colSubtextGlass}">${Qt.formatTime(new Date(bar.event.start), Config.options.time.format.replace(/\s*AP$/i, ""))}</font> ` : "")
                        + bar.event.title.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                    font.pixelSize: 11
                    font.weight: bar.timed ? Font.Medium : Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
            }
        }
    }

    Row { // Your calendars: clicked, hidden or shown
        id: chips
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
        visible: CalendarService.calendars.length > 1 // One alone has nothing to show or hide
        height: visible ? 28 : 0
        spacing: 6
        Repeater {
            model: CalendarService.calendars
            RippleButton {
                id: chip
                required property var modelData
                readonly property bool off: CalendarService.hidden.includes(modelData.href)
                readonly property color colour: CalendarService.colourOf(modelData.href)
                implicitHeight: 28
                implicitWidth: chipRow.implicitWidth + 22
                buttonRadius: 14
                colBackground: off ? "transparent" : Appearance.ink(0.06)
                colBackgroundHover: Appearance.ink(0.12)
                colRipple: Appearance.ink(0.16)
                onClicked: CalendarService.setShown(modelData.href, off)
                Rectangle { // Its rim
                    anchors.fill: parent
                    radius: 14
                    color: "transparent"
                    border { width: 1; color: Appearance.ink(chip.off ? 0.12 : 0.08) }
                }
                contentItem: Item {
                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: chip.off ? "transparent" : chip.colour
                            border { width: 1.5; color: chip.colour }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: chip.off ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
                        }
                    }
                }
            }
        }
    }

    component ArrowButton: RippleButton { // A round arrow in the glass piece, its glyph's ink centred
        id: arrow
        property string symbol
        implicitWidth: 28
        implicitHeight: 28
        buttonRadius: 14
        colBackground: Appearance.ink(0.1)
        colBackgroundHover: Appearance.ink(0.18)
        colRipple: Appearance.ink(0.24)
        padding: 0
        contentItem: Item {
            id: arrowBox
            TextMetrics { id: ink; font: glyph.font; text: glyph.text }
            MaterialSymbol {
                id: glyph
                x: Math.round((arrowBox.width - ink.tightBoundingRect.width) / 2 - ink.tightBoundingRect.x)
                anchors.verticalCenter: parent.verticalCenter
                text: arrow.symbol
                iconSize: 20
                color: Appearance.colors.colOnLayer0
            }
        }
    }
}
