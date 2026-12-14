import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * After a change (added, moved, changed or deleted), a capsule at the window's foot names it with Undo, for as long as
 * the change is held back before it's sent (CalendarService.holdMs). × sends it at once. Ctrl+Z undoes it too.
 */
Rectangle {
    id: root
    readonly property var change: CalendarService.lastChange
    // From and to, short: "7 – 9 PM", "11:30 AM – 1 PM"; a 24 hour clock as it is
    readonly property bool twelve: /AP/i.test(Config.options.time.format)
    function hm(ms) { const d = new Date(ms); return d.getMinutes() ? `${d.getHours() % 12 || 12}:${String(d.getMinutes()).padStart(2, "0")}` : `${d.getHours() % 12 || 12}`; }
    function ap(ms) { return new Date(ms).getHours() < 12 ? "AM" : "PM"; }
    function time(ms) { return twelve ? `${hm(ms)} ${ap(ms)}` : Qt.formatTime(new Date(ms), Config.options.time.format); }
    function range(s, e) {
        if (!twelve) return `${time(s)} – ${time(e)}`;
        return ap(s) === ap(e) ? `${hm(s)} – ${hm(e)} ${ap(e)}` : `${hm(s)} ${ap(s)} – ${hm(e)} ${ap(e)}`;
    }
    // Its day at midnight: Qt.formatDate reads an evening time as the next day (in UTC)
    function dayOf(v, allDay) { if (allDay) return CalendarService.dateOf(v); const d = new Date(v); d.setHours(0, 0, 0, 0); return d; }
    readonly property var day: change ? dayOf(change.start, change.allDay) : new Date()
    readonly property var wasDay: change?.was !== undefined ? dayOf(change.was, change.allDay) : null
    readonly property string headline: {
        if (!change) return "";
        const t = change.title;
        if (change.what === "add") return Translation.tr("Added %1").arg(t);
        if (change.what === "delete") return change.scope === "all" ? Translation.tr("Deleted every %1").arg(t) : Translation.tr("Deleted %1").arg(t);
        if (change.what === "move") {
            if (wasDay && CalendarService.sameDay(day, wasDay)) return Translation.tr("Moved %1 to %2").arg(t).arg(time(change.start));
            return Translation.tr("Moved %1 to %2").arg(t).arg(Math.abs(day - (wasDay ?? day)) < 6 * 86400000 ? Qt.formatDate(day, "dddd") : Qt.formatDate(day, "MMM d"));
        }
        return Translation.tr("Changed %1").arg(t);
    }
    readonly property string detail: {
        if (!change) return "";
        const when = Qt.formatDate(day, "ddd d") + (change.allDay ? "" : ", " + range(change.start, change.end));
        if (change.what !== "move" || !wasDay) return when;
        return Translation.tr("%1, was %2").arg(when).arg(CalendarService.sameDay(day, wasDay) && !change.allDay ? time(change.was) : Qt.formatDate(wasDay, "ddd d"));
    }

    visible: opacity > 0
    opacity: change ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
    width: row.implicitWidth + 14
    height: 52
    radius: 26
    color: Appearance.colors.colGlassUnblurred
    border { width: 1; color: Appearance.colors.colGlassFieldRim }
    Row {
        id: row
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: ({ add: "event_available", delete: "delete", move: "event_upcoming", edit: "edit_calendar" })[root.change?.what ?? "edit"]
            iconSize: 20
            color: Appearance.colors.colPrimary
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            StyledText {
                width: Math.min(implicitWidth, 360)
                elide: Text.ElideRight
                text: root.headline
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                text: root.detail
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtextGlass
            }
        }
        Item { width: 8; height: 1 }
        LitButton {
            anchors.verticalCenter: parent.verticalCenter
            symbol: "undo"
            label: Translation.tr("Undo")
            onClicked: CalendarService.undo()
            StyledToolTip { text: Translation.tr("Undo (Ctrl+Z)") }
        }
        RippleButton {
            id: sendNow
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 30
            implicitHeight: 30
            buttonRadius: 15
            padding: 0
            colBackground: Appearance.ink(0.07)
            colBackgroundHover: Appearance.colors.colWellRowActive
            colRipple: Appearance.colors.colWellRowActive
            onClicked: CalendarService.release()
            StyledToolTip { text: Translation.tr("Keep it, and send it now") }
            contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "close"; iconSize: 16; color: Appearance.colors.colOnSurfaceVariant }
        }
    }
}
