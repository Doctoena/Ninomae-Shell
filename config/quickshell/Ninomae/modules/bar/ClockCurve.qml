import qs.modules.common
import QtQuick

// Temperatures as a smooth line with a soft fill under it, dimmed up to `past`. `points`: [{ x, t: the temperature }],
// `peak` and `foot`: where the highest and the lowest go. `clock`: the drawer (ClockWidgetTooltip)
Canvas {
    id: root
    required property var clock
    property var points: []
    property real peak
    property real foot
    property real past: 0
    readonly property real lo: Math.min(...points.map(p => p.t))
    readonly property real hi: Math.max(...points.map(p => p.t))
    function yAt(t) { return hi - lo < 0.5 ? (peak + foot) / 2 : foot - (t - lo) / (hi - lo) * (foot - peak); }
    // Whole degrees make steps: eased out
    function ease(temps) {
        for (let k = 0; k < 2; k++) temps = temps.map((t, i) => (temps[Math.max(0, i - 1)] + 2 * t + temps[Math.min(temps.length - 1, i + 1)]) / 4);
        return temps;
    }
    readonly property var paintKey: [points, peak, foot, past, width, height, clock.accent]
    onPaintKeyChanged: requestPaint()
    onPaint: {
        const c = getContext("2d"), pts = points.map(p => ({ x: p.x, y: yAt(p.t) })), bottom = foot + 6;
        c.reset();
        if (pts.length < 3) return;
        const last = pts[pts.length - 1];
        const trace = () => {
            c.moveTo(pts[0].x, pts[0].y);
            for (let i = 1; i < pts.length - 1; i++) c.quadraticCurveTo(pts[i].x, pts[i].y, (pts[i].x + pts[i + 1].x) / 2, (pts[i].y + pts[i + 1].y) / 2);
            c.lineTo(last.x, last.y);
        };
        c.beginPath(); trace();
        c.lineTo(last.x, bottom); c.lineTo(pts[0].x, bottom); c.closePath();
        const fill = c.createLinearGradient(0, peak, 0, bottom);
        fill.addColorStop(0, clock.tint(0.22)); fill.addColorStop(1, clock.tint(0));
        c.fillStyle = fill; c.fill();
        const stroke = (from, to, colour) => {
            c.save();
            c.beginPath(); c.rect(from, 0, to - from, height); c.clip();
            c.beginPath(); trace();
            c.strokeStyle = colour; c.lineWidth = 2; c.lineCap = "round"; c.stroke();
            c.restore();
        };
        if (past > 0) stroke(0, past, clock.tint(0.35));
        stroke(past, width, clock.accent);
    }
}
