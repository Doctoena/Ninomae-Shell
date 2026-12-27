import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

// The clock drawer's month: its name (a click comes back to this one) and how much is on, ‹ › and Add over the days.
// Under each day with events a line of its hours, 6 to midnight, the events where they fall, all day ones along the whole
// of it. Today is the solid number, the chosen day has a rim, this week is lit. A click chooses a day: the header above
// and the three lines under the month are then its, filled up with what's coming. A year either way. `clock`: the drawer
Item {
    id: root
    required property var clock
    readonly property date today: new Date(clock.dayStartMs)
    property date month: new Date(clock.chosen.getFullYear(), clock.chosen.getMonth(), 1)
    readonly property int off: clock.monthsOff
    readonly property int weekStart: Config.options.calendar.weekStart
    readonly property int lead: (month.getDay() - weekStart + 7) % 7 // Days of the month before on its first row
    readonly property int days: new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate()
    readonly property int rows: Math.ceil((lead + days) / 7)
    function dayAt(i) { return new Date(month.getFullYear(), month.getMonth(), 1 - lead + i); }
    function load() { if (clock.hasEvents) CalendarService.loadAlso(dayAt(0), dayAt(rows * 7)); }
    property real shownMonth: month.getTime() // The one before, as it changes
    onMonthChanged: {
        slide.from = month.getTime() > shownMonth ? 28 : -28;
        shownMonth = month.getTime();
        arrive.restart();
        load();
    }
    ParallelAnimation { // The days come in from the side they're on
        id: arrive
        NumberAnimation { id: slide; target: grid; property: "x"; to: 6; duration: Appearance.durations.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel }
        NumberAnimation { target: grid; property: "opacity"; from: 0; to: 1; duration: Appearance.durations.quick }
    }
    Component.onCompleted: load()
    Connections { // The chosen day's month
        target: root.clock
        function onChosenMsChanged() {
            const c = root.clock.chosen;
            if (c.getMonth() !== root.month.getMonth() || c.getFullYear() !== root.month.getFullYear()) root.month = new Date(c.getFullYear(), c.getMonth(), 1);
        }
    }

    readonly property var chosenEvents: clock.hasEvents ? CalendarService.eventsOn(clock.chosen) : []
    readonly property bool here: CalendarService.isHere(clock.chosen)
    readonly property int lines: 3
    // The first events after the chosen day (after today, for one gone by), to fill the lines under the month
    readonly property var coming: {
        const list = [], from = new Date(Math.max(clock.chosenMs, clock.dayStartMs));
        if (!clock.hasEvents || !here) return list;
        for (let i = 1; i <= 42 && list.length < lines; i++) {
            const date = new Date(from.getFullYear(), from.getMonth(), from.getDate() + i);
            for (const e of CalendarService.eventsOn(date))
                if (e.first === undefined || e.first >= date.getTime()) list.push({ event: e, ms: date.getTime() }); // Not one still going on
        }
        return list;
    }
    readonly property int count: { // This month's still to come, today's too, or all of another's
        if (!clock.hasEvents) return 0;
        const seen = new Set();
        for (let i = off === 0 ? today.getDate() : 1; i <= days; i++)
            for (const e of CalendarService.eventsOn(new Date(month.getFullYear(), month.getMonth(), i)))
                if (off !== 0 || e.allDay || e.end > clock.nowMs) seen.add(clock.eventKey(e));
        return seen.size;
    }
    function hourPart(ms) { return Math.max(0, Math.min(1, (clock.hoursOf(new Date(ms)) - 6) / 18)); } // On a day's line

    Item {
        id: head
        width: parent.width
        height: 34
        MouseArea {
            width: monthName.x + monthName.width + 8
            height: parent.height
            enabled: root.off !== 0
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.clock.choose(root.clock.dayStartMs)
        }
        StyledText {
            id: monthName
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.locale().toString(root.month, root.month.getFullYear() === root.today.getFullYear() ? "MMMM" : "MMMM yyyy")
            font.pixelSize: 16
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            visible: root.clock.hasEvents && root.here
            x: monthName.x + monthName.width + 8
            anchors { baseline: monthName.baseline }
            width: arrows.x - x - 6
            elide: Text.ElideRight
            text: root.count === 0 ? (root.off === 0 ? Translation.tr("nothing more on") : Translation.tr("nothing on"))
                : root.off === 0 ? Translation.tr("%1 still to come").arg(root.count) : root.count === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(root.count)
            font.pixelSize: 11
            color: Appearance.colors.colSubtextGlass
        }
        Row {
            id: arrows
            anchors { right: add.visible ? add.left : parent.right; rightMargin: add.visible ? 8 : 0; verticalCenter: parent.verticalCenter }
            spacing: 3
            ClockButton {
                width: 36
                height: 30
                roundStart: true
                enabled: root.off > -12
                opacity: enabled ? 1 : 0.4
                symbol: "chevron_left"
                onClicked: root.clock.stepMonth(-1)
            }
            ClockButton {
                width: 36
                height: 30
                roundEnd: true
                enabled: root.off < 12
                opacity: enabled ? 1 : 0.4
                symbol: "chevron_right"
                onClicked: root.clock.stepMonth(1)
            }
        }
        ClockButton {
            id: add
            visible: root.clock.hasEvents && CalendarService.writable.length > 0
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: 72
            height: 30
            roundStart: true
            roundEnd: true
            symbol: "add"
            label: Translation.tr("Add")
            onClicked: {
                CalendarService.addOn(root.clock.chosen);
                root.clock.dismissed();
            }
        }
    }

    BarSegment {
        id: well
        y: head.height + 6
        width: parent.width
        height: parent.height - y - (root.clock.hasEvents ? foot.height + 8 : 0)
        roundStart: true
        roundEnd: true
        cap: 16
        MouseArea { // The wheel: a month
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            property real turned: 0
            onWheel: wheel => {
                turned += wheel.angleDelta.y;
                if (Math.abs(turned) < 120) return;
                root.clock.stepMonth(turned > 0 ? -1 : 1);
                turned = 0;
            }
        }
        Row {
            x: 6
            y: 5
            Repeater {
                model: 7
                StyledText {
                    required property int index
                    readonly property int weekday: (root.weekStart + index) % 7
                    readonly property bool now: root.off === 0 && weekday === root.today.getDay()
                    width: grid.cell
                    height: 18
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.locale().dayName(weekday, Locale.ShortFormat)
                    font.pixelSize: 11
                    font.weight: now ? Font.Bold : Font.Normal
                    color: now ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass
                }
            }
        }
        Item {
            id: grid
            readonly property real cell: (well.width - 12) / 7
            readonly property real rowHeight: (well.height - 29) / root.rows
            x: 6
            y: 24
            width: well.width - 12
            height: rowHeight * root.rows
            Rectangle { // This week
                readonly property int row: Math.floor((root.lead + root.today.getDate() - 1) / 7)
                visible: root.off === 0
                y: row * grid.rowHeight
                width: parent.width
                height: grid.rowHeight
                radius: 13
                color: Appearance.ink(0.045)
            }
            Repeater {
                model: root.rows * 7
                Item {
                    id: day
                    required property int index
                    readonly property date date: root.dayAt(index)
                    readonly property bool inside: date.getMonth() === root.month.getMonth()
                    readonly property bool isToday: date.getTime() === root.clock.dayStartMs
                    readonly property bool isChosen: date.getTime() === root.clock.chosenMs
                    readonly property var events: root.clock.hasEvents ? CalendarService.eventsOn(date) : []
                    readonly property var timed: events.filter(e => !e.allDay)
                    readonly property var whole: events.filter(e => e.allDay)
                    x: index % 7 * grid.cell
                    y: Math.floor(index / 7) * grid.rowHeight
                    width: grid.cell
                    height: grid.rowHeight
                    Rectangle { // Chosen, or under the pointer
                        anchors.centerIn: parent
                        visible: day.isChosen || area.containsMouse
                        width: 50
                        height: parent.height - 3
                        radius: 12
                        color: day.isChosen ? root.clock.tint(0.2) : Appearance.ink(0.08)
                        border { width: day.isChosen ? 1.5 : 0; color: root.clock.tint(0.75) }
                    }
                    Item {
                        anchors.fill: parent
                        opacity: !day.inside ? 0.35 : day.date.getTime() < root.clock.dayStartMs && !day.isChosen ? 0.6 : 1
                        Rectangle {
                            visible: day.isToday
                            anchors.centerIn: number
                            width: 26
                            height: 19
                            radius: 9.5
                            color: root.clock.accent
                        }
                        StyledText {
                            id: number
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 5
                            height: 17
                            verticalAlignment: Text.AlignVCenter
                            text: day.date.getDate()
                            font.pixelSize: 13
                            font.weight: day.isChosen || day.isToday ? Font.Bold : Font.Medium
                            color: day.isToday ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                        }
                        Item { // Its hours, under them the all day ones (alone: in their place)
                            id: hours
                            visible: day.events.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 26
                            width: 40
                            height: 5
                            Rectangle {
                                visible: day.timed.length > 0
                                anchors.fill: parent
                                radius: 2.5
                                color: Appearance.ink(0.12)
                            }
                            Repeater {
                                model: day.timed
                                Rectangle {
                                    required property var modelData
                                    // From the day before, or on into the next: to that end
                                    readonly property real from: modelData.start <= day.date.getTime() ? 0 : root.hourPart(modelData.start)
                                    readonly property real to: new Date(modelData.end).toDateString() !== day.date.toDateString() ? 1 : root.hourPart(modelData.end)
                                    width: Math.max(5, (to - from) * hours.width - 1)
                                    x: Math.min(hours.width - width, from * hours.width)
                                    height: 5
                                    radius: 2.5
                                    color: modelData.colour
                                }
                            }
                            Row {
                                y: day.timed.length > 0 ? 7 : 0
                                spacing: 1
                                Repeater {
                                    model: day.whole.slice(0, 3)
                                    Rectangle {
                                        required property var modelData
                                        readonly property int count: Math.min(3, day.whole.length)
                                        width: (hours.width - count + 1) / count
                                        height: day.timed.length > 0 ? 3 : 5
                                        radius: height / 2
                                        color: modelData.colour
                                    }
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clock.choose(day.date.getTime())
                    }
                }
            }
        }
    }

    ClockEventLines { // The chosen day's events, then what's coming
        id: foot
        visible: root.clock.hasEvents
        anchors.bottom: parent.bottom
        width: parent.width
        clock: root.clock
        lines: root.lines
        events: root.chosenEvents
        coming: root.coming
        title: !root.here ? (CalendarService.syncing ? Translation.tr("Fetching this month…") : Translation.tr("Couldn't reach your calendars"))
            : root.chosenEvents.length === 0 ? (root.clock.daysOff === 0 ? Translation.tr("Nothing today") : Translation.tr("Nothing on this day"))
            : root.clock.daysOff === 0 ? Translation.tr("Today") : root.clock.daysWords(root.clock.daysOff)
        note: !root.here ? "" : root.chosenEvents.length > 1 ? Translation.tr("%1 events").arg(root.chosenEvents.length) : root.chosenEvents.length === 1 ? Translation.tr("1 event")
            : root.coming.length > 0 ? Translation.tr("Coming up") : Translation.tr("Nothing coming up")
        onPicked: (event, ms) => root.clock.choose(ms)
    }
}
