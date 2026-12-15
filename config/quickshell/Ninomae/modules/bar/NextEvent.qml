import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * The next event on the bar, from half an hour before it starts (CalendarService.soonEvent): its calendar's colour,
 * its name and "in 12 min". Its piece lights in the last five minutes (`close`); gone once it starts. Pointed at, when
 * and where it is. Clicked, the calendar opens on its day
 */
MouseArea {
    id: root
    readonly property var event: CalendarService.soonEvent
    readonly property int minutes: event ? Math.max(1, Math.ceil((event.start - CalendarService.clock) / 60000)) : 0
    readonly property bool close: !!event && minutes <= 5
    implicitHeight: 36 // As every part of the bar
    implicitWidth: row.implicitWidth + 14 * 2
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: if (event) CalendarService.openOn(new Date(event.start))

    HoverLine { shown: root.containsMouse; capsule: true }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: 4
            color: root.event?.colour ?? Appearance.colors.colPrimary
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 170)
            elide: Text.ElideRight
            text: root.event?.label ?? root.event?.title ?? ""
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: Translation.tr("in %1 min").arg(root.minutes)
            font.pixelSize: Appearance.font.pixelSize.small
            color: root.close ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
        }
    }
    StyledToolTip {
        extraVisibleCondition: root.containsMouse
        text: {
            const e = root.event;
            if (!e) return "";
            const f = Config.options.time.format;
            return [`${Qt.formatTime(new Date(e.start), f)} – ${Qt.formatTime(new Date(e.end), f)}`, e.place ?? ""]
                .filter(x => x !== "").join(" · ");
        }
    }
}
