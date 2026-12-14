import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls.Basic

/**
 * The calendar window's content (W1d, A): ‹ Today › in one capsule and the month in the header, and on the right
 * Month | Week | Year, search, a quiet sync button (words only while it syncs, sends, waits or something's wrong), New event
 * and Close. Under it the month, each day with its events' names, and beside it the chosen day's card, the six weeks
 * after it and your calendars in one capsule. The next event is lit in both. New event opens a card over it.
 * Week (W2d): the chosen day's week across the whole window, its hours (WeekView.qml), ‹ › a week at a time; what
 * a search finds shows beside it. Year (G8): the twelve months small (YearView.qml), ‹ › a year at a time, a day clicked
 * opening in Month. Beside the month's name, the nearest event pinned to count down to (the rest in its tooltip).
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
    // Month, Week or Year, as it was left last time
    readonly property string view: ["week", "year"].includes(Config.options.calendar.view) ? Config.options.calendar.view : "month"
    readonly property bool weekly: view === "week"
    readonly property bool yearly: view === "year"
    function setView(v) { Config.options.calendar.view = v; }
    readonly property var weekFirst: new Date(picked.getFullYear(), picked.getMonth(), picked.getDate() - (picked.getDay() - weekStart + 7) % 7)
    readonly property var weekLast: new Date(weekFirst.getFullYear(), weekFirst.getMonth(), weekFirst.getDate() + 6)
    readonly property bool searchShown: searchField.text.trim().length >= 2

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
    function step(n) { // ‹ ›: a month, in Week a week, in Year a year
        if (weekly) pick(new Date(picked.getFullYear(), picked.getMonth(), picked.getDate() + 7 * n));
        else if (yearly) goMonth(12 * n);
        else goMonth(n);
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
    // The month's days and six weeks after them, for what's coming up after its last days. In Year, the whole year
    function load(refresh) {
        if (!shown || !month || !gridEnd) return;
        if (yearly) CalendarService.load(new Date(month.getFullYear(), 0, 1), new Date(month.getFullYear() + 1, 0, 1 + 42), refresh);
        else CalendarService.load(gridStart, new Date(gridEnd.getFullYear(), gridEnd.getMonth(), gridEnd.getDate() + 42), refresh);
    }
    function takeShowDay() { // A day asked for (a reminder's Open, the bar, the clock's drop-down): shown in Month or Week
        const day = CalendarService.showDay;
        if (!day) return;
        CalendarService.showDay = null;
        if (yearly) setView("month");
        pick(day);
    }

    onShownChanged: if (shown) {
        tick();
        searchField.text = "";
        newEvent.active = false;
        goToday();
        takeShowDay();
        load(true); // At once from what's here, then whatever's changed since
        forceActiveFocus();
    }
    Connections {
        target: CalendarService
        function onShowDayChanged() { if (root.shown) root.takeShowDay(); }
    }
    onGridStartChanged: load()
    onRowsChanged: load()
    onYearlyChanged: load()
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

    // Esc: the card (or the week's open event), else the window. Arrows: a day / a week. Page Up / Down: a month.
    // T: today. M / W / Y: Month / Week / Year. Ctrl+N: New event. Ctrl+F or /: search. Ctrl+Z: undo the last change
    Keys.onPressed: event => {
        const step = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 }[event.key];
        if (event.key === Qt.Key_Escape) { if (weekLoader.item?.opened) weekLoader.item.close(); else root.close(); }
        else if (step !== undefined) root.pick(new Date(picked.getFullYear(), picked.getMonth(), picked.getDate() + step));
        else if (event.key === Qt.Key_PageUp) root.goMonth(yearly ? -12 : -1);
        else if (event.key === Qt.Key_PageDown) root.goMonth(yearly ? 12 : 1);
        else if (event.key === Qt.Key_T) root.goToday();
        else if (event.key === Qt.Key_M && !(event.modifiers & Qt.ControlModifier)) root.setView("month");
        else if (event.key === Qt.Key_W && !(event.modifiers & Qt.ControlModifier)) root.setView("week");
        else if (event.key === Qt.Key_Y && !(event.modifiers & Qt.ControlModifier)) root.setView("year");
        else if (event.key === Qt.Key_N && event.modifiers & Qt.ControlModifier) newEvent.open();
        else if (event.key === Qt.Key_Z && event.modifiers & Qt.ControlModifier && CalendarService.lastChange) CalendarService.undo();
        else if ((event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier) || event.key === Qt.Key_Slash) searchField.forceActiveFocus();
        else return;
        event.accepted = true;
    }

    // What the header says about the chosen day
    readonly property var dayEvents: { CalendarService.byDay; return CalendarService.eventsOn(picked); }
    // The next event (or the one on now) from here on, today's all day ones aside: lit in the month and the list
    readonly property var nextEvent: {
        const t = today.getTime();
        let best = null, at = Infinity;
        for (const e of CalendarService.shown) {
            if (e.allDay ? e.first <= t : e.end <= now) continue;
            const start = e.allDay ? e.first : e.start;
            if (start < at) { best = e; at = start; }
        }
        return best;
    }
    function until(e) { // "In 1 h 40 min", "In 5 min", "Now"; another day, "Tomorrow", "In 6 days"
        const days = Math.round((e.first - today.getTime()) / 86400000);
        if (e.allDay || days > 0 && e.start - now > 12 * 3600000)
            return days === 1 ? Translation.tr("Tomorrow") : Translation.tr("In %1 days").arg(days);
        const minutes = Math.ceil((e.start - now) / 60000);
        if (minutes <= 0) return Translation.tr("Now");
        const h = Math.floor(minutes / 60), m = minutes % 60;
        return h === 0 ? Translation.tr("In %1 min").arg(m) : m === 0 ? Translation.tr("In %1 h").arg(h) : Translation.tr("In %1 h %2 min").arg(h).arg(m);
    }
    // Changes not on the server yet: how many, while it can't be reached
    readonly property int waitingCount: CalendarService.outbox.length
    readonly property bool waiting: CalendarService.offline && waitingCount > 0
    readonly property bool problem: CalendarService.sendError !== "" || (!waiting && CalendarService.error !== "")
    // Worth words beside the cloud: syncing, sending, waiting or something wrong. Synced, the cloud alone (its tooltip says when)
    readonly property bool syncNews: problem || waiting || CalendarService.sending || CalendarService.syncing
    readonly property string syncLine: CalendarService.sendError !== "" ? CalendarService.sendError
        : waiting ? (waitingCount === 1 ? Translation.tr("1 change waiting to send") : Translation.tr("%1 changes waiting to send").arg(waitingCount))
        : CalendarService.sending ? Translation.tr("Sending")
        : CalendarService.syncing ? Translation.tr("Syncing")
        : CalendarService.error !== "" ? CalendarService.error
        : CalendarService.lastSync === 0 ? Translation.tr("Not synced yet")
        : now - CalendarService.lastSync < 60000 ? Translation.tr("Synced just now")
        : Translation.tr("Synced %1 min ago").arg(Math.round((now - CalendarService.lastSync) / 60000))

    Item { // The header: ‹ Today › and the month (its year dim), then sync, New event, Close
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        height: 56
        Row { // ‹ Today › in one capsule, then the month (its year dim)
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 16
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: navRow.implicitWidth + 6
                height: 38
                radius: 19
                color: Appearance.ink(0.06)
                border { width: 1; color: Appearance.ink(0.1) }
                Row {
                    id: navRow
                    anchors.centerIn: parent
                    RoundButton { symbol: "chevron_left"; implicitWidth: 32; implicitHeight: 32; colBackground: "transparent"; onClicked: root.step(-1) }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 16; color: Appearance.ink(0.14) }
                    RippleButton {
                        id: todayButton
                        readonly property bool here: root.isToday && (root.weekly || (root.yearly || root.month.getMonth() === root.today.getMonth()) && root.month.getFullYear() === root.today.getFullYear())
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: 32
                        implicitWidth: todayText.implicitWidth + 24
                        buttonRadius: 16
                        colBackground: "transparent"
                        colBackgroundHover: Appearance.colors.colWellRowActive
                        onClicked: root.goToday()
                        contentItem: StyledText {
                            id: todayText
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: Translation.tr("Today")
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            color: todayButton.here ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
                        }
                    }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 16; color: Appearance.ink(0.14) }
                    RoundButton { symbol: "chevron_right"; implicitWidth: 32; implicitHeight: 32; colBackground: "transparent"; onClicked: root.step(1) }
                }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                StyledText {
                    id: monthName
                    // Week: "December 20 – 26", "Dec 27 – Jan 2". Year: the year
                    text: root.yearly ? Qt.formatDate(root.month, "yyyy")
                        : !root.weekly ? Qt.formatDate(root.month, "MMMM")
                        : root.weekFirst.getMonth() === root.weekLast.getMonth() ? `${Qt.formatDate(root.weekFirst, "MMMM d")} – ${root.weekLast.getDate()}`
                        : `${Qt.formatDate(root.weekFirst, "MMM d")} – ${Qt.formatDate(root.weekLast, "MMM d")}`
                    font.pixelSize: 24
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    visible: !root.yearly
                    anchors.baseline: monthName.baseline
                    text: Qt.formatDate(root.weekly ? root.weekLast : root.month, "yyyy")
                    font.pixelSize: 24
                    color: Appearance.colors.colSubtextGlass
                }
                RippleButton { // The nearest countdown (G7): "Christmas · 10 days", the rest in its tooltip; clicked, its day
                    id: countdownButton
                    readonly property var countdown: CalendarService.countdowns[0] ?? null
                    visible: countdown !== null
                    anchors.verticalCenter: monthName.verticalCenter
                    implicitHeight: 32
                    implicitWidth: countdownRow.implicitWidth + 24
                    buttonRadius: 16
                    colBackground: Appearance.ink(0.06)
                    colBackgroundHover: Appearance.colors.colWellRowActive
                    colRipple: Appearance.colors.colWellRowActive
                    onClicked: { if (root.yearly) root.setView("month"); root.pick(new Date(countdown.day)); }
                    StyledToolTip {
                        extraVisibleCondition: CalendarService.countdowns.length > 1
                        text: CalendarService.countdowns.slice(1).map(c => `${c.title} · ${CalendarService.countdownText(c)}`).join("\n")
                    }
                    contentItem: Item {
                        Row {
                            id: countdownRow
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "hourglass_top"
                                iconSize: 16
                                color: countdownButton.countdown?.colour ?? Appearance.colors.colPrimary
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 180)
                                elide: Text.ElideRight
                                text: countdownButton.countdown?.title ?? ""
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: countdownButton.countdown ? CalendarService.countdownText(countdownButton.countdown) : ""
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                }
            }
        }
        Row {
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 10
            Rectangle { // Month | Week | Year
                anchors.verticalCenter: parent.verticalCenter
                width: viewRow.implicitWidth + 6
                height: 38
                radius: 19
                color: Appearance.ink(0.06)
                border { width: 1; color: Appearance.ink(0.1) }
                Row {
                    id: viewRow
                    anchors.centerIn: parent
                    spacing: 2
                    Repeater {
                        model: [["month", Translation.tr("Month"), "M"], ["week", Translation.tr("Week"), "W"], ["year", Translation.tr("Year"), "Y"]]
                        RippleButton {
                            id: viewButton
                            required property var modelData
                            readonly property bool on: modelData[0] === root.view
                            implicitHeight: 32
                            implicitWidth: viewText.implicitWidth + 28
                            buttonRadius: 16
                            colBackground: on ? Appearance.colors.colPrimary : "transparent"
                            colBackgroundHover: on ? Appearance.colors.colPrimaryHover : Appearance.colors.colWellRowActive
                            colRipple: on ? Appearance.colors.colPrimaryActive : Appearance.colors.colWellRowActive
                            onClicked: root.setView(modelData[0])
                            StyledToolTip { text: `${viewButton.modelData[1]} (${viewButton.modelData[2]})` }
                            contentItem: StyledText {
                                id: viewText
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: viewButton.modelData[1]
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.DemiBold
                                color: viewButton.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                            }
                        }
                    }
                }
            }
            Rectangle { // Search: your events a year either side, shown beside the month in place of the day
                visible: CalendarService.setUp
                anchors.verticalCenter: parent.verticalCenter
                width: 240
                height: 38
                radius: 19
                color: Appearance.ink(searchField.activeFocus ? 0.09 : 0.06)
                border { width: 1; color: searchField.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4) : Appearance.ink(0.1) }
                MaterialSymbol {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: CalendarService.searching ? "progress_activity" : "search"
                    iconSize: 18
                    color: searchField.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                }
                TextField {
                    id: searchField
                    anchors { left: parent.left; right: clearSearch.left; leftMargin: 38; verticalCenter: parent.verticalCenter }
                    height: parent.height
                    padding: 0
                    verticalAlignment: TextInput.AlignVCenter
                    placeholderText: Translation.tr("Search events")
                    color: Appearance.colors.colOnLayer0
                    placeholderTextColor: Appearance.colors.colSubtextGlass
                    selectionColor: Appearance.colors.colSecondaryContainer
                    selectedTextColor: Appearance.colors.colOnSecondaryContainer
                    font.family: Appearance.font.family.main
                    font.pixelSize: Appearance.font.pixelSize.small
                    renderType: Text.QtRendering
                    background: null
                    onTextChanged: searchDelay.restart()
                    Keys.onEscapePressed: { text = ""; root.forceActiveFocus(); }
                    Timer { id: searchDelay; interval: 350; onTriggered: CalendarService.search(searchField.text) }
                }
                RoundButton {
                    id: clearSearch
                    visible: searchField.text !== ""
                    anchors { right: parent.right; rightMargin: 4 }
                    implicitWidth: 30
                    implicitHeight: 30
                    symbol: "close"
                    colBackground: "transparent"
                    onClicked: { searchField.text = ""; root.forceActiveFocus(); }
                }
            }
            RippleButton { // Where the sync stands: a quiet cloud, with words when there's news; clicked, syncs
                id: syncButton
                visible: CalendarService.setUp
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 36
                implicitWidth: root.syncNews ? syncRow.implicitWidth + 24 : 36
                buttonRadius: 18
                colBackground: Appearance.colors.colWellRowHover
                colBackgroundHover: Appearance.colors.colWellRowActive
                colRipple: Appearance.colors.colWellRowActive
                enabled: !CalendarService.syncing && !CalendarService.sending
                onClicked: { CalendarService.sendError = ""; CalendarService.sync(); }
                StyledToolTip { text: root.syncLine; extraVisibleCondition: !root.syncNews && syncButton.hovered }
                contentItem: Item {
                    Row {
                        id: syncRow
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.problem ? "cloud_off" : root.waiting || CalendarService.sending ? "cloud_upload"
                                : CalendarService.syncing ? "sync" : "cloud_done"
                            iconSize: 18
                            color: root.problem ? Appearance.colors.colError : root.waiting ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant
                        }
                        StyledText {
                            visible: root.syncNews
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
            LitButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: CalendarService.writable.length > 0
                symbol: "add"
                label: Translation.tr("New event")
                onClicked: newEvent.open()
            }
            RoundButton { symbol: "close"; onClicked: root.close() }
        }
    }

    component RoundButton: RippleButton { // Round, as the control centre's close: ‹ › and ×, the glyph's ink centred
        id: roundButton
        property string symbol
        anchors.verticalCenter: parent?.verticalCenter
        implicitWidth: 36
        implicitHeight: 36
        buttonRadius: 18
        colBackground: Appearance.colors.colWellRowHover
        colBackgroundHover: Appearance.colors.colWellRowActive
        colRipple: Appearance.colors.colWellRowActive
        padding: 0
        contentItem: Item {
            id: roundBox
            TextMetrics { id: ink; font: glyph.font; text: glyph.text }
            MaterialSymbol {
                id: glyph
                x: Math.round((roundBox.width - ink.tightBoundingRect.width) / 2 - ink.tightBoundingRect.x)
                anchors.verticalCenter: parent.verticalCenter
                text: roundButton.symbol
                iconSize: roundButton.symbol === "close" ? 18 : 20
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
    }

    CalendarCard {
        id: monthCard
        anchors { left: parent.left; top: header.bottom; bottom: parent.bottom; leftMargin: 10; topMargin: 8; bottomMargin: 10 }
        width: (root.weekly || root.yearly) && !root.searchShown ? root.width - 20 : Math.round((root.width - 30) * 0.71)
        Loader { // The week, built while it's shown
            id: weekLoader
            anchors.fill: parent
            active: root.weekly
            sourceComponent: WeekView {
                first: root.weekFirst
                picked: root.picked
                today: root.today
                now: root.now
                nextEvent: root.nextEvent
                untilText: root.nextEvent ? root.until(root.nextEvent) : ""
                onDayChosen: day => root.pick(day)
                onAddAt: (day, from, to) => newEvent.open(day, from, to)
                onEditClicked: event => newEvent.edit(event)
                onDuplicateClicked: event => newEvent.duplicate(event)
            }
        }
        Loader { // The year, built while it's shown
            anchors.fill: parent
            active: root.yearly
            sourceComponent: YearView {
                year: root.month.getFullYear()
                picked: root.picked
                today: root.today
                weekStart: root.weekStart
                onDayChosen: day => { root.setView("month"); root.pick(day); }
            }
        }
        MonthView {
            visible: !root.weekly && !root.yearly
            anchors.fill: parent
            month: root.month
            picked: root.picked
            today: root.today
            gridStart: root.gridStart
            rows: root.rows
            weekStart: root.weekStart
            nextEvent: root.nextEvent
            onDayChosen: day => root.pick(day)
            onAddOn: day => newEvent.open(day)
        }
    }

    CalendarCard {
        visible: !root.weekly && !root.yearly || root.searchShown
        anchors { left: monthCard.right; right: parent.right; top: header.bottom; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; topMargin: 8; bottomMargin: 10 }
        DayList {
            anchors.fill: parent
            day: root.picked
            today: root.today
            now: root.now
            events: root.dayEvents
            nextEvent: root.nextEvent
            untilText: root.nextEvent ? root.until(root.nextEvent) : ""
            onAddClicked: newEvent.open(root.picked)
            onEditClicked: event => newEvent.edit(event)
            onDuplicateClicked: event => newEvent.duplicate(event)
            onDayPicked: day => root.pick(day)
            query: root.searchShown ? searchField.text.trim() : ""
        }
    }

    UndoBar {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
        z: 10
    }

    Loader { // New event: a card over the window
        id: newEvent
        anchors.fill: parent
        active: false
        property var day: root.picked // The day it starts on: the chosen one, or one from Coming up
        property var editing: null // An event to edit, else a new one
        property var copyOf: null // An event to start a new one from (Duplicate)
        property int from: -1 // Minutes from midnight it starts and ends at (a slot from the week), else -1
        property int to: -1
        function open(on, start, end) {
            if (CalendarService.writable.length === 0) return;
            day = on ?? root.picked;
            from = start ?? -1;
            to = end ?? -1;
            editing = null;
            copyOf = null;
            active = true;
        }
        function edit(event) {
            editing = event;
            copyOf = null;
            active = true;
        }
        function duplicate(event) {
            if (CalendarService.writable.length === 0) return;
            day = new Date(event.first);
            editing = null;
            copyOf = CalendarService.writable.some(c => c.href === event.calendar) ? event
                : Object.assign({}, event, { calendar: CalendarService.defaultCalendar }); // From a read-only one: into yours
            active = true;
        }
        sourceComponent: NewEventCard {
            day: newEvent.day
            editing: newEvent.editing
            copyOf: newEvent.copyOf
            startAt: newEvent.from
            endAt: newEvent.to
            today: root.today
            now: root.now
            onDone: {
                newEvent.active = false;
                root.forceActiveFocus();
            }
        }
    }
}
