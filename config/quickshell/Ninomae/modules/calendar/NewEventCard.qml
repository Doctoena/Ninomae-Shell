import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls.Basic

/**
 * New event, over the calendar window (C1 + T3): its name, then two sections of flat rows, each an icon squircle,
 * what it is and its value on the right, hairlines between.
 *
 * When: the day (and how far off), a click opens a month to pick it in (Today, Tomorrow, Next week under it, the
 * repeats ringed); the time, from | to in one capsule split by a hairline (typed: "7", "7pm", "19:30"…), and its
 * length in a lit chip beside it that opens a short list and moves the end; all day; whether it repeats, folded to
 * what that means ("Every Thursday"), opened in place: Never | Daily | Weekly | 2 weeks | Monthly | Yearly and how
 * many times. Details: a reminder (folded, opened in place), which calendar (chips in their colours, those you can
 * add to), where and notes, typed right in their rows. Save in the accent; Enter saves (but in the notes), Esc closes
 * what's open, then the card; a click beside the card cancels. Saved, the calendar syncs and shows it. When the
 * server can't be reached it closes all the same: the event waits, and goes when it can.
 *
 * With `editing` (an event from the calendar), Edit event: the same, filled in, in the calendar it's in. One over
 * several days keeps its length. One that repeats: Just this one | Every repeat at the top (this one, first), all
 * day or not as it is: every repeat moves as far as this one does. Its repeat itself isn't changed here.
 */
