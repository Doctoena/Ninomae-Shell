import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

// An event in one line in its calendar's colour: its name, when and where, and what you can do with it (Join a call or
// Directions to its place, Remind me, Open in the calendar). With `away` ("In 3 days") it's one coming up on another day,
// `day`: plain until it's pointed at, that in place of the buttons, and a click is `clicked`. `clock`: the drawer (ClockWidgetTooltip)
Rectangle {
    id: root
    required property var clock
    required property var event
    property string day
    property string away
    signal clicked()
    readonly property string link: CalendarService.meetingLink(event)
    readonly property string directions: link === "" ? CalendarService.directionsUrl(event.place) : ""
    readonly property bool goes: link !== "" || directions !== ""
    // Without a reminder of its own, and still far enough off for one
    readonly property bool remindable: !event.allDay && (event.alarm ?? -1) < 0 && event.start - clock.nowMs > CalendarService.remindLeast * 60000
    height: 30
    radius: 15
    color: Qt.alpha(event.colour, (Appearance.m3colors.darkmode ? 0.24 : 0.18) * (away === "" ? 1 : area.containsMouse ? 0.5 : 0))
    readonly property real room: away === "" ? chips.x : awayText.x // Up to what's on the right
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: root.away !== ""
        hoverEnabled: enabled
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
    Rectangle {
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        width: 4
        height: 16
        radius: 2
        color: root.event.colour
    }
    StyledText {
        id: name
        x: 22
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, (root.room - x) * 0.6)
        elide: Text.ElideRight
        text: root.event.label ?? root.event.title
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: Appearance.colors.colOnLayer0
    }
    StyledText {
        anchors.verticalCenter: parent.verticalCenter
        x: name.x + name.width + 8
        width: root.room - x - 6
        elide: Text.ElideRight
        text: [root.day, root.event.allDay ? Translation.tr("All day") : root.clock.shortHours(root.event),
            root.event.allDay || root.event.start > root.clock.nowMs || root.event.end <= root.clock.nowMs ? "" : Translation.tr("now"), root.event.place ?? ""].filter(t => t !== "").join(" · ")
        font.pixelSize: 11
        color: Appearance.colors.colSubtextGlass
    }
    StyledText {
        id: awayText
        visible: root.away !== ""
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        text: root.away
        font.pixelSize: 11
        color: Appearance.colors.colSubtextGlass
    }
    Row {
        id: chips
        visible: root.away === ""
        anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter }
        spacing: 4
        ClockChip {
            readonly property real before: CalendarService.askedBefore(root.event)
            visible: root.remindable
            lit: CalendarService.reminderAsked(root.event)
            tone: root.event.colour
            symbol: lit ? "notifications_active" : "notifications"
            label: root.goes ? "" : before > 0 ? Translation.tr("%1 before").arg(CalendarService.soon(before)) : Translation.tr("Remind me")
            onClicked: CalendarService.toggleReminder(root.event)
        }
        ClockChip {
            visible: root.goes
            main: true
            symbol: root.link !== "" ? "videocam" : "directions"
            label: root.link !== "" ? Translation.tr("Join") : Translation.tr("Directions")
            onClicked: {
                Qt.openUrlExternally(root.link || root.directions);
                root.clock.dismissed();
            }
        }
        ClockChip {
            symbol: "open_in_new"
            label: root.goes || root.remindable ? "" : Translation.tr("Open")
            onClicked: {
                CalendarService.openOn(new Date(root.event.first));
                root.clock.dismissed();
            }
        }
    }
}
