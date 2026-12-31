import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

// A day of the week page over its hours, from 6 to midnight (earlier when something is on, or it's now, before that):
// its temperatures as a smooth line, daylight behind it, rain and snow as a line under their hours, and the events as
// blocks on the hours they cover. A click on a block picks it. `clock`: the drawer (ClockWidgetTooltip)
Item {
    id: root
    required property var clock
    required property real dayMs
    property var events: []
    property string pickedKey
    signal picked(string key)
    readonly property real nowH: dayMs === clock.dayStartMs ? clock.hoursOf(clock.now) : -1
    readonly property real endMs: { const d = new Date(dayMs); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1).getTime(); }
    // Each event's stretch of the day, on the first track free then (two at once: one under the other). An all-day one alone needs
    // no hours: the line under says it
    readonly property var blocks: {
        if (events.length === 1 && events[0].allDay) return [];
        const ends = [];
        return events.map(e => {
            const a = e.allDay || e.start <= dayMs ? 0 : clock.hoursOf(new Date(e.start));
            const b = e.allDay || e.end >= endMs ? 24 : Math.max(a + 0.25, clock.hoursOf(new Date(e.end)));
            let track = ends.findIndex(end => end <= a);
            if (track < 0) track = ends.length < 3 ? ends.length : 2;
            ends[track] = Math.max(ends[track] ?? 0, b);
            return { event: e, key: clock.eventKey(e), from: a, to: b, track: track };
        });
    }
    readonly property int tracks: blocks.reduce((n, b) => Math.max(n, b.track + 1), 0)
    readonly property real trackHeight: tracks > 1 ? 18 : 24
    readonly property real from: Math.min(6, nowH >= 0 ? Math.floor(nowH) : 6, ...blocks.filter(b => !b.event.allDay).map(b => Math.floor(b.from)))
    function xAt(h) { return 14 + (Math.max(from, Math.min(24, h)) - from) / (24 - from) * (width - 28); }

    // The hours by the clock, and their temperatures eased out: whole degrees make steps
    readonly property var hours: (Weather.data.hourly ?? []).filter(h => h.time.getTime() >= dayMs && h.time.getTime() <= endMs)
        .map(h => ({ h: h.time.getTime() === endMs ? 24 : h.time.getHours(), t: clock.degrees(h.temp), icon: h.icon, pop: h.pop }))
    readonly property var line: {
        const temps = curve.ease(hours.map(h => h.t));
        return hours.map((h, i) => ({ h: h.h, t: temps[i] })).filter(p => p.h >= from);
    }
    readonly property bool icons: tracks < 2 // Two tracks or more: the line needs their room
    readonly property real foot: height - 26 - (tracks > 0 ? tracks * (trackHeight + 2) + 5 : 0)
    function tempAt(h) {
        const i = line.findIndex(p => p.h > h);
        if (i <= 0) return line[i < 0 ? line.length - 1 : 0]?.t ?? 0;
        return line[i - 1].t + (line[i].t - line[i - 1].t) * (h - line[i - 1].h) / (line[i].h - line[i - 1].h);
    }

    Rectangle { // Daylight
        readonly property var sun: root.clock.sunOn(root.dayMs)
        visible: !!sun
        x: root.xAt(sun?.rise ?? 0)
        width: root.xAt(sun?.set ?? 0) - x
        y: 1
        height: root.foot + 6
        radius: 10
        color: Appearance.ink(0.055)
    }
    ClockCurve {
        id: curve
        anchors.fill: parent
        clock: root.clock
        points: root.line.map(p => ({ x: root.xAt(p.h), t: p.t }))
        peak: root.icons ? 38 : 20
        foot: root.foot
        past: root.nowH > root.from ? root.xAt(root.nowH) : 0
    }
    Repeater { // Every third hour: its sky, its temperature and its name
        model: root.hours.filter(h => h.h % 3 === 0 && h.h > root.from && h.h < 24)
        Item {
            id: mark
            required property var modelData
            readonly property real h: modelData.h
            x: root.xAt(h)
            opacity: h < root.nowH ? 0.5 : 1
            MaterialSymbol {
                visible: root.icons
                x: -width / 2
                y: 4
                text: mark.modelData.icon
                iconSize: 15
                fill: 1
                color: Appearance.colors.colOnLayer0
            }
            StyledText { // Over the line all along its own width
                x: -width / 2
                y: curve.yAt(Math.max(root.tempAt(mark.h - 0.7), root.tempAt(mark.h), root.tempAt(mark.h + 0.7))) - height - 3
                text: mark.modelData.t + "°"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                x: -width / 2
                y: root.height - 16
                text: root.clock.hourName(new Date(2026, 0, 1, mark.h))
                font.pixelSize: 11
                color: Appearance.colors.colSubtextGlass
            }
        }
    }
    Repeater {
        model: root.clock.wetRuns(root.hours.filter(h => h.h >= root.from && h.h < 24))
        Rectangle {
            required property var modelData
            x: root.xAt(modelData.from)
            y: root.foot + 3
            width: root.xAt(modelData.to) - x
            height: 4
            radius: 2
            color: root.clock.cold
        }
    }
    Rectangle { // Now
        visible: root.nowH >= root.from && root.line.length > 2
        x: root.xAt(root.nowH) - 5
        y: curve.yAt(root.tempAt(root.nowH)) - 5
        width: 10
        height: 10
        radius: 5
        color: Appearance.colors.colOnLayer0
        border { width: 2; color: Appearance.colors.colLayer0 }
    }
    Repeater { // The tracks the events are on
        model: root.tracks
        Rectangle {
            required property int index
            x: 6
            y: root.foot + 12 + index * (root.trackHeight + 2)
            width: root.width - 12
            height: root.trackHeight
            radius: height / 2
            color: Appearance.ink(0.05)
        }
    }
    Repeater {
        model: root.blocks
        Rectangle {
            id: block
            required property var modelData
            readonly property color tone: modelData.event.colour
            readonly property bool on: modelData.key === root.pickedKey
            x: modelData.from <= root.from ? 6 : root.xAt(modelData.from)
            y: root.foot + 12 + modelData.track * (root.trackHeight + 2)
            width: Math.max(8, (modelData.to >= 24 ? root.width - 6 : root.xAt(modelData.to)) - x)
            height: root.trackHeight
            radius: Math.min(width, height) / 2
            color: Qt.alpha(tone, on ? 0.5 : area.containsMouse ? 0.34 : 0.24)
            border { width: 1; color: Qt.alpha(tone, on ? 0.95 : 0.4) }
            StyledText {
                visible: block.width > 34
                x: 9
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 14
                elide: Text.ElideRight
                text: block.modelData.event.label ?? block.modelData.event.title
                font.pixelSize: root.tracks > 1 ? 11 : Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(block.modelData.key)
            }
        }
    }
}
