import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// What the clock drawer's dial shrinks to on Week and Month: a small ring of the chosen day, its daylight and its events.
// Today's also has the part gone solid and now as a dot. The day's weather in the middle. `clock`: the drawer
Item {
    id: root
    required property var clock
    width: 66
    height: 66
    Canvas {
        anchors.fill: parent
        readonly property bool today: root.clock.onToday
        readonly property var sun: root.clock.sunOn(root.clock.chosenMs) ?? { rise: root.clock.riseH, set: root.clock.setH } // Past the forecast: about as today
        readonly property var arcs: root.clock.arcsBetween(root.clock.chosenMs, root.clock.chosenMs + 86400000)
        readonly property var paintKey: [today ? root.clock.nowMs : root.clock.chosenMs, sun, arcs, root.clock.accent, Appearance.colors.colInk]
        onPaintKeyChanged: requestPaint()
        onPaint: {
            const c = getContext("2d"), m = width / 2, r = 27;
            c.reset();
            const ang = h => h / 24 * Math.PI * 2 + Math.PI / 2; // As the dial: midnight at the bottom
            const arc = (from, to, colour, w) => {
                c.beginPath(); c.arc(m, m, r, ang(from), ang(to));
                c.strokeStyle = colour; c.lineWidth = w; c.stroke();
            };
            const dot = (h, colour, size) => {
                c.beginPath(); c.arc(m + r * Math.cos(ang(h)), m + r * Math.sin(ang(h)), size, 0, Math.PI * 2);
                c.fillStyle = colour; c.fill();
            };
            c.lineCap = "round";
            c.beginPath(); c.arc(m, m, r, 0, Math.PI * 2);
            c.strokeStyle = Appearance.ink(0.08); c.lineWidth = 5; c.stroke();
            const now = root.clock.nowH;
            if (today && root.clock.night) { // The night since sunset, as the dial's
                const from = now < sun.rise ? sun.set - 24 : sun.set;
                arc(from, now < sun.rise ? sun.rise : sun.rise + 24, root.clock.tint(0.35), 5);
                arc(from, now, root.clock.accent, 5);
            } else {
                arc(sun.rise, sun.set, root.clock.tint(0.35), 5);
                if (today) arc(sun.rise, now, root.clock.accent, 5);
            }
            for (const a of arcs) arc(a.from, a.to, a.colour, 4);
            if (!today) return;
            dot(now, Appearance.colors.colInk, 5);
            dot(now, root.clock.accent, 2.4);
        }
    }
    MaterialSymbol {
        anchors.centerIn: parent
        text: root.clock.onToday ? (root.clock.night ? "dark_mode" : "light_mode") : root.clock.forecast?.icon ?? "calendar_today"
        iconSize: 20
        fill: 1
        color: root.clock.accent
    }
}
