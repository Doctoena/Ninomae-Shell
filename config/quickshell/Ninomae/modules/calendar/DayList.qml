import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell

/**
 * Beside the month: the chosen day's events (times, its calendar's colour, name and where; today those over dimmed,
 * the next lit with how long until), then Coming up: the next fortnight, day by day, a week's break named, each day
 * on a timeline, with how far off it is and + to add to it, its name clicked to show it in the month. An event clicked opens to its
 * dates, how long, where, its calendar and notes, with Edit | Delete (Delete twice: once to arm it, then for one that
 * repeats Just this one | Every repeat) where you can
 * change it. One not on the server yet says it's waiting, its colour bar hollow. Before a server is set, Connect
 * your calendar; when it can't be reached, why.
 */
Item {
    id: root
    property var day
    property bool isToday: false
    property real now
    property var events: []
    property var nextEvent: null
    property string untilText: ""
    property string opened: "" // The event that's open (keyOf), one at a time
    signal addClicked()
    signal addOn(var day)
    signal dayPicked(var day)
    signal editClicked(var event)

    function time(ms) { return Qt.formatTime(new Date(ms), Config.options.time.format); } // As the bar's clock
    readonly property real dayStart: day.getTime()
    readonly property real todayStart: CalendarService.dateOf(CalendarService.key(new Date(now))).getTime()
    function keyOf(e) { return e ? `${e.calendar}|${e.uid}|${e.start}` : ""; }
    property string armed: "" // The event whose Delete was clicked once (keyOf): a second click deletes it
    onOpenedChanged: armed = ""
    Timer { interval: 4000; running: root.armed !== ""; onTriggered: root.armed = "" }
    function same(a, b) { return a !== null && b !== null && keyOf(a) === keyOf(b); }
    function daysFromToday(ms) { return Math.round((ms - todayStart) / 86400000); }
    function relative(ms) { // "Today", "Tomorrow", "In 3 days", "Yesterday", "4 days ago"
        const n = daysFromToday(ms);
        return n === 0 ? Translation.tr("Today") : n === 1 ? Translation.tr("Tomorrow") : n === -1 ? Translation.tr("Yesterday")
            : n > 1 ? Translation.tr("In %1 days").arg(n) : Translation.tr("%1 days ago").arg(-n);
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

    // Weeks from this one (the week starting on Settings' first day): 0 this week, 1 next…
    function weekOf(ms) {
        const d = new Date(todayStart);
        d.setDate(d.getDate() - (d.getDay() - Config.options.calendar.weekStart + 7) % 7);
        return Math.floor(Math.round((ms - d.getTime()) / 86400000) / 7);
    }
    // Coming up: the fortnight after the chosen day, the days with something starting on them, ten events at most;
    // where a new week starts, its name
    readonly property var coming: {
        CalendarService.byDay;
        const days = [];
        let count = 0;
        let week = weekOf(dayStart);
        for (let n = 1; n <= 14 && count < 10; n++) {
            const d = new Date(day.getFullYear(), day.getMonth(), day.getDate() + n);
            const starting = CalendarService.eventsOn(d).filter(e => e.first === d.getTime()).slice(0, 10 - count);
            if (starting.length === 0) continue;
            const w = weekOf(d.getTime());
            days.push({ day: d, events: starting, week: w !== week ? (w === 0 ? Translation.tr("This week") : w === 1 ? Translation.tr("Next week")
                : w > 1 ? Translation.tr("In %1 weeks").arg(w) : "") : "" });
            week = w;
            count += starting.length;
        }
        return days;
    }
    readonly property int comingCount: coming.reduce((n, d) => n + d.events.length, 0)

    StyledFlickable {
        id: flick
        anchors { fill: parent; margins: 8 }
        visible: !root.needsSetup && !root.failed && (root.events.length > 0 || root.coming.length > 0)
        contentHeight: list.implicitHeight + 8
        clip: true
        Column {
            id: list
            width: flick.width
            spacing: 2

            Label { text: (root.daysFromToday(root.dayStart) === 0 ? Translation.tr("Today") : Qt.formatDate(root.day, "dddd d")).toUpperCase() }
            Repeater {
                model: root.events
                EventRow {
                    required property var modelData
                    event: modelData
                }
            }
            StyledText { // The chosen day has nothing: what's coming is under it
                visible: root.events.length === 0
                leftPadding: 14
                bottomPadding: 6
                text: Translation.tr("Nothing planned")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtextGlass
            }

            Item { // Coming up, and how much
                visible: root.coming.length > 0
                width: parent.width
                height: 40
                Rectangle { x: 14; y: 8; width: parent.width - 28; height: 1; color: Appearance.ink(0.08) }
                Label { anchors.bottom: parent.bottom; text: Translation.tr("Coming up").toUpperCase() }
                StyledText {
                    anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 4 }
                    text: root.comingCount === 1 ? Translation.tr("1 event in the next 2 weeks") : Translation.tr("%1 events in the next 2 weeks").arg(root.comingCount)
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtextGlass
                }
            }

            Repeater {
                model: root.coming
                ComingDay {
                    required property var modelData
                    required property int index
                    width: list.width
                    entry: modelData
                    first: index === 0
                    last: index === root.coming.length - 1
                }
            }
        }
    }

    component ComingDay: Item { // A day in Coming up, on a timeline down the side: a dot (tomorrow's lit), its name (clicked,
        // shown in the month), how far off and +, its events as cards
        id: comingDay
        property var entry
        property bool first: false
        property bool last: false
        implicitHeight: timeline.implicitHeight
        height: implicitHeight
        // The line, one down the whole timeline: from the first day's dot to the last's, through the gaps between days
        readonly property real dotY: dayHead.y + dayHead.height / 2
        Rectangle {
            x: 27
            y: comingDay.first ? comingDay.dotY : 0
            width: 2
            height: (comingDay.last ? comingDay.dotY : parent.height + 2) - y
            color: Appearance.ink(0.12)
        }
        Column {
            id: timeline
            width: parent.width
            spacing: 6
            WeekBreak { text: comingDay.entry.week; leftPadding: 44 }
            Item {
                id: dayHead
                width: parent.width
                height: 28
                Rectangle {
                    x: 22
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 12
                    radius: 6
                    readonly property bool soon: root.daysFromToday(comingDay.entry.day.getTime()) === 1
                    color: soon ? Appearance.colors.colPrimary : Appearance.colors.colLayer1
                    border { width: 2; color: soon ? Appearance.colors.colPrimary : Appearance.ink(0.3) }
                }
                MouseArea {
                    id: dayName
                    x: 44
                    width: dayText.implicitWidth
                    height: parent.height
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.dayPicked(comingDay.entry.day)
                    StyledText {
                        id: dayText
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDate(comingDay.entry.day, "dddd d MMMM")
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        font.underline: dayName.containsMouse
                        color: Appearance.colors.colOnLayer0
                    }
                }
                Chip { x: dayName.x + dayName.width + 8; anchors.verticalCenter: parent.verticalCenter; text: root.relative(comingDay.entry.day.getTime()) }
                AddButton { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } onClicked: root.addOn(comingDay.entry.day) }
            }
            Column {
                x: 44
                width: parent.width - 44
                spacing: 6
                bottomPadding: 6
                Repeater {
                    model: comingDay.entry.events
                    EventRow {
                        required property var modelData
                        event: modelData
                        rowDay: comingDay.entry.day.getTime()
                        compact: true
                        card: true
                    }
                }
            }
        }
    }

    component Label: StyledText {
        leftPadding: 14
        topPadding: 8
        bottomPadding: 4
        font.pixelSize: 10
        font.weight: Font.Bold
        font.letterSpacing: 1.2
        color: Appearance.colors.colPrimary
    }
    component WeekBreak: StyledText { // "Next week": where a new week starts
        visible: text !== ""
        leftPadding: 14
        topPadding: 10
        bottomPadding: 2
        font.pixelSize: 9
        font.weight: Font.Bold
        font.letterSpacing: 1.4
        font.capitalization: Font.AllUppercase
        color: Appearance.colors.colSubtextGlass
    }
    component Chip: Rectangle { // How far off a day is
        property alias text: chipText.text
        width: chipText.implicitWidth + 16
        height: 22
        radius: 11
        color: Appearance.ink(0.08)
        StyledText {
            id: chipText
            anchors.centerIn: parent
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.weight: Font.Medium
            color: Appearance.colors.colOnLayer0
        }
    }
    component AddButton: RippleButton { // + : a new event on that day
        visible: CalendarService.writable.length > 0
        implicitWidth: 26
        implicitHeight: 26
        buttonRadius: 13
        colBackground: Appearance.ink(0.06)
        colBackgroundHover: Appearance.ink(0.14)
        colRipple: Appearance.ink(0.2)
        padding: 0
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: "add"
            iconSize: 16
            color: Appearance.colors.colOnLayer0
        }
    }

    Column { // Nothing planned / Connect your calendar / Can't reach it
        anchors.centerIn: parent
        width: parent.width - 60
        visible: !flick.visible
        spacing: 12
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.needsSetup || root.failed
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
            text: root.needsSetup ? Translation.tr("Connect your calendar")
                : root.failed ? Translation.tr("Couldn't get your calendars")
                : Translation.tr("Nothing coming up")
            font.pixelSize: root.needsSetup || root.failed ? Appearance.font.pixelSize.huge : Appearance.font.pixelSize.large
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            width: parent.width
            visible: text !== ""
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.needsSetup ? Translation.tr("Add your CalDAV server in Settings. Radicale, Nextcloud, iCloud or any other, with its address, your username and password.")
                : root.failed ? CalendarService.error
                : CalendarService.syncing && !CalendarService.loadedOnce ? Translation.tr("Getting your calendars")
                : ""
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
                visible: root.needsSetup || root.failed
                symbol: "settings"
                label: Translation.tr("Open Settings")
                onClicked: {
                    Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh"), "Calendar"]);
                    GlobalStates.calendarOpen = false;
                }
            }
            RippleButtonWithIcon {
                visible: !root.needsSetup && !root.failed && CalendarService.writable.length > 0
                materialIcon: "add"
                mainText: Translation.tr("Add an event")
                onClicked: root.addClicked()
            }
        }
    }

    component EventRow: MouseArea { // Clicked, it opens to its details (and closes again)
        id: row
        property var event
        property real rowDay: root.dayStart // The day it's listed under (midnight, ms)
        property bool compact: false // Coming up: no times column, its times in the line under its name
        property bool card: false // Coming up: a card of its own on the timeline
        readonly property real rowDayEnd: { const d = new Date(rowDay); d.setDate(d.getDate() + 1); return d.getTime(); }
        readonly property bool startsHere: event.allDay || event.start >= rowDay
        readonly property bool endsHere: event.allDay || event.end <= rowDayEnd
        readonly property bool over: !event.allDay && event.end <= root.now && root.isToday && rowDay === root.dayStart
        readonly property bool next: !compact && root.same(event, root.nextEvent)
        readonly property bool open: root.opened === root.keyOf(event)
        width: parent.width
        height: head.height + (open ? details.implicitHeight + 10 : 0)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.opened = open ? "" : root.keyOf(event)
        opacity: over && !open ? 0.45 : 1

        Rectangle { // Lit when it's next; a card on the timeline; a soft card when open or under the pointer
            anchors.fill: parent
            radius: 14
            visible: row.next || row.card || row.open || row.containsMouse
            color: row.next ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86)
                : Appearance.ink(row.open ? 0.07 : row.containsMouse ? 0.05 : 0.04)
            border { width: row.next || row.card || row.open ? 1 : 0; color: row.next ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.65) : Appearance.ink(0.08) }
            EdgeLight {
                visible: row.next
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 20; rightMargin: 20; topMargin: 1 }
                strength: 0.35
            }
        }
        Item {
            id: head
            width: parent.width
            height: row.compact ? 46 : 54
            Column { // Its times: all day; from and to; or "Until" / "→" when it runs over from or into another day
                visible: !row.compact
                x: 14
                width: 78
                anchors.verticalCenter: parent.verticalCenter
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: row.event.allDay || (!row.startsHere && !row.endsHere) ? Translation.tr("All day")
                        : row.startsHere ? root.time(row.event.start) : Translation.tr("Until")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    visible: text !== ""
                    text: row.event.allDay || (!row.startsHere && !row.endsHere) ? ""
                        : row.endsHere ? root.time(row.event.end) : "→"
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Rectangle { // Its calendar's colour; hollow while it waits to be sent
                id: colourBar
                x: row.compact ? 12 : 96
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                height: row.compact ? 28 : 32
                radius: 2
                color: row.event.waiting ? "transparent" : row.event.colour
                border { width: row.event.waiting ? 1 : 0; color: row.event.colour }
            }
            Column {
                x: colourBar.x + 16
                width: parent.width - x - 10 - (chip.visible ? chip.width + 8 : 0)
                anchors.verticalCenter: parent.verticalCenter
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: row.event.title
                    font.pixelSize: row.compact ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer0
                }
                StyledText { // Its times (Coming up), calendar (with more than one) and where; nothing, no line
                    width: parent.width
                    visible: text !== ""
                    elide: Text.ElideRight
                    text: [row.event.waiting ? Translation.tr("Waiting to send") : "", row.compact ? (row.event.allDay ? (row.event.last > row.event.first ? Translation.tr("%1 days").arg(Math.round((row.event.last - row.event.first) / 86400000) + 1) : Translation.tr("All day"))
                                                           : root.time(row.event.start) + " – " + root.time(row.event.end)) : "",
                        CalendarService.calendars.length > 1 ? CalendarService.nameOf(row.event.calendar) : "", row.event.place].filter(s => s).join(" · ")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Rectangle { // How long until it starts, or that it's on now
                id: chip
                visible: row.next
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                width: chipText.implicitWidth + 18
                height: 24
                radius: 12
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
            x: colourBar.x + 16
            y: head.height - 4
            width: parent.width - x - 14
            spacing: 6
            Detail { symbol: "schedule"; text: root.span(row.event) }
            Detail { symbol: "location_on"; text: row.event.place ?? "" }
            Detail { symbol: "calendar_today"; text: CalendarService.nameOf(row.event.calendar) + (CalendarService.calendars.find(c => c.href === row.event.calendar)?.readOnly ? " · " + Translation.tr("read only") : "") }
            Detail { symbol: "notes"; text: row.event.notes ?? ""; maxLines: 6 }
            Item { width: 1; height: 2 }
            Flow { // Edit | Delete, joined; Show in month on its own
                width: parent.width
                spacing: 8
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
                    visible: row.rowDay !== root.dayStart
                    symbol: "calendar_month"
                    label: Translation.tr("Show in month")
                    onClicked: root.dayPicked(new Date(row.rowDay))
                }
            }
            Item { width: 1; height: 2 }
        }
    }
    component ActionButton: RippleButtonWithIcon { // A glass capsule; `danger`, red (Delete, armed)
        id: action
        property string symbol
        property string label
        property bool danger: false
        implicitHeight: 32
        toggled: danger
        colBackgroundToggled: Appearance.colors.colError
        colBackgroundToggledHover: Appearance.colors.colError
        colRippleToggled: Appearance.colors.colErrorContainer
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
