import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell

/**
 * The calendar window's content (K1b): the chosen day in the header (a lit date tile, how many events and what's
 * next), sync, Today, New event and Close on the right. Under it the month, each day with its events' names, your
 * calendars as chips at its foot to show or hide, and the chosen day's events beside it. New event opens a card over it.
 */
Item {
    id: root
    property bool shown: true

    // Now, a tick every 30 s while it's open: what's next, how long until, what's over
    property real now: Date.now()
    // Today at midnight: a new value only when the day changes (not every tick), so the month's days aren't all asked again
    property var today: midnight()
    function midnight() { const d = new Date(now); d.setHours(0, 0, 0, 0); return d; }
    function tick() {
        now = Date.now();
        const day = midnight();
        if (day.getTime() !== today.getTime()) today = day;
    }
    property var picked: today
    property var month: new Date(today.getFullYear(), today.getMonth(), 1)
    readonly property bool isToday: CalendarService.sameDay(picked, today)

    // The month's grid: from the week the 1st is in, whole weeks
    readonly property int weekStart: Config.options.calendar.weekStart
    readonly property int lead: (month.getDay() - weekStart + 7) % 7
    readonly property int daysInMonth: new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate()
    readonly property int rows: Math.ceil((lead + daysInMonth) / 7)
    readonly property var gridStart: new Date(month.getFullYear(), month.getMonth(), 1 - lead)
    readonly property var gridEnd: new Date(month.getFullYear(), month.getMonth(), 1 - lead + rows * 7)

    function goMonth(step) {
        month = new Date(month.getFullYear(), month.getMonth() + step, 1);
        picked = month.getFullYear() === today.getFullYear() && month.getMonth() === today.getMonth() ? today : month;
    }
    function goToday() {
        month = new Date(today.getFullYear(), today.getMonth(), 1);
        picked = today;
    }
    function pick(day) { // A day from the grid, or a step from the keys: its month comes with it
        picked = day;
        if (day.getMonth() !== month.getMonth() || day.getFullYear() !== month.getFullYear())
            month = new Date(day.getFullYear(), day.getMonth(), 1);
    }
    function close() { GlobalStates.calendarOpen = false; }
    // The month's days and a fortnight after them, for what's coming up after its last days
    function load(refresh) { if (shown) CalendarService.load(gridStart, new Date(gridEnd.getFullYear(), gridEnd.getMonth(), gridEnd.getDate() + 14), refresh); }

    onShownChanged: if (shown) {
        tick();
        newEvent.active = false;
        goToday();
        load(true); // At once from what's here, then whatever's changed since
        forceActiveFocus();
    }
    onGridStartChanged: load()
    onRowsChanged: load()
    Component.onCompleted: load()

    Timer {
        interval: 30000
        repeat: true
        running: root.shown
        onTriggered: root.tick()
    }
    Timer { // Syncs while it's open
        interval: Math.max(1, Config.options.calendar.syncMinutes) * 60000
        repeat: true
        running: root.shown && CalendarService.setUp
        onTriggered: CalendarService.sync()
    }

    // Esc: the card, else the window. Arrows: a day / a week. Page Up / Down: a month. T: today. Ctrl+N: New event
    Keys.onPressed: event => {
        const step = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 }[event.key];
        if (event.key === Qt.Key_Escape) root.close();
        else if (step !== undefined) root.pick(new Date(picked.getFullYear(), picked.getMonth(), picked.getDate() + step));
        else if (event.key === Qt.Key_PageUp) root.goMonth(-1);
        else if (event.key === Qt.Key_PageDown) root.goMonth(1);
        else if (event.key === Qt.Key_T) root.goToday();
        else if (event.key === Qt.Key_N && event.modifiers & Qt.ControlModifier) newEvent.open();
        else return;
        event.accepted = true;
    }

    // What the header says about the chosen day
    readonly property var dayEvents: { CalendarService.byDay; return CalendarService.eventsOn(picked); }
    // Today's next event, or the one on now: lit in the list, named in the header
    readonly property var nextEvent: isToday ? (dayEvents.find(e => !e.allDay && e.end > now && e.start >= today.getTime()) ?? null) : null
    function until(e) { // "in 1 h 40 min", "in 5 min", "now"
        const minutes = Math.ceil((e.start - now) / 60000);
        if (minutes <= 0) return Translation.tr("now");
        const h = Math.floor(minutes / 60), m = minutes % 60;
        return h === 0 ? Translation.tr("in %1 min").arg(m) : m === 0 ? Translation.tr("in %1 h").arg(h) : Translation.tr("in %1 h %2 min").arg(h).arg(m);
    }
    readonly property string dayLine: {
        if (!CalendarService.setUp) return Translation.tr("Connect your calendar in Settings");
        const n = dayEvents.length;
        const count = n === 0 ? Translation.tr("Nothing planned") : n === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(n);
        const diff = Math.round((picked - today) / 86400000);
        const when = diff === 0 ? "" : diff === 1 ? Translation.tr("Tomorrow") : diff === -1 ? Translation.tr("Yesterday") : "";
        const next = nextEvent ? (nextEvent.start <= now ? Translation.tr("on now: %1").arg(nextEvent.title)
                                                         : Translation.tr("next: %1 %2").arg(nextEvent.title).arg(until(nextEvent))) : "";
        return [when, count, next].filter(s => s !== "").join(" · ");
    }
    // Changes not on the server yet: how many, while it can't be reached
    readonly property int waitingCount: CalendarService.outbox.length
    readonly property bool waiting: CalendarService.offline && waitingCount > 0
    readonly property bool problem: CalendarService.sendError !== "" || (!waiting && CalendarService.error !== "")
    readonly property string syncLine: CalendarService.sendError !== "" ? CalendarService.sendError
        : waiting ? (waitingCount === 1 ? Translation.tr("1 change waiting to send") : Translation.tr("%1 changes waiting to send").arg(waitingCount))
        : CalendarService.sending ? Translation.tr("Sending")
        : CalendarService.syncing ? Translation.tr("Syncing")
        : CalendarService.error !== "" ? CalendarService.error
        : CalendarService.lastSync === 0 ? ""
        : now - CalendarService.lastSync < 60000 ? Translation.tr("Synced just now")
        : Translation.tr("Synced %1 min ago").arg(Math.round((now - CalendarService.lastSync) / 60000))

    Item { // The header
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        height: 64
        Row {
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            Rectangle { // The chosen day's tile, lit
                anchors.verticalCenter: parent.verticalCenter
                width: 46
                height: 46
                radius: 14
                color: Appearance.colors.colPrimary
                EdgeLight {
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 8; rightMargin: 8; topMargin: 1 }
                    strength: 0.6
                }
                Column {
                    anchors.centerIn: parent
                    spacing: -3
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDate(root.picked, "ddd").toUpperCase()
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        color: Appearance.colors.colOnPrimary
                    }
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.picked.getDate()
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnPrimary
                    }
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: header.width - headerButtons.width - 100
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: Qt.formatDate(root.picked, root.picked.getFullYear() === root.today.getFullYear() ? "dddd d MMMM" : "dddd d MMMM yyyy")
                    font.pixelSize: 24
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.dayLine
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
        Row {
            id: headerButtons
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 10
            RippleButton { // Where the sync stands; clicked, syncs
                visible: CalendarService.setUp && root.syncLine !== ""
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 32
                implicitWidth: syncRow.implicitWidth + 20
                buttonRadius: 16
                colBackground: "transparent"
                colBackgroundHover: Appearance.ink(0.06)
                colRipple: Appearance.ink(0.12)
                enabled: !CalendarService.syncing && !CalendarService.sending
                onClicked: { CalendarService.sendError = ""; CalendarService.sync(); }
                contentItem: Item {
                    Row {
                        id: syncRow
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.problem ? "cloud_off" : root.waiting || CalendarService.sending ? "cloud_upload"
                                : CalendarService.syncing ? "sync" : "cloud_done"
                            iconSize: 17
                            color: root.problem ? Appearance.colors.colError : root.waiting ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 280)
                            elide: Text.ElideRight
                            text: root.syncLine
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: root.problem ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                        }
                    }
                }
            }
            RippleButtonWithIcon {
                anchors.verticalCenter: parent.verticalCenter
                enabled: !root.isToday || root.month.getMonth() !== root.today.getMonth() || root.month.getFullYear() !== root.today.getFullYear()
                opacity: enabled ? 1 : 0.5
                materialIcon: "today"
                mainText: Translation.tr("Today")
                onClicked: root.goToday()
            }
            LitButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: CalendarService.writable.length > 0
                symbol: "add"
                label: Translation.tr("New event")
                onClicked: newEvent.open()
            }
            RippleButton { // Close, round as the control centre's
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 36
                implicitHeight: 36
                buttonRadius: 18
                colBackground: Appearance.colors.colWellRowHover
                colBackgroundHover: Appearance.colors.colWellRowActive
                colRipple: Appearance.colors.colWellRowActive
                onClicked: root.close()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: "close"
                    iconSize: 18
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }
        }
    }

    CalendarCard {
        id: monthCard
        anchors { left: parent.left; top: header.bottom; bottom: parent.bottom; leftMargin: 10; topMargin: 8; bottomMargin: 10 }
        width: Math.round((root.width - 30) * 0.64)
        MonthView {
            anchors.fill: parent
            month: root.month
            picked: root.picked
            today: root.today
            gridStart: root.gridStart
            rows: root.rows
            weekStart: root.weekStart
            onDayChosen: day => root.pick(day)
            onMonthStepped: step => root.goMonth(step)
        }
    }

    CalendarCard {
        anchors { left: monthCard.right; right: parent.right; top: header.bottom; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; topMargin: 8; bottomMargin: 10 }
        DayList {
            anchors.fill: parent
            day: root.picked
            isToday: root.isToday
            now: root.now
            events: root.dayEvents
            nextEvent: root.nextEvent
            untilText: root.nextEvent ? root.until(root.nextEvent) : ""
            onAddClicked: newEvent.open(root.picked)
            onAddOn: day => newEvent.open(day)
            onEditClicked: event => newEvent.edit(event)
            onDayPicked: day => root.pick(day)
        }
    }

    Loader { // New event: a card over the window
        id: newEvent
        anchors.fill: parent
        active: false
        property var day: root.picked // The day it starts on: the chosen one, or one from Coming up
        property var editing: null // An event to edit, else a new one
        function open(on) {
            if (CalendarService.writable.length === 0) return;
            day = on ?? root.picked;
            editing = null;
            active = true;
        }
        function edit(event) {
            editing = event;
            active = true;
        }
        sourceComponent: NewEventCard {
            day: newEvent.day
            editing: newEvent.editing
            today: root.today
            now: root.now
            onDone: {
                newEvent.active = false;
                root.forceActiveFocus();
            }
        }
    }
}
