import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell

/**
 * Beside the month (W1d): the chosen day on top (its name, how far off, how many), its events, then what comes after
 * it: the next fortnight, each day with something starting a date column (clicked, shown in the month) and its events
 * as one-line rows. A row: its calendar's colour, its name (and where), when on the right. Today's over dimmed. The next
 * event lit, its time under its name and how long until on the right. An event clicked opens to its dates, how long,
 * where, its calendar and notes, with Edit | Delete (Delete twice: once to arm it, then for one that repeats Just
 * this one | Every repeat) where you can change it. One not on the server yet says it's waiting, its colour bar
 * hollow. Your calendars at the foot as chips, to show or hide. Before a server is set, Connect your calendar; when it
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
    property string opened: "" // The event that's open (keyOf), one at a time
    signal addClicked()
    signal dayPicked(var day)
    signal editClicked(var event)

    function time(ms) { return Qt.formatTime(new Date(ms), Config.options.time.format); } // As the bar's clock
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
    onOpenedChanged: armed = ""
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

    // After the chosen day: the fortnight after it, the days with something starting on them, ten events at most
    readonly property var coming: {
        CalendarService.byDay;
        const days = [];
        let count = 0;
        for (let n = 1; n <= 14 && count < 10; n++) {
            const d = new Date(day.getFullYear(), day.getMonth(), day.getDate() + n);
            const starting = CalendarService.eventsOn(d).filter(e => e.first === d.getTime()).slice(0, 10 - count);
            if (starting.length === 0) continue;
            days.push({ day: d, events: starting });
            count += starting.length;
        }
        return days;
    }

    StyledFlickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: chips.top; margins: 8 }
        visible: !root.needsSetup && !root.failed
        contentHeight: list.implicitHeight + 8
        clip: true
        Column {
            id: list
            width: flick.width
            spacing: 2

            Row { // The chosen day: its name, how far off, how many
                leftPadding: 10
                topPadding: 8
                bottomPadding: 8
                spacing: 10
                StyledText {
                    id: dayTitle
                    text: Qt.formatDate(root.day, "dddd d")
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    anchors.baseline: dayTitle.baseline
                    text: root.relative(root.dayStart) + " · " + (root.events.length === 0 ? Translation.tr("nothing planned")
                        : root.events.length === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(root.events.length))
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Repeater {
                model: root.events
                EventRow {
                    required property var modelData
                    event: modelData
                }
            }
            RippleButtonWithIcon { // Nothing that day: add something
                visible: root.events.length === 0 && CalendarService.writable.length > 0
                x: 4
                materialIcon: "add"
                mainText: Translation.tr("Add an event")
                onClicked: root.addClicked()
            }

            StyledText { // What comes after
                visible: root.coming.length > 0
                leftPadding: 10
                topPadding: 18
                bottomPadding: 4
                text: (root.daysFromToday(root.dayStart) === 0 ? Translation.tr("Next two weeks") : Translation.tr("After that")).toUpperCase()
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.2
                color: Appearance.colors.colPrimary
            }
            Repeater {
                model: root.coming
                Row { // A date column (clicked, shown in the month), its events beside it
                    id: comingDay
                    required property var modelData
                    width: list.width
                    spacing: 4
                    MouseArea {
                        id: dateColumn
                        width: 46
                        height: dateText.implicitHeight + 12
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.dayPicked(comingDay.modelData.day)
                        Column {
                            id: dateText
                            y: 5
                            width: parent.width
                            StyledText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: Qt.formatDate(comingDay.modelData.day, "ddd").toUpperCase()
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: dateColumn.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                            }
                            StyledText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: comingDay.modelData.day.getDate()
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                color: dateColumn.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                            }
                        }
                    }
                    Column {
                        width: parent.width - 50
                        bottomPadding: 4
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

    Flow { // Your calendars: clicked, hidden or shown
        id: chips
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
        visible: !root.needsSetup && CalendarService.calendars.length > 0
        height: visible ? implicitHeight : 0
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
                colBackground: off ? "transparent" : ColorUtils.transparentize(colour, 0.8)
                colBackgroundHover: off ? Appearance.ink(0.08) : ColorUtils.transparentize(colour, 0.72)
                colRipple: ColorUtils.transparentize(colour, 0.6)
                onClicked: CalendarService.setShown(modelData.href, off)
                StyledToolTip { text: chip.off ? Translation.tr("Show its events") : Translation.tr("Hide its events") }
                Rectangle { // Its rim
                    anchors.fill: parent
                    radius: 14
                    color: "transparent"
                    border { width: 1; color: chip.off ? Appearance.ink(0.12) : ColorUtils.transparentize(chip.colour, 0.35) }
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
                id: colourBar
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