Item {
    id: root
    property var day // The day chosen in the month: where it starts
    property var today
    property real now
    property var editing: null // The event being edited; null, a new one
    signal done()

    readonly property bool repeats: editing?.repeats ?? false
    property string scope: "one" // One that repeats: "one" (this day) or "all" (every repeat)
    // A new one repeating: "" (never), DAILY, WEEKLY, FORTNIGHTLY, MONTHLY or YEARLY; how many times (0: forever)
    property string repeat: ""
    property int times: 0
    // Daily: the weekdays left out (getDay numbers). The day it starts on can't be: a repeat's first day always counts
    property var skipDays: []
    readonly property var skipped: repeat === "DAILY" ? skipDays.filter(d => d !== when.getDay()) : []
    function toggleDay(d) { skipDays = skipDays.includes(d) ? skipDays.filter(x => x !== d) : [...skipDays, d]; }
    function dayList(days) { // In the week's order: one in full ("Wednesday"), more short ("Mon, Wed and Fri") to fit the row
        const start = Config.options.calendar.weekStart;
        const format = days.length > 1 ? Locale.ShortFormat : Locale.LongFormat;
        const names = days.slice().sort((a, b) => (a - start + 7) % 7 - (b - start + 7) % 7).map(d => Qt.locale().dayName(d, format));
        return names.length < 2 ? names.join("") : Translation.tr("%1 and %2").arg(names.slice(0, -1).join(", ")).arg(names[names.length - 1]);
    }
    readonly property var repeats_: [
        { value: "", label: Translation.tr("Never") }, { value: "DAILY", label: Translation.tr("Daily") },
        { value: "WEEKLY", label: Translation.tr("Weekly") }, { value: "FORTNIGHTLY", label: Translation.tr("2 weeks") },
        { value: "MONTHLY", label: Translation.tr("Monthly") }, { value: "YEARLY", label: Translation.tr("Yearly") }]
    function ordinal(n) { return n + ([11, 12, 13].includes(n % 100) ? "th" : ["th", "st", "nd", "rd"][n % 10] ?? "th"); }
    readonly property string repeatLine: { // What it means, from the day it starts
        const day = Qt.formatDate(when, "dddd");
        switch (repeat) {
        case "DAILY": {
            const off = skipped, kept = [0, 1, 2, 3, 4, 5, 6].filter(d => !off.includes(d));
            if (off.length === 0) return Translation.tr("Every day");
            if (off.length === 2 && off.includes(0) && off.includes(6)) return Translation.tr("Every weekday");
            return kept.length <= 3 ? Translation.tr("Every %1").arg(dayList(kept)) : Translation.tr("Every day but %1").arg(dayList(off));
        }
        case "WEEKLY": return Translation.tr("Every %1").arg(day);
        case "FORTNIGHTLY": return Translation.tr("Every second %1").arg(day);
        case "MONTHLY": return Translation.tr("Every month on the %1").arg(ordinal(when.getDate()));
        case "YEARLY": return Translation.tr("Every year on %1").arg(Qt.formatDate(when, "d MMMM"));
        }
        return Translation.tr("Never");
    }
    // A day the repeat lands on, after the first (ringed in the month)
    function repeatsOn(d) {
        if (repeat === "" || d <= when) return false;
        const diff = Math.round((d - when) / 86400000);
        let n = -1;
        switch (repeat) {
        case "DAILY": // Counted over the days it's on
            if (skipped.includes(d.getDay())) return false;
            n = 0;
            for (let i = 1; i <= diff; i++) if (!skipped.includes((when.getDay() + i) % 7)) n++;
            break;
        case "WEEKLY": if (diff % 7 === 0) n = diff / 7; break;
        case "FORTNIGHTLY": if (diff % 14 === 0) n = diff / 14; break;
        case "MONTHLY": if (d.getDate() === when.getDate()) n = (d.getFullYear() - when.getFullYear()) * 12 + d.getMonth() - when.getMonth(); break;
        case "YEARLY": if (d.getDate() === when.getDate() && d.getMonth() === when.getMonth()) n = d.getFullYear() - when.getFullYear(); break;
        }
        return n > 0 && (times === 0 || n < times);
    }

    // A reminder, minutes before it starts (-1: none)
    property int alarm: editing?.alarm ?? -1
    readonly property var alarms_: [
        { value: -1, label: Translation.tr("No") }, { value: 10, label: Translation.tr("10 m") }, { value: 30, label: Translation.tr("30 m") },
        { value: 60, label: Translation.tr("1 h") }, { value: 1440, label: Translation.tr("1 day") }]

    property var when: editing ? new Date(editing.first) : new Date(day.getFullYear(), day.getMonth(), day.getDate())
    property bool allDay: editing?.allDay ?? false
    property string calendar: editing ? editing.calendar : CalendarService.defaultCalendar
    property string error: ""
    property string job: "" // The change sent, until saved() says how it went
    // Days after its first it goes on to (one over several days keeps its length)
    readonly property int spanDays: editing ? Math.round((editing.last - editing.first) / 86400000) : 0

    // What's open: a row opened in place, or the month / the lengths over the card
    property bool repeatOpen: false
    property bool remindOpen: false
    property bool pickerOpen: false
    property bool lengthOpen: false
    property var pickerMonth: new Date(when.getFullYear(), when.getMonth(), 1)
    function back() {
        if (pickerOpen || lengthOpen) pickerOpen = lengthOpen = false;
        else root.done();
    }
    function openPicker() {
        lengthOpen = false;
        if (pickerOpen) { pickerOpen = false; return; }
        pickerMonth = new Date(when.getFullYear(), when.getMonth(), 1);
        pickerOpen = true; // Built now, so it has its size: under the row, or over it when there's no room below
        const p = dayRow.mapToItem(root, dayRow.width, dayRow.height);
        picker.x = p.x - picker.width - 6;
        picker.y = p.y + picker.height + 4 > root.height ? p.y - dayRow.height - picker.height - 4 : p.y + 4;
    }
    function openLengths() {
        pickerOpen = false;
        if (lengthOpen) { lengthOpen = false; return; }
        lengthOpen = true;
        const p = lengthChip.mapToItem(root, lengthChip.width, lengthChip.height);
        lengths.x = p.x - lengths.width;
        lengths.y = p.y + lengths.height + 6 > root.height ? p.y - lengthChip.height - lengths.height - 6 : p.y + 6;
    }
    function pickDay(d) {
        when = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        pickerOpen = false;
    }
    function relative(d) { // How far off the day is
        const n = Math.round((d - today) / 86400000);
        if (n === 0) return Translation.tr("Today");
        if (n === 1) return Translation.tr("Tomorrow");
        if (n === -1) return Translation.tr("Yesterday");
        if (n < 0) return n > -14 ? Translation.tr("%1 days ago").arg(-n) : Translation.tr("%1 weeks ago").arg(Math.round(-n / 7));
        return n < 14 ? Translation.tr("in %1 days").arg(n) : Translation.tr("in %1 weeks").arg(Math.round(n / 7));
    }

    // Times in minutes from midnight. Today it starts at the next hour, other days at 9
    function minutesOf(ms) { const d = new Date(ms); return d.getHours() * 60 + d.getMinutes(); }
    property int startMinutes: editing && !editing.allDay ? minutesOf(editing.start)
        : root.today && when.getTime() === today.getTime() ? Math.min(23, new Date(now).getHours() + 1) * 60 : 9 * 60
    property int endMinutes: editing && !editing.allDay ? minutesOf(editing.end) : startMinutes + 60
    function parseTime(text) { // "7", "7pm", "7:30 pm", "19:30", "1930" → minutes, else -1
        const m = text.trim().toLowerCase().replace(/\./g, "").match(/^(\d{1,2})(?::?(\d{2}))?\s*(am|pm|a|p)?$/);
        if (!m) return -1;
        let h = Number(m[1]);
        const min = Number(m[2] ?? 0);
        if (m[3]) {
            if (h < 1 || h > 12) return -1;
            h = h % 12 + (m[3].startsWith("p") ? 12 : 0);
        }
        return h > 23 || min > 59 ? -1 : h * 60 + min;
    }
    function timeText(minutes) { return Qt.formatTime(new Date(2000, 0, 1, Math.floor(minutes / 60) % 24, minutes % 60), Config.options.time.format); }
    // How long it is, as typed (-1: a time that isn't one)
    readonly property int length: {
        const s = parseTime(startField.text), e = parseTime(endField.text);
        return s < 0 || e < 0 ? -1 : (e - s + 1440) % 1440;
    }
    function lengthText(m) {
        if (m < 0) return "–";
        if (m < 60) return Translation.tr("%1 m").arg(m);
        const h = Math.floor(m / 60), rest = m % 60;
        if (rest === 0) return Translation.tr("%1 h").arg(h);
        if (rest === 30) return Translation.tr("%1½ h").arg(h);
        return Translation.tr("%1 h %2 m").arg(h).arg(rest);
    }
    function setLength(m) {
        const s = parseTime(startField.text);
        if (s >= 0) endField.text = timeText((s + m) % 1440);
        lengthOpen = false;
    }
    function alarmText(m) {
        if (m < 0) return Translation.tr("None");
        if (m === 0) return Translation.tr("When it starts");
        if (m < 60) return Translation.tr("%1 min before").arg(m);
        if (m % 1440 === 0) return m === 1440 ? Translation.tr("1 day before") : Translation.tr("%1 days before").arg(m / 1440);
        if (m % 60 === 0) return Translation.tr("%1 h before").arg(m / 60);
        return Translation.tr("%1 h %2 min before").arg(Math.floor(m / 60)).arg(m % 60);
    }

    readonly property bool valid: nameField.text.trim() !== "" && calendar !== ""
        && (allDay || (parseTime(startField.text) >= 0 && parseTime(endField.text) >= 0))

    function save() {
        if (!valid || job !== "") return;
        error = "";
        const y = when.getFullYear(), mo = when.getMonth(), d = when.getDate();
        let event;
        if (allDay) {
            event = { allDay: true, start: CalendarService.key(when), end: CalendarService.key(new Date(y, mo, d + spanDays + 1)) };
        } else {
            const s = parseTime(startField.text), e = parseTime(endField.text);
            const start = new Date(y, mo, d, Math.floor(s / 60), s % 60).getTime();
            let end = new Date(y, mo, d + spanDays, Math.floor(e / 60), e % 60).getTime();
            if (end <= start) end += 86400000; // Ends after midnight
            event = { allDay: false, start: start, end: end };
        }
        event.title = nameField.text.trim();
        event.place = placeField.text.trim();
        // Notes and the reminder go when they're new or changed (the server keeps them as they are otherwise)
        const notes = notesField.text.trim();
        if (!editing || notes !== (editing.notes ?? "")) event.notes = notes;
        if (!editing || alarm !== (editing.alarm ?? -1)) event.alarm = alarm;
        if (!editing && repeat !== "")
            event.repeat = { freq: repeat === "FORTNIGHTLY" ? "WEEKLY" : repeat, interval: repeat === "FORTNIGHTLY" ? 2 : 1, count: times,
                             byday: skipped.length ? [0, 1, 2, 3, 4, 5, 6].filter(d => !skipped.includes(d)).map(d => ["SU", "MO", "TU", "WE", "TH", "FR", "SA"][d]) : [] };
        job = editing ? CalendarService.edit(editing, event, scope) : CalendarService.add(calendar, event);
        if (job === "") error = Translation.tr("It's being sent right now. Try again in a moment");
    }
    Connections {
        target: CalendarService
        function onSaved(job, ok, error) {
            if (job !== root.job) return;
            root.job = "";
            if (ok) root.done();
            else root.error = error;
        }
    }

    Keys.onEscapePressed: root.back()
    Component.onCompleted: nameField.forceActiveFocus()

    Rectangle { // The window dimmed; a click on it cancels
        anchors.fill: parent
        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
        MouseArea {
            anchors.fill: parent
            onClicked: root.done()
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: 500
        height: Math.min(form.implicitHeight + 44, root.height - 32)
        radius: 24
        color: Appearance.colors.colLayer1
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent } // Clicks on the card stay on it
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 40; rightMargin: 40; topMargin: 1 }
            strength: 0.45
        }
        Flickable { // Scrolls only when the window is shorter than the card
            id: scroller
            anchors { fill: parent; margins: 1 }
            clip: true
            contentHeight: form.implicitHeight + 42
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            onContentYChanged: root.pickerOpen = root.lengthOpen = false
            Column {
                id: form
                x: 21
                y: 21
                width: card.width - 44
                spacing: 14

                Row {
                    spacing: 12
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 40
                        height: 40
                        radius: 20
                        color: Appearance.colors.colPrimary
                        EdgeLight {
                            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 8; rightMargin: 8; topMargin: 1 }
                            strength: 0.6
                        }
                        MaterialSymbol { anchors.centerIn: parent; text: root.editing ? "edit_calendar" : "event"; iconSize: 21; fill: 1; color: Appearance.colors.colOnPrimary }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.editing ? Translation.tr("Edit event") : Translation.tr("New event")
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnLayer0
                    }
                }

                Field {
                    id: nameField
                    width: parent.width
                    height: 48
                    placeholderText: Translation.tr("Name")
                    text: root.editing?.title ?? ""
                    font.pixelSize: Appearance.font.pixelSize.normal
                }

                Row { // One that repeats: this day, or every repeat
                    visible: root.repeats
                    spacing: 10
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "repeat"; iconSize: 18; color: Appearance.colors.colPrimary }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("It repeats. Change")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                    SegmentBar {
                        choices: [{ value: "one", label: Translation.tr("Just this one") }, { value: "all", label: Translation.tr("Every repeat") }]
                        value: root.scope
                        onPicked: v => root.scope = v
                    }
                }

                Column { // ── When ──
                    width: parent.width
                    spacing: 6
                    SectionName { text: Translation.tr("When") }
                    Section {
                        FormRow {
                            id: dayRow
                            symbol: "calendar_month"
                            label: Translation.tr("Day")
                            lit: root.pickerOpen
                            onClicked: root.openPicker()
                            Value {
                                text: Qt.formatDate(root.when, root.when.getFullYear() === root.today.getFullYear() ? "ddd d MMM" : "d MMM yyyy")
                                font.weight: Font.DemiBold
                            }
                            Value { text: root.relative(root.when); color: Appearance.colors.colSubtextGlass }
                            Fold { open: root.pickerOpen }
                        }
                        Hairline_ { visible: !root.allDay }
                        FormRow { // From | to in one capsule, the length beside it
                            visible: !root.allDay
                            symbol: "schedule"
                            label: Translation.tr("Time")
                            onClicked: startField.forceActiveFocus()
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 176
                                height: 32
                                radius: 16
                                color: Appearance.ink(startField.activeFocus || endField.activeFocus ? 0.09 : 0.06)
                                border {
                                    width: 1
                                    color: startField.bad || endField.bad ? Appearance.colors.colError
                                        : startField.activeFocus || endField.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4) : Appearance.ink(0.1)
                                }
                                TimeField {
                                    id: startField
                                    x: 0
                                    next: endField
                                    text: root.timeText(root.startMinutes)
                                    onEditingFinished: { // The end moves with it, keeping its length
                                        const s = root.parseTime(text);
                                        if (s < 0) return;
                                        const e = root.parseTime(endField.text);
                                        const length = e >= 0 ? (e - root.startMinutes + 1440) % 1440 || 60 : 60;
                                        root.startMinutes = s;
                                        endField.text = root.timeText((s + length) % 1440);
                                        text = root.timeText(s);
                                    }
                                }
                                Rectangle { x: 88; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 18; color: Appearance.ink(0.14) }
                                TimeField {
                                    id: endField
                                    x: 88
                                    text: root.timeText(root.endMinutes)
                                    onEditingFinished: { const e = root.parseTime(text); if (e >= 0) text = root.timeText(e); }
                                }
                            }
                            RippleButton { // Its length, lit: a short list that moves the end
                                id: lengthChip
                                visible: root.spanDays === 0
                                anchors.verticalCenter: parent.verticalCenter
                                implicitHeight: 32
                                implicitWidth: lengthRow.implicitWidth + 22
                                buttonRadius: 16
                                colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, root.lengthOpen ? 0.7 : 0.82)
                                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
                                colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
                                onClicked: root.openLengths()
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 16
                                    color: "transparent"
                                    border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) }
                                }
                                contentItem: Item {
                                    Row {
                                        id: lengthRow
                                        anchors.centerIn: parent
                                        spacing: 2
                                        StyledText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: root.lengthText(root.length)
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            font.weight: Font.DemiBold
                                            color: Appearance.colors.colOnLayer0
                                        }
                                        MaterialSymbol {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: root.lengthOpen ? "expand_less" : "expand_more"
                                            iconSize: 16
                                            color: Appearance.colors.colOnLayer0
                                        }
                                    }
                                }
                            }
                        }
                        Hairline_ { visible: !root.repeats }
                        FormRow { // All day (one that repeats stays as it is)
                            visible: !root.repeats
                            symbol: "wb_sunny"
                            label: Translation.tr("All day")
                            onClicked: root.allDay = !root.allDay
                            StyledSwitch {
                                anchors.verticalCenter: parent.verticalCenter
                                checked: root.allDay
                                onClicked: root.allDay = checked
                            }
                        }
                        Hairline_ { visible: !root.editing }
                        FormRow { // Repeats, folded to what it means (a new one only)
                            visible: !root.editing
                            symbol: "repeat"
                            label: Translation.tr("Repeats")
                            lit: root.repeatOpen
                            onClicked: root.repeatOpen = !root.repeatOpen
                            Value {
                                text: root.repeat !== "" && root.times > 0 ? Translation.tr("%1, %2 times").arg(root.repeatLine).arg(root.times) : root.repeatLine
                                color: root.repeat !== "" ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass
                            }
                            Fold { open: root.repeatOpen }
                        }
                        Item { // Opened: how often, the days (daily), and how many times
                            visible: !root.editing && root.repeatOpen
                            width: parent.width
                            height: root.repeat === "" ? 46 : root.repeat === "DAILY" ? 130 : 90
                            SegmentBar {
                                x: 12
                                y: 4
                                width: parent.width - 24
                                fill: true
                                choices: root.repeats_
                                value: root.repeat
                                onPicked: v => root.repeat = v
                            }
                            Item { // Daily: the weekdays it's on, a lit disc each; a click leaves one out
                                visible: root.repeat === "DAILY"
                                x: 52
                                y: 50
                                width: parent.width - 64
                                height: 32
                                Value { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("On"); color: Appearance.colors.colSubtextGlass }
                                Row {
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    spacing: 4
                                    Repeater {
                                        model: 7
                                        DayToggle {
                                            required property int index
                                            day: (Config.options.calendar.weekStart + index) % 7
                                        }
                                    }
                                }
                            }
                            Item {
                                visible: root.repeat !== ""
                                x: 52
                                y: root.repeat === "DAILY" ? 90 : 50
                                width: parent.width - 64
                                height: 32
                                Value { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("How many times"); color: Appearance.colors.colSubtextGlass }
                                Rectangle { // − Forever / N times +
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    width: timesRow.implicitWidth + 10
                                    height: 32
                                    radius: 16
                                    color: Appearance.ink(0.06)
                                    border { width: 1; color: Appearance.ink(0.1) }
                                    Row {
                                        id: timesRow
                                        anchors.centerIn: parent
                                        spacing: 2
                                        StepButton { symbol: "remove"; onClicked: root.times = root.times <= 2 ? 0 : root.times - 1 }
                                        StyledText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 72
                                            horizontalAlignment: Text.AlignHCenter
                                            text: root.times === 0 ? Translation.tr("Forever") : Translation.tr("%1 times").arg(root.times)
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            color: Appearance.colors.colOnLayer0
                                        }
                                        StepButton { symbol: "add"; onClicked: root.times = root.times === 0 ? 2 : root.times + 1 }
                                    }
                                }
                            }
                        }
                    }
                }

                Column { // ── Details ──
                    width: parent.width
                    spacing: 6
                    SectionName { text: Translation.tr("Details") }
                    Section {
                        FormRow {
                            symbol: "notifications"
                            label: Translation.tr("Remind me")
                            lit: root.remindOpen
                            onClicked: root.remindOpen = !root.remindOpen
                            Value {
                                text: root.alarmText(root.alarm)
                                color: root.alarm >= 0 ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass
                            }
                            Fold { open: root.remindOpen }
                        }
                        Item { // Opened: how long before
                            visible: root.remindOpen
                            width: parent.width
                            height: 46
                            SegmentBar {
                                x: 12
                                y: 4
                                width: parent.width - 24
                                fill: true
                                choices: root.alarms_
                                value: root.alarm
                                onPicked: v => root.alarm = v
                            }
                        }
                        Hairline_ {}
                        FormRow { // Which calendar: chips (an event edited stays in its own)
                            symbol: "event_list"
                            label: Translation.tr("Calendar")
                            clickable: false
                            Repeater {
                                model: root.editing ? [] : CalendarService.writable
                                RippleButton {
                                    id: calChip
                                    required property var modelData
                                    readonly property bool chosen: modelData.href === root.calendar
                                    readonly property color colour: CalendarService.colourOf(modelData.href)
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitHeight: 28
                                    implicitWidth: calRow.implicitWidth + 20
                                    buttonRadius: 14
                                    colBackground: chosen ? ColorUtils.transparentize(colour, 0.78) : Appearance.ink(0.06)
                                    colBackgroundHover: chosen ? ColorUtils.transparentize(colour, 0.7) : Appearance.ink(0.1)
                                    colRipple: ColorUtils.transparentize(colour, 0.6)
                                    onClicked: root.calendar = modelData.href
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 14
                                        color: "transparent"
                                        border { width: 1; color: calChip.chosen ? ColorUtils.transparentize(calChip.colour, 0.3) : Appearance.ink(0.1) }
                                    }
                                    contentItem: Item {
                                        Row {
                                            id: calRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: calChip.colour }
                                            StyledText {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: calChip.modelData.name
                                                font.pixelSize: Appearance.font.pixelSize.small
                                                color: Appearance.colors.colOnLayer0
                                            }
                                        }
                                    }
                                }
                            }
                            Rectangle { visible: !!root.editing; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: CalendarService.colourOf(root.calendar) }
                            Value { visible: !!root.editing; text: CalendarService.nameOf(root.calendar) }
                        }
                        Hairline_ {}
                        FormRow {
                            symbol: "location_on"
                            label: Translation.tr("Where")
                            onClicked: placeField.forceActiveFocus()
                            InlineField {
                                id: placeField
                                placeholderText: Translation.tr("Add a place")
                                text: root.editing?.place ?? ""
                            }
                        }
                        Hairline_ {}
                        FormRow {
                            symbol: "notes"
                            label: Translation.tr("Notes")
                            implicitHeight: Math.max(46, notesField.height + 20)
                            onClicked: notesField.forceActiveFocus()
                            TextArea { // Grows as it wraps; Enter is a new line here
                                id: notesField
                                anchors.verticalCenter: parent.verticalCenter
                                width: 300
                                padding: 0
                                wrapMode: TextEdit.Wrap
                                horizontalAlignment: TextEdit.AlignRight
                                placeholderText: Translation.tr("Add notes")
                                text: root.editing?.notes ?? ""
                                color: Appearance.colors.colOnLayer0
                                placeholderTextColor: Appearance.colors.colSubtextGlass
                                selectionColor: Appearance.colors.colSecondaryContainer
                                selectedTextColor: Appearance.colors.colOnSecondaryContainer
                                font.family: Appearance.font.family.main
                                font.pixelSize: Appearance.font.pixelSize.small
                                renderType: Text.QtRendering
                                background: null
                                Keys.onEscapePressed: root.back()
                            }
                        }
                    }
                }

                StyledText {
                    width: parent.width
                    visible: root.error !== ""
                    wrapMode: Text.Wrap
                    text: root.error
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colError
                }

                Item {
                    width: parent.width
                    height: 38
                    Row { // Cancel | Save, joined, Save in the accent
                        anchors.right: parent.right
                        spacing: 3
                        RippleButtonWithIcon {
                            buttonRadiusRight: 4
                            materialIcon: "close"
                            mainText: Translation.tr("Cancel")
                            onClicked: root.done()
                        }
                        LitButton {
                            joinedLeft: true
                            ready: root.valid && root.job === ""
                            symbol: "check"
                            label: root.job !== "" ? Translation.tr("Saving") : Translation.tr("Save")
                            onClicked: root.save()
                        }
                    }
                }
            }
        }
    }

    MouseArea { // Over the card while the month or the lengths are open: a click beside them closes them
        anchors.fill: parent
        visible: root.pickerOpen || root.lengthOpen
        onClicked: root.pickerOpen = root.lengthOpen = false
    }

    Loader { // The month, to pick the day in (built only while it's open)
        id: picker
        active: root.pickerOpen
        sourceComponent: Popover {
            width: monthCol.implicitWidth + 28
            height: monthCol.implicitHeight + 28
            Column {
                id: monthCol
                x: 14
                y: 14
                spacing: 10
                readonly property real cell: 36
                readonly property int weekStart: Config.options.calendar.weekStart
                readonly property int lead: (root.pickerMonth.getDay() - weekStart + 7) % 7
                Item {
                    width: 7 * monthCol.cell
                    height: 30
                    StyledText {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDate(root.pickerMonth, "MMMM yyyy")
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        StepButton { symbol: "chevron_left"; onClicked: root.pickerMonth = new Date(root.pickerMonth.getFullYear(), root.pickerMonth.getMonth() - 1, 1) }
                        StepButton { symbol: "chevron_right"; onClicked: root.pickerMonth = new Date(root.pickerMonth.getFullYear(), root.pickerMonth.getMonth() + 1, 1) }
                    }
                }
                Column {
                    Row {
                        Repeater {
                            model: 7
                            StyledText {
                                required property int index
                                width: monthCol.cell
                                horizontalAlignment: Text.AlignHCenter
                                text: Qt.locale().dayName((monthCol.weekStart + index) % 7, Locale.ShortFormat).charAt(0)
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                    Grid {
                        columns: 7
                        Repeater {
                            model: 42 // Six weeks always: the card doesn't jump between months
                            RippleButton {
                                id: cell
                                required property int index
                                readonly property var date: new Date(root.pickerMonth.getFullYear(), root.pickerMonth.getMonth(), 1 - monthCol.lead + index)
                                readonly property bool inMonth: date.getMonth() === root.pickerMonth.getMonth()
                                readonly property bool picked: CalendarService.sameDay(date, root.when)
                                readonly property bool isToday: CalendarService.sameDay(date, root.today)
                                readonly property bool again: root.repeatsOn(date)
                                implicitWidth: monthCol.cell
                                implicitHeight: monthCol.cell
                                buttonRadius: monthCol.cell / 2
                                toggled: picked
                                colBackground: "transparent"
                                colBackgroundHover: Appearance.ink(0.1)
                                colBackgroundToggled: Appearance.colors.colPrimary
                                colBackgroundToggledHover: Appearance.colors.colPrimaryHover
                                colRipple: Appearance.ink(0.2)
                                onClicked: root.pickDay(date)
                                Rectangle { // Today, or a day it repeats on: a ring
                                    anchors { fill: parent; margins: 2 }
                                    radius: width / 2
                                    color: "transparent"
                                    visible: !cell.picked && (cell.isToday || cell.again)
                                    border { width: 1.5; color: cell.isToday ? Appearance.colors.colOnLayer0 : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.2) }
                                }
                                contentItem: StyledText {
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: cell.date.getDate()
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: cell.picked ? Font.Bold : Font.Normal
                                    color: cell.picked ? Appearance.colors.colOnPrimary
                                        : cell.inMonth ? Appearance.colors.colOnLayer0 : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.7)
                                }
                            }
                        }
                    }
                }
                Row { // Today | Tomorrow | Next week
                    spacing: 6
                    Repeater {
                        model: [{ label: Translation.tr("Today"), days: 0 }, { label: Translation.tr("Tomorrow"), days: 1 }, { label: Translation.tr("Next week"), days: 7 }]
                        RippleButton {
                            id: quick
                            required property var modelData
                            implicitHeight: 30
                            implicitWidth: quickText.implicitWidth + 22
                            buttonRadius: 15
                            colBackground: Appearance.ink(0.06)
                            colBackgroundHover: Appearance.ink(0.12)
                            colRipple: Appearance.ink(0.2)
                            onClicked: root.pickDay(new Date(root.today.getFullYear(), root.today.getMonth(), root.today.getDate() + modelData.days))
                            Rectangle { anchors.fill: parent; radius: 15; color: "transparent"; border { width: 1; color: Appearance.ink(0.1) } }
                            contentItem: StyledText {
                                id: quickText
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: quick.modelData.label
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnLayer0
                            }
                        }
                    }
                }
            }
        }
    }

    Loader { // How long: a short list, the end moves
        id: lengths
        active: root.lengthOpen
        sourceComponent: Popover {
            width: 132
            height: lengthList.implicitHeight + 12
            Column {
                id: lengthList
                x: 6
                y: 6
                width: parent.width - 12
                Repeater {
                    model: [15, 30, 45, 60, 90, 120, 180]
                    RippleButton {
                        id: lengthItem
                        required property int modelData
                        width: parent.width
                        implicitHeight: 34
                        buttonRadius: 12
                        toggled: root.length === modelData
                        colBackground: "transparent"
                        colBackgroundHover: Appearance.ink(0.1)
                        colBackgroundToggled: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                        colBackgroundToggledHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
                        colRipple: Appearance.ink(0.2)
                        onClicked: root.setLength(modelData)
                        contentItem: Item {
                            StyledText {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.lengthText(lengthItem.modelData)
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: lengthItem.toggled ? Font.DemiBold : Font.Normal
                                color: Appearance.colors.colOnLayer0
                            }
                            MaterialSymbol {
                                visible: lengthItem.toggled
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                text: "check"
                                iconSize: 16
                                color: Appearance.colors.colPrimary
                            }
                        }
                    }
                }
            }
        }
    }

    component Popover: Rectangle { // A piece over the card: the month, the lengths
        radius: 20
        color: Appearance.colors.colLayer2
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent } // Clicks on it stay on it
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 24; rightMargin: 24; topMargin: 1 }
            strength: 0.45
        }
    }

    component SectionName: StyledText { // Above a section, in the accent
        x: 8
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: Appearance.colors.colPrimary
    }

    component Section: Rectangle { // A card of rows
        default property alias rows: sectionRows.data
        width: parent.width
        height: sectionRows.implicitHeight + 8
        radius: 20
        color: Appearance.ink(0.04)
        border { width: 1; color: Appearance.ink(0.08) }
        Column {
            id: sectionRows
            y: 4
            width: parent.width
        }
    }

    component Hairline_: Rectangle { x: 52; width: parent.width - 64; height: 1; color: Appearance.ink(0.07) }

    component FormRow: RippleButton { // A row: icon squircle, what it is, its value on the right. Lit while it's open
        id: formRow
        property string symbol
        property string label
        property bool lit: false
        property bool clickable: true
        default property alias value: valueRow.data
        x: 3
        width: parent.width - 6
        implicitHeight: 46
        padding: 0
        buttonRadius: 14
        colBackground: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84) : "transparent"
        colBackgroundHover: !clickable ? colBackground : lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78) : Appearance.ink(0.05)
        colRipple: clickable ? Appearance.ink(0.12) : "transparent"
        rippleEnabled: clickable
        pointingHandCursor: clickable
        contentItem: Item {
            Rectangle {
                x: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30
                radius: 10
                color: formRow.lit ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: formRow.symbol
                    iconSize: 17
                    fill: formRow.lit ? 1 : 0
                    color: formRow.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                }
            }
            StyledText {
                x: 49
                anchors.verticalCenter: parent.verticalCenter
                text: formRow.label
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer0
            }
            Row {
                id: valueRow
                anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
                spacing: 8
            }
        }
    }

    component Value: StyledText {
        anchors.verticalCenter: parent?.verticalCenter
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colOnLayer0
    }

    component Fold: MaterialSymbol { // Opens, or closes, what the row folds
        property bool open: false
        anchors.verticalCenter: parent.verticalCenter
        text: open ? "expand_less" : "expand_more"
        iconSize: 18
        color: Appearance.colors.colSubtextGlass
    }

    component Field: TextField { // A capsule to type in, a fine accent rim while typing
        id: field
        leftPadding: 18
        rightPadding: 14
        verticalAlignment: TextInput.AlignVCenter
        color: Appearance.colors.colOnLayer0
        placeholderTextColor: Appearance.colors.colSubtextGlass
        selectionColor: Appearance.colors.colSecondaryContainer
        selectedTextColor: Appearance.colors.colOnSecondaryContainer
        font.family: Appearance.font.family.main
        font.pixelSize: Appearance.font.pixelSize.small
        renderType: Text.QtRendering
        onAccepted: root.save()
        Keys.onEscapePressed: root.back()
        background: Rectangle {
            radius: height / 2
            color: Appearance.ink(field.activeFocus ? 0.09 : 0.06)
            border {
                width: 1
                color: field.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4) : Appearance.ink(0.1)
            }
        }
    }

    component InlineField: TextField { // Typed right in its row, on the right, no capsule
        anchors.verticalCenter: parent.verticalCenter
        width: 300
        padding: 0
        horizontalAlignment: TextInput.AlignRight
        color: Appearance.colors.colOnLayer0
        placeholderTextColor: Appearance.colors.colSubtextGlass
        selectionColor: Appearance.colors.colSecondaryContainer
        selectedTextColor: Appearance.colors.colOnSecondaryContainer
        font.family: Appearance.font.family.main
        font.pixelSize: Appearance.font.pixelSize.small
        renderType: Text.QtRendering
        background: null
        onAccepted: root.save()
        Keys.onEscapePressed: root.back()
    }

    component TimeField: TextField { // A half of the time capsule
        readonly property bool bad: root.parseTime(text) < 0
        property TextField next: null // Enter goes on to it (the start to the end), its time ready to type over
        width: 88
        height: 32
        padding: 0
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        color: bad ? Appearance.colors.colError : Appearance.colors.colOnLayer0
        selectionColor: Appearance.colors.colSecondaryContainer
        selectedTextColor: Appearance.colors.colOnSecondaryContainer
        font.family: Appearance.font.family.main
        font.pixelSize: Appearance.font.pixelSize.small
        renderType: Text.QtRendering
        background: null
        // Enter finishes the time (editingFinished tidies it, "9pm" → 21:00), never saves: the event is saved with
        // its button, so a time typed and entered doesn't close the card
        onAccepted: {
            if (next) { next.forceActiveFocus(); next.selectAll(); }
            else root.forceActiveFocus();
        }
        Keys.onEscapePressed: root.back()
    }

    component SegmentBar: Rectangle { // Choices in one glass piece, the chosen lit. `fill`: they share its width
        id: bar
        property var choices: [] // { value, label }
        property var value
        property bool fill: false
        signal picked(var value)
        width: barRow.implicitWidth + 8 // A fill one is given its width
        height: 38
        radius: 19
        color: Appearance.ink(0.06)
        border { width: 1; color: Appearance.ink(0.1) }
        Row {
            id: barRow
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: bar.choices
                Segment {
                    required property var modelData
                    width: bar.fill ? (bar.width - 8 - 2 * (bar.choices.length - 1)) / bar.choices.length : implicitWidth
                    label: modelData.label
                    chosen: bar.value === modelData.value
                    onClicked: bar.picked(modelData.value)
                }
            }
        }
    }

    component Segment: RippleButton { // A part of Just this one | Every repeat, Never | Daily | …, No | 10 m | …
        id: segment
        property string label
        property bool chosen: false
        implicitHeight: 30
        implicitWidth: scopeText.implicitWidth + 28
        buttonRadius: 15
        toggled: chosen
        colBackground: "transparent"
        colBackgroundHover: Appearance.ink(0.1)
        colBackgroundToggled: Appearance.colors.colPrimary
        colBackgroundToggledHover: Appearance.colors.colPrimaryHover
        colRipple: Appearance.ink(0.2)
        colRippleToggled: Appearance.colors.colPrimaryActive
        contentItem: StyledText {
            id: scopeText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: segment.label
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: segment.chosen ? Font.DemiBold : Font.Normal
            color: segment.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
        }
    }

    component DayToggle: RippleButton { // A weekday a daily repeat is on (lit) or left out. The day it starts on stays lit
        id: dayToggle
        property int day
        readonly property bool first: day === root.when.getDay()
        readonly property bool on: !root.skipped.includes(day)
        implicitWidth: 32
        implicitHeight: 32
        buttonRadius: 16
        padding: 0
        colBackground: on ? Appearance.colors.colPrimary : Appearance.ink(0.06)
        colBackgroundHover: first ? colBackground : on ? Appearance.colors.colPrimaryHover : Appearance.ink(0.12)
        colRipple: first ? colBackground : on ? Appearance.colors.colPrimaryActive : Appearance.ink(0.2)
        onClicked: if (!first) root.toggleDay(day)
        contentItem: StyledText {
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Qt.locale().dayName(dayToggle.day, Locale.ShortFormat).charAt(0)
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: dayToggle.on ? Font.DemiBold : Font.Normal
            color: dayToggle.on ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtextGlass
        }
        StyledToolTip {
            text: dayToggle.first ? Translation.tr("It starts on a %1").arg(Qt.locale().dayName(dayToggle.day, Locale.LongFormat))
                : Qt.locale().dayName(dayToggle.day, Locale.LongFormat)
        }
    }

    component StepButton: RippleButton { // ‹ › and − +
        id: step
        property string symbol
        anchors.verticalCenter: parent?.verticalCenter
        implicitWidth: 28
        implicitHeight: 28
        buttonRadius: 14
        colBackground: "transparent"
        colBackgroundHover: Appearance.ink(0.12)
        colRipple: Appearance.ink(0.2)
        padding: 0
        contentItem: Item {
            id: stepBox
            TextMetrics { id: ink; font: glyph.font; text: glyph.text }
            MaterialSymbol {
                id: glyph
                x: Math.round((stepBox.width - ink.tightBoundingRect.width) / 2 - ink.tightBoundingRect.x)
                anchors.verticalCenter: parent.verticalCenter
                text: step.symbol
                iconSize: 20
                color: Appearance.colors.colOnLayer0
            }
        }
    }
}
