import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * The year: its twelve months small, four across. Each day's number on a squircle washed in the accent by how
 * much is on (one event a little, four or more a lot); today lit, the chosen day outlined. Events over several days and
 * all day ones (holidays, birthdays, trips) as lines under their days in their calendars' colours, joined across the
 * days they span, two at most. Pointed at, a day names what's on in a card beside it; clicked, it opens in Month.
 */
Item {
    id: root
    property int year
    property var picked
    property var today
    property int weekStart: 1
    signal dayChosen(var day)

    readonly property real gap: 12
    readonly property real monthWidth: Math.floor((width - 24 - gap * 3) / 4)
    readonly property real monthHeight: Math.floor((height - 24 - gap * 2) / 3)
    // What a day has on: { count, lines (up to two events over several days or all day, each with its colour and
    // whether it starts and ends that day) }
    function dayInfo(day) {
        const list = CalendarService.eventsOn(day);
        const t = day.getTime();
        const long = list.filter(e => e.allDay || e.last > e.first)
            .sort((a, b) => a.first - b.first || b.last - a.last || (a.uid < b.uid ? -1 : 1)).slice(0, 2);
        return { count: list.length, lines: long.map(e => ({ colour: e.colour, starts: e.first === t, ends: e.last === t })) };
    }

    // The card for the day pointed at
    property var hoverDay: null
    property var hoverCell: null

    Grid {
        anchors { fill: parent; margins: 12 }
        columns: 4
        spacing: root.gap
        Repeater {
            model: 12
            Item {
                id: monthBox
                required property int index
                readonly property var first: new Date(root.year, index, 1)
                readonly property int lead: (first.getDay() - root.weekStart + 7) % 7
                readonly property int days: new Date(root.year, index + 1, 0).getDate()
                readonly property bool thisMonth: root.today.getFullYear() === root.year && root.today.getMonth() === index
                readonly property real cellWidth: Math.floor((width - 8) / 7)
                readonly property real cellHeight: Math.max(16, Math.floor((height - nameText.height - dayNames.height - 14) / 6))
                width: root.monthWidth
                height: root.monthHeight
                readonly property bool gone: new Date(root.year, index + 1, 1) <= root.today
                readonly property int count: { CalendarService.shown; const a = first.getTime(), b = new Date(root.year, index + 1, 1).getTime(); return CalendarService.shown.filter(e => e.first < b && e.last >= a).length; }
                opacity: gone ? 0.55 : 1
                Rectangle { // A rimmed tile a month, this one washed and rimmed in the accent; months gone by quieter
                    anchors.fill: parent
                    radius: 16
                    color: monthBox.thisMonth ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.88) : Appearance.ink(0.05)
                    border { width: 1; color: monthBox.thisMonth ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) : ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }
                    EdgeLight { anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 30; rightMargin: 30 } strength: monthBox.thisMonth ? 0.35 : 0.18 }
                }
                Rectangle { // How many events: a small capsule by its name
                    visible: monthBox.count > 0
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: nameText.verticalCenter }
                    width: countText.implicitWidth + 14
                    height: 18
                    radius: 9
                    color: monthBox.thisMonth ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Appearance.ink(0.08)
                    StyledText { id: countText; anchors.centerIn: parent; text: monthBox.count === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(monthBox.count); font.pixelSize: 10; font.weight: Font.DemiBold; color: monthBox.thisMonth ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass }
                }
                StyledText {
                    id: nameText
                    x: 14
                    y: 8
                    text: Qt.locale().standaloneMonthName(monthBox.index, Locale.LongFormat)
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Bold
                    color: monthBox.thisMonth ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                }
                Row {
                    id: dayNames
                    x: 4
                    anchors { top: nameText.bottom; topMargin: 2 }
                    Repeater {
                        model: 7
                        StyledText {
                            required property int index
                            readonly property int wd: (root.weekStart + index) % 7
                            width: monthBox.cellWidth
                            horizontalAlignment: Text.AlignHCenter
                            text: Qt.locale().dayName(wd, Locale.ShortFormat).charAt(0) // Narrow names came out as numbers
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            font.weight: Font.DemiBold
                            color: wd === 0 || wd === 6 ? Appearance.ink(0.35) : Appearance.colors.colSubtextGlass
                        }
                    }
                }
                Grid {
                    x: 4
                    anchors { top: dayNames.bottom; topMargin: 2 }
                    columns: 7
                    Repeater {
                        model: monthBox.lead + monthBox.days
                        MouseArea {
                            id: cell
                            required property int index
                            readonly property bool blank: index < monthBox.lead
                            readonly property var day: new Date(root.year, monthBox.index, index - monthBox.lead + 1)
                            readonly property var info: { CalendarService.byDay; return blank ? { count: 0, lines: [] } : root.dayInfo(day); }
                            readonly property bool isToday: !blank && CalendarService.sameDay(day, root.today)
                            readonly property bool isPicked: !blank && CalendarService.sameDay(day, root.picked)
                            readonly property bool past: day < root.today
                            width: monthBox.cellWidth
                            height: monthBox.cellHeight
                            enabled: !blank
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dayChosen(day)
                            onContainsMouseChanged: {
                                if (containsMouse) { root.hoverDay = day; root.hoverCell = cell; }
                                else if (root.hoverCell === cell) { root.hoverDay = null; root.hoverCell = null; }
                            }
                            Rectangle { // Washed by how much is on; today lit
                                visible: !cell.blank
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -2
                                width: Math.min(parent.width - 4, 30)
                                height: Math.min(parent.height - 6, 24)
                                radius: 8
                                color: cell.isToday ? Appearance.colors.colPrimary
                                    : cell.containsMouse ? Appearance.ink(0.1)
                                    : cell.info.count > 0 ? ColorUtils.transparentize(Appearance.colors.colPrimary, 1 - Math.min(4, cell.info.count) * 0.09)
                                    : "transparent"
                                border { width: cell.isPicked && !cell.isToday ? 1.5 : 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.2) }
                                StyledText {
                                    anchors.centerIn: parent
                                    text: cell.day.getDate()
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: cell.isToday || cell.info.count > 0 ? Font.DemiBold : Font.Normal
                                    font.family: Appearance.font.family.numbers
                                    color: cell.isToday ? Appearance.colors.colOnPrimary
                                        : cell.past ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
                                }
                            }
                            Repeater { // Its lines: events over several days and all day ones, joined across their days
                                model: cell.info.lines
                                Rectangle {
                                    required property var modelData
                                    required property int index
                                    x: modelData.starts ? 4 : 0
                                    width: parent.width - (modelData.starts ? 4 : 0) - (modelData.ends ? 4 : 0)
                                    y: parent.height - 3 - index * 4
                                    height: 2.5
                                    radius: 1.25
                                    color: modelData.colour
                                    opacity: cell.past ? 0.5 : 1
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle { // What's on the day pointed at, beside it
        id: hoverCard
        readonly property var events: { CalendarService.byDay; return root.hoverDay ? CalendarService.eventsOn(root.hoverDay) : []; }
        readonly property point at: root.hoverCell ? root.hoverCell.mapToItem(root, 0, 0) : Qt.point(0, 0)
        visible: root.hoverDay !== null
        z: 5
        width: 250
        height: cardColumn.implicitHeight + 20
        x: Math.max(8, Math.min(root.width - width - 8, at.x + (root.hoverCell?.width ?? 0) / 2 - width / 2))
        y: at.y + (root.hoverCell?.height ?? 0) + height + 8 > root.height ? at.y - height - 4 : at.y + (root.hoverCell?.height ?? 0) + 4
        radius: 14
        color: Appearance.colors.colTooltip
        Column {
            id: cardColumn
            x: 12
            y: 10
            width: parent.width - 24
            spacing: 4
            StyledText {
                text: root.hoverDay ? Qt.formatDate(root.hoverDay, "dddd d MMMM") : ""
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnTooltip
            }
            StyledText {
                visible: hoverCard.events.length === 0
                text: Translation.tr("Nothing on")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: ColorUtils.transparentize(Appearance.colors.colOnTooltip, 0.35)
            }
            Repeater {
                model: hoverCard.events.slice(0, 5)
                Row {
                    required property var modelData
                    spacing: 7
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7
                        height: 7
                        radius: 3.5
                        color: parent.modelData.colour
                    }
                    StyledText {
                        width: Math.min(implicitWidth, cardColumn.width - 14)
                        elide: Text.ElideRight
                        text: parent.modelData.allDay ? (parent.modelData.label ?? parent.modelData.title)
                            : `${Qt.formatTime(new Date(parent.modelData.start), Config.options.time.format)}  ${parent.modelData.label ?? parent.modelData.title}`
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnTooltip
                    }
                }
            }
            StyledText {
                visible: hoverCard.events.length > 5
                text: Translation.tr("and %1 more").arg(hoverCard.events.length - 5)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: ColorUtils.transparentize(Appearance.colors.colOnTooltip, 0.35)
            }
        }
    }
}
