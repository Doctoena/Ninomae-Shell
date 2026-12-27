import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls.Basic

/**
 * The calendar window's content: the header's joined glass pieces, ‹ | the month (a line about it under, a
 * picker when clicked) | › and on the right Month | Week | Year, search with the sync in its end joined to +, and Close.
 * Under it the month on one surface (MonthView.qml, today lit) and beside it the chosen day, what's next, the
 * countdowns and the six weeks after it (DayList.qml). New event opens a card over it.
 * Week: the chosen day's week across the whole window, its hours (WeekView.qml), ‹ › a week at a time; what
 * a search finds shows beside it. Year: the twelve months small (YearView.qml), ‹ › a year at a time, a day clicked
 * opening in Month.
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
        if (CalendarService.adding) {
            CalendarService.adding = false;
            newEvent.open(day);
        }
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
        return Translation.tr("In %1").arg(CalendarService.soon(e.start - now));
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

    // ═══════ The header: the shell bar's joined glass pieces. Left, ‹ | the month ⌄ with a line about it | ›
    // (and Today once you've moved away); the month's piece drops a picker. Right, Month | Week | Year (the chosen
    // lit), search joined to a lit +, and Close ═══════
    readonly property bool here: isToday && (weekly || (yearly || month.getMonth() === today.getMonth()) && month.getFullYear() === today.getFullYear())
    // The line under the month's name: the sync when there's news, else how many events and the nearest countdown
    readonly property int eventCount: {
        const from = yearly ? new Date(month.getFullYear(), 0, 1).getTime() : weekly ? weekFirst.getTime() : month.getTime();
        const to = yearly ? new Date(month.getFullYear() + 1, 0, 1).getTime() : weekly ? weekLast.getTime() + 86400000
            : new Date(month.getFullYear(), month.getMonth() + 1, 1).getTime();
        return CalendarService.shown.filter(e => e.first < to && e.last >= from).length;
    }
    readonly property var countdown: CalendarService.countdowns[0] ?? null
    readonly property string countdownLine: !countdown ? "" : countdown.days === 0 ? Translation.tr("%1 today").arg(countdown.title)
        : countdown.days === 1 ? Translation.tr("%1 tomorrow").arg(countdown.title) : Translation.tr("%1 in %2 days").arg(countdown.title).arg(countdown.days)

    Item {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        height: 40
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Piece { first: true; implicitWidth: 40; onClicked: root.step(-1); Glyph { symbol: "chevron_left" } }
            Piece { // The month (in Week its days, in Year the year), a line about it under; clicked, the picker
                id: titlePiece
                implicitWidth: Math.max(200, titleCol.implicitWidth + 40)
                open: picker.visible
                onClicked: picker.toggle()
                Column {
                    id: titleCol
                    anchors.centerIn: parent
                    spacing: -3
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6
                        StyledText {
                            id: monthName
                            text: root.yearly ? Qt.formatDate(root.month, "yyyy")
                                : !root.weekly ? Qt.formatDate(root.month, "MMMM")
                                : root.weekFirst.getMonth() === root.weekLast.getMonth() ? `${Qt.formatDate(root.weekFirst, "MMMM d")} – ${root.weekLast.getDate()}`
                                : `${Qt.formatDate(root.weekFirst, "MMM d")} – ${Qt.formatDate(root.weekLast, "MMM d")}`
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            visible: !root.yearly
                            anchors.baseline: monthName.baseline
                            text: Qt.formatDate(root.weekly ? root.weekLast : root.month, "yyyy")
                            font.pixelSize: 16
                            color: Appearance.colors.colSubtextGlass
                        }
                        MaterialSymbol {
                            anchors.verticalCenter: monthName.verticalCenter
                            text: picker.visible ? "expand_less" : "expand_more"
                            iconSize: 16
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 4
                        MaterialSymbol {
                            visible: !root.syncNews && root.countdown !== null
                            anchors.verticalCenter: parent.verticalCenter
                            text: "hourglass_top"
                            iconSize: 11
                            color: root.countdown?.colour ?? Appearance.colors.colPrimary
                        }
                        StyledText {
                            width: Math.min(implicitWidth, 300)
                            elide: Text.ElideRight
                            text: root.syncNews ? root.syncLine
                                : [root.eventCount === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(root.eventCount), root.countdownLine].filter(s => s).join(" · ")
                            font.pixelSize: 11
                            color: root.problem ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                        }
                    }
                }
            }
            Piece { last: root.here; implicitWidth: 40; onClicked: root.step(1); Glyph { symbol: "chevron_right" } }
            Piece { // Today: there once you've moved away from it
                visible: !root.here
                last: true
                implicitWidth: todayText.implicitWidth + 28
                onClicked: root.goToday()
                StyledToolTip { text: Translation.tr("Today (T)") }
                StyledText {
                    id: todayText
                    anchors.centerIn: parent
                    text: Translation.tr("Today")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
            }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Row { // Month | Week | Year
                spacing: 3
                Repeater {
                    model: [["month", Translation.tr("Month"), "M"], ["week", Translation.tr("Week"), "W"], ["year", Translation.tr("Year"), "Y"]]
                    Piece {
                        id: viewPiece
                        required property var modelData
                        required property int index
                        first: index === 0
                        last: index === 2
                        lit: modelData[0] === root.view
                        implicitWidth: viewText.implicitWidth + 36
                        onClicked: root.setView(modelData[0])
                        StyledToolTip { text: `${viewPiece.modelData[1]} (${viewPiece.modelData[2]})` }
                        StyledText {
                            id: viewText
                            anchors.centerIn: parent
                            text: viewPiece.modelData[1]
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: viewPiece.lit ? Font.DemiBold : Font.Normal
                            color: viewPiece.lit ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                        }
                    }
                }
            }
            Row { // Search (your events a year either side), the sync in its end; + joined to it
                visible: CalendarService.setUp
                spacing: 3
                Piece {
                    first: true
                    last: CalendarService.writable.length === 0
                    implicitWidth: 250
                    open: searchField.activeFocus
                    onClicked: searchField.forceActiveFocus()
                    MaterialSymbol {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: CalendarService.searching ? "progress_activity" : "search"
                        iconSize: 17
                        color: searchField.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                    }
                    TextField {
                        id: searchField
                        anchors { left: parent.left; right: searchEnd.left; leftMargin: 40; rightMargin: 4; verticalCenter: parent.verticalCenter }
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
                    Item { // Its end: clear while searching, else where the sync stands (clicked, syncs)
                        id: searchEnd
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        width: 30
                        height: 30
                        RoundButton {
                            visible: searchField.text !== ""
                            anchors.centerIn: parent
                            implicitWidth: 28
                            implicitHeight: 28
                            symbol: "close"
                            colBackground: "transparent"
                            onClicked: { searchField.text = ""; root.forceActiveFocus(); }
                        }
                        RippleButton {
                            visible: searchField.text === ""
                            anchors.centerIn: parent
                            implicitWidth: 28
                            implicitHeight: 28
                            buttonRadius: 14
                            padding: 0
                            colBackground: "transparent"
                            colBackgroundHover: Appearance.colors.colWellRowActive
                            colRipple: Appearance.colors.colWellRowActive
                            enabled: !CalendarService.syncing && !CalendarService.sending
                            onClicked: { CalendarService.sendError = ""; CalendarService.sync(); }
                            StyledToolTip { text: root.syncLine }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: root.problem ? "cloud_off" : root.waiting || CalendarService.sending ? "cloud_upload"
                                    : CalendarService.syncing ? "sync" : "cloud_done"
                                iconSize: 16
                                color: root.problem ? Appearance.colors.colError : root.waiting ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                }
                MouseArea { // New event: a solid accent disc in a glow ring
                    id: addButton
                    visible: CalendarService.writable.length > 0
                    implicitWidth: 40
                    implicitHeight: 40
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: newEvent.open()
                    StyledToolTip { text: Translation.tr("New event (Ctrl+N)"); extraVisibleCondition: addButton.containsMouse }
                    Rectangle { anchors.fill: parent; radius: width / 2; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78) }
                    Rectangle {
                        anchors { fill: parent; margins: 3 }
                        radius: width / 2
                        color: addButton.pressed ? Appearance.colors.colPrimaryActive : addButton.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                    }
                    Glyph { symbol: "add"; color: Appearance.colors.colOnPrimary }
                }
            }
            RoundButton { symbol: "close"; onClicked: root.close() }
        }
    }

    // The month's piece drops this: the year (‹ › a year), its twelve months; one clicked is shown
    MouseArea { // A click beside it closes it
        anchors.fill: parent
        visible: picker.visible
        z: 20
        onClicked: picker.visible = false
    }
    Rectangle {
        id: picker
        property int year: root.month.getFullYear()
        function toggle() {
            year = root.month.getFullYear();
            visible = !visible;
        }
        visible: false
        z: 21
        x: header.x + titlePiece.x
        y: header.y + header.height + 6
        width: 300
        height: pickerCol.implicitHeight + 20
        radius: 18
        color: Appearance.colors.colLayer2
        border { width: 1; color: Appearance.ink(0.12) } // Over the month: the fine rim keeps it apart
        MouseArea { anchors.fill: parent } // Clicks on it stay on it
        Column {
            id: pickerCol
            x: 10
            y: 10
            width: parent.width - 20
            spacing: 8
            Item {
                width: parent.width
                height: 32
                RoundButton { anchors.left: parent.left; implicitWidth: 32; implicitHeight: 32; symbol: "chevron_left"; onClicked: picker.year-- }
                StyledText {
                    anchors.centerIn: parent
                    text: picker.year
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.DemiBold
                    color: picker.year === root.today.getFullYear() ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                }
                RoundButton { anchors.right: parent.right; implicitWidth: 32; implicitHeight: 32; symbol: "chevron_right"; onClicked: picker.year++ }
            }
            Grid {
                columns: 4
                spacing: 4
                Repeater {
                    model: 12
                    RippleButton {
                        id: monthButton
                        required property int index
                        readonly property bool shownNow: picker.year === root.month.getFullYear() && index === root.month.getMonth()
                        readonly property bool thisMonth: picker.year === root.today.getFullYear() && index === root.today.getMonth()
                        implicitWidth: (pickerCol.width - 12) / 4
                        implicitHeight: 34
                        buttonRadius: 10
                        padding: 0
                        colBackground: shownNow ? Appearance.colors.colPrimary : "transparent"
                        colBackgroundHover: shownNow ? Appearance.colors.colPrimaryHover : Appearance.colors.colWellRowActive
                        colRipple: shownNow ? Appearance.colors.colPrimaryActive : Appearance.colors.colWellRowActive
                        onClicked: {
                            picker.visible = false;
                            if (root.weekly) root.setView("month");
                            root.month = new Date(picker.year, index, 1);
                            root.picked = thisMonth ? root.today : root.month;
                        }
                        contentItem: StyledText {
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: Qt.locale().monthName(monthButton.index, Locale.ShortFormat)
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: monthButton.shownNow || monthButton.thisMonth ? Font.DemiBold : Font.Normal
                            color: monthButton.shownNow ? Appearance.colors.colOnPrimary : monthButton.thisMonth ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                        }
                    }
                }
            }
        }
    }

    // A piece of the header: a flat ink piece with the shell's fine rim, its outer ends round, the sides it shares 4 px;
    // lit (the chosen view) and open (the month's picker, search while typing), tinted in the accent
    component Piece: MouseArea {
        id: piece
        property bool first: false
        property bool last: false
        property bool lit: false
        property bool open: false
        default property alias content: pieceBody.data
        implicitHeight: 40
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle {
            id: pieceBody
            anchors.fill: parent
            readonly property bool hovered: piece.containsMouse // For a tooltip set in it
            topLeftRadius: piece.first ? height / 2 : 4
            bottomLeftRadius: piece.first ? height / 2 : 4
            topRightRadius: piece.last ? height / 2 : 4
            bottomRightRadius: piece.last ? height / 2 : 4
            color: piece.lit || piece.open ? ColorUtils.transparentize(Appearance.colors.colPrimary, piece.containsMouse ? 0.78 : 0.84)
                : Appearance.ink(piece.pressed ? 0.12 : piece.containsMouse ? 0.08 : 0.045)
            // The fine rim: the accent's own on lit and open ones, brighter under the pointer
            border {
                width: 1
                color: piece.lit || piece.open ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.65)
                    : Appearance.ink(piece.containsMouse ? 0.14 : 0.08)
            }
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        }
    }
    component Glyph: MaterialSymbol { // A piece's symbol, centred
        property string symbol
        anchors.centerIn: parent
        text: symbol
        iconSize: 20
        color: Appearance.colors.colOnLayer0
    }

    component RoundButton: RippleButton { // Round, as the control centre's close: ‹ › and ×, the glyph's ink centred
        id: roundButton
        property string symbol
        anchors.verticalCenter: parent?.verticalCenter
        implicitWidth: 36
        implicitHeight: 36
        buttonRadius: 18
        colBackground: Appearance.ink(0.045)
        colBackgroundHover: Appearance.ink(0.08)
        colRipple: Appearance.ink(0.12)
        padding: 0
        Rectangle { // Its fine rim, brighter when pointed at
            visible: roundButton.colBackground.a > 0
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border { width: 1; color: Appearance.ink(roundButton.hovered ? 0.14 : 0.08) }
        }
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
        anchors { left: parent.left; top: header.bottom; bottom: parent.bottom; leftMargin: 12; topMargin: 12; bottomMargin: 12 }
        width: (root.weekly || root.yearly) && !root.searchShown ? root.width - 24 : Math.round((root.width - 36) * 0.71)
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

    Item { // The side list: its pieces straight on the window
        visible: !root.weekly && !root.yearly || root.searchShown
        anchors { left: monthCard.right; right: parent.right; top: header.bottom; bottom: parent.bottom; leftMargin: 12; rightMargin: 12; topMargin: 12; bottomMargin: 12 }
        DayList {
            anchors.fill: parent
            day: root.picked
            today: root.today
            now: root.now
            events: root.dayEvents
            nextEvent: root.nextEvent
            onEditClicked: event => newEvent.edit(event)
            onDuplicateClicked: event => newEvent.duplicate(event)
            onDayPicked: day => root.pick(day)
            onAddClicked: day => newEvent.open(day)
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
