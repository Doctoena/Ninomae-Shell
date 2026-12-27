import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

// The clock drawer's next 24 hours, the same as its dial: every third hour named with its sky, the temperatures as a
// smooth line, daylight behind it, rain and snow as a line under their hours. Now is lit, or the hour pointed at, here
// or on the dial. A click opens what's on then. `clock`: the drawer (ClockWidgetTooltip)
BarSegment {
    id: root
    required property var clock
    readonly property var hours: clock.dayAhead
    readonly property int lit: Math.max(0, clock.pointed)
    roundStart: true
    roundEnd: true
    cap: 16
    readonly property real colW: (width - 16) / Math.max(1, hours.length)
    function xAt(i) { return 8 + (i + 0.5) * colW; }
    function xOf(time) { return Math.max(8, Math.min(width - 8, xAt((time.getTime() - hours[0].time.getTime()) / 3600000))); }
    readonly property var temps: curve.ease(hours.map(h => clock.degrees(h.temp)))

    Repeater { // Daylight, today's and tomorrow's
        model: root.hours.length > 0 ? root.clock.sunEvents.filter(e => e.sunrise).slice(0, 3) : []
        Rectangle {
            required property var modelData
            readonly property var set: root.clock.sunEvents.find(e => !e.sunrise && e.time > modelData.time)
            visible: width > 4
            x: root.xOf(modelData.time)
            y: 5
            width: set ? root.xOf(set.time) - x : 0
            height: root.height - 10
            radius: 10
            color: Appearance.ink(0.055)
        }
    }
    Rectangle { // The hour lit, wide enough for its name
        visible: root.hours.length > 0
        x: Math.max(5, Math.min(root.width - 5 - width, root.xAt(root.lit) - width / 2))
        Behavior on x { NumberAnimation { duration: Appearance.durations.quick; easing.type: Easing.OutCubic } }
        y: 5
        width: Math.max(40, root.colW)
        height: root.height - 10
        radius: 11
        color: root.clock.tint(0.24)
        border { width: 1; color: root.clock.tint(0.48) }
    }
    ClockCurve {
        id: curve
        anchors.fill: parent
        clock: root.clock
        points: root.temps.map((t, i) => ({ x: root.xAt(i), t: t }))
        peak: 60 // Under the names, the sky and the highest number
        foot: root.height - 14
    }
    Repeater {
        model: root.clock.wetRuns(root.hours.map((h, i) => ({ h: i, pop: h.pop })))
        Rectangle {
            required property var modelData
            x: 8 + modelData.from * root.colW
            y: root.height - 10
            width: (modelData.to - modelData.from) * root.colW
            height: 4
            radius: 2
            color: root.clock.cold
        }
    }
    Repeater {
        model: root.hours
        Item { // One hour, shown when it's a third one clear of the lit one, or lit
            id: hour
            required property var modelData
            required property int index
            readonly property bool on: index === root.lit
            readonly property bool midnight: modelData.time.getHours() === 0
            readonly property bool strong: on || midnight
            visible: on || modelData.time.getHours() % 3 === 0 && index > 0 && index < root.hours.length - 1 && Math.abs(index - root.lit) > 2
                && (root.lit > 2 || index > 2) // The lit one is moved in from the edge
            x: Math.max(25, Math.min(root.width - 25, root.xAt(index)))
            StyledText {
                x: -width / 2
                y: 9
                text: hour.index === 0 ? Translation.tr("Now") : hour.midnight ? Qt.locale().toString(hour.modelData.time, "ddd") : root.clock.hourName(hour.modelData.time)
                font.pixelSize: 11
                font.weight: hour.strong ? Font.DemiBold : Font.Normal
                color: hour.strong ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass
            }
            MaterialSymbol {
                x: -width / 2
                y: 24
                text: hour.modelData.icon
                iconSize: 15
                fill: 1
                color: Appearance.colors.colOnLayer0
            }
            StyledText { // Over the line all along its own width
                x: -width / 2
                y: curve.yAt(Math.max(...root.temps.slice(Math.max(0, hour.index - 1), hour.index + 2))) - height - 3
                text: hour.modelData.temp
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
        }
    }
    Rectangle { // On the line at the hour lit
        visible: root.hours.length > 2
        x: root.xAt(root.lit) - 5
        y: curve.yAt(root.temps[root.lit] ?? curve.lo) - 5
        width: 10
        height: 10
        radius: 5
        color: Appearance.colors.colOnLayer0
        border { width: 2; color: Appearance.colors.colLayer0 }
    }
    MouseArea { // Points at the hour under it (clock.stripPointed)
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.clock.pointedEvent ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: {
            const i = Math.max(0, Math.min(root.hours.length - 1, Math.floor((mouseX - 8) / root.colW)));
            root.clock.stripPointed = i > 0 ? i : -1;
        }
        onExited: root.clock.stripPointed = -1
        onClicked: if (root.clock.pointedEvent) root.clock.openEvent(root.clock.pointedEvent)
    }
}
