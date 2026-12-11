import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls.Basic

/**
 * New event, over the calendar window (N1): its name, the day (‹ › a day at a time), from and to (typed: "7", "7pm",
 * "19:30"…), all day, which calendar (chips in their colours, those you can add to), where. Save in the accent;
 * Enter saves, Esc or a click beside the card cancels. Saved, the calendar syncs and shows it. When the server can't
 * be reached it closes all the same: the event waits, and goes when it can.
 *
 * With `editing` (an event from the calendar), Edit event: the same, filled in, in the calendar it's in. One over
 * several days keeps its length. One that repeats: Just this one | Every repeat at the top (this one, first), all
 * day or not as it is: every repeat moves as far as this one does.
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
    property var when: editing ? new Date(editing.first) : new Date(day.getFullYear(), day.getMonth(), day.getDate())
    property bool allDay: editing?.allDay ?? false
    property string calendar: editing ? editing.calendar : CalendarService.defaultCalendar
    property string error: ""
    property string job: "" // The change sent, until saved() says how it went
    // Days after its first it goes on to (one over several days keeps its length)
    readonly property int spanDays: editing ? Math.round((editing.last - editing.first) / 86400000) : 0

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

    Keys.onEscapePressed: root.done()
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
        anchors.centerIn: parent
        width: 500
        height: form.implicitHeight + 44
        radius: 24
        color: Appearance.colors.colLayer1
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent } // Clicks on the card stay on it
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 40; rightMargin: 40; topMargin: 1 }
            strength: 0.45
        }
        Column {
            id: form
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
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
                Rectangle { // Just this one | Every repeat, one glass piece, the chosen lit
                    width: scopeRow.implicitWidth + 8
                    height: 38
                    radius: 19
                    color: Appearance.ink(0.06)
                    border { width: 1; color: Appearance.ink(0.1) }
                    Row {
                        id: scopeRow
                        anchors.centerIn: parent
                        spacing: 2
                        ScopeButton { value: "one"; label: Translation.tr("Just this one") }
                        ScopeButton { value: "all"; label: Translation.tr("Every repeat") }
                    }
                }
            }

            Row { // The day, from and to
                spacing: 8
                Rectangle { // ‹ day ›, one glass piece
                    width: dayRow.implicitWidth + 10
                    height: 38
                    radius: 19
                    color: Appearance.ink(0.06)
                    border { width: 1; color: Appearance.ink(0.1) }
                    Row {
                        id: dayRow
                        anchors.centerIn: parent
                        spacing: 4
                        StepButton { symbol: "chevron_left"; onClicked: root.when = new Date(root.when.getFullYear(), root.when.getMonth(), root.when.getDate() - 1) }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 104
                            horizontalAlignment: Text.AlignHCenter
                            text: Qt.formatDate(root.when, root.when.getFullYear() === root.today.getFullYear() ? "ddd d MMM" : "d MMM yyyy")
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnLayer0
                        }
                        StepButton { symbol: "chevron_right"; onClicked: root.when = new Date(root.when.getFullYear(), root.when.getMonth(), root.when.getDate() + 1) }
                    }
                }
                Field {
                    id: startField
                    visible: !root.allDay
                    width: 130
                    height: 38
                    icon: "schedule"
                    text: root.timeText(root.startMinutes)
                    bad: root.parseTime(text) < 0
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
                StyledText {
                    visible: !root.allDay
                    anchors.verticalCenter: parent.verticalCenter
                    text: "→"
                    color: Appearance.colors.colSubtextGlass
                }
                Field {
                    id: endField
                    visible: !root.allDay
                    width: 108
                    height: 38
                    text: root.timeText(root.endMinutes)
                    bad: root.parseTime(text) < 0
                    onEditingFinished: { const e = root.parseTime(text); if (e >= 0) text = root.timeText(e); }
                }
            }

            Row { // All day (one that repeats stays as it is)
                visible: !root.repeats
                spacing: 10
                StyledSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: root.allDay
                    onClicked: root.allDay = checked
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Translation.tr("All day")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer0
                }
            }

            Flow { // Which calendar (an event edited stays in its own)
                visible: !root.editing
                width: parent.width
                spacing: 8
                Repeater {
                    model: CalendarService.writable
                    RippleButton {
                        id: calChip
                        required property var modelData
                        readonly property bool chosen: modelData.href === root.calendar
                        readonly property color colour: CalendarService.colourOf(modelData.href)
                        implicitHeight: 34
                        implicitWidth: calRow.implicitWidth + 26
                        buttonRadius: 17
                        colBackground: chosen ? ColorUtils.transparentize(colour, 0.78) : Appearance.ink(0.06)
                        colBackgroundHover: chosen ? ColorUtils.transparentize(colour, 0.7) : Appearance.ink(0.1)
                        colRipple: ColorUtils.transparentize(colour, 0.6)
                        onClicked: root.calendar = modelData.href
                        Rectangle {
                            anchors.fill: parent
                            radius: 17
                            color: "transparent"
                            border { width: 1; color: calChip.chosen ? ColorUtils.transparentize(calChip.colour, 0.3) : Appearance.ink(0.1) }
                        }
                        contentItem: Item {
                            Row {
                                id: calRow
                                anchors.centerIn: parent
                                spacing: 7
                                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: calChip.colour }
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
            }

            Field {
                id: placeField
                width: parent.width
                height: 42
                icon: "location_on"
                placeholderText: Translation.tr("Where (optional)")
                text: root.editing?.place ?? ""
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

    component Field: TextField { // A capsule to type in: an icon first if it has one, a fine accent rim while typing
        id: field
        property string icon: ""
        property bool bad: false
        leftPadding: icon !== "" ? 38 : 18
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
        Keys.onEscapePressed: root.done()
        background: Rectangle {
            radius: height / 2
            color: Appearance.ink(field.activeFocus ? 0.09 : 0.06)
            border {
                width: 1
                color: field.bad ? Appearance.colors.colError
                    : field.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4) : Appearance.ink(0.1)
            }
            MaterialSymbol {
                visible: field.icon !== ""
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                text: field.icon
                iconSize: 17
                color: Appearance.colors.colSubtextGlass
            }
        }
    }

    component ScopeButton: RippleButton { // A half of Just this one | Every repeat
        id: scopeButton
        property string value
        property string label
        readonly property bool chosen: root.scope === value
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
        onClicked: root.scope = value
        contentItem: StyledText {
            id: scopeText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: scopeButton.label
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: scopeButton.chosen ? Font.DemiBold : Font.Normal
            color: scopeButton.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
        }
    }

    component StepButton: RippleButton { // ‹ or › by the day
        id: step
        property string symbol
        anchors.verticalCenter: parent.verticalCenter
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
