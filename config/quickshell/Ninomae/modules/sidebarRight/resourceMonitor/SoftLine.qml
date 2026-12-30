import QtQuick

// A usage history as a soft line: smoothed through the samples, its fill fading out downwards, a lit dot on the
// newest. The strip's tiles draw the last minute scaled to at least 30 points (steady stays flat); the panel draws two
// minutes from the floor up, with the average as a dashed line. areaOnly (the strip's boxes): just a faint
// area from the floor up to the level, no line, clipped to the box's corners. Repaints only when its samples change
Canvas {
    id: root
    property var samples: [] // 0–1, the oldest first
    property color colour
    property bool fromFloor: false // Scale from 0 (the panel) instead of a 30-point window round the samples (a tile)
    property bool showAverage: false
    property bool areaOnly: false
    property real leftRadius: 0
    property real rightRadius: 0
    property color averageColour: "transparent"
    onSamplesChanged: requestPaint()
    onColourChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const c = getContext("2d");
        c.reset();
        const d = samples, n = d.length, W = width, H = height;
        if (n === 0 || W <= 0 || H <= 0) return;
        const mn = Math.min(...d), mx = Math.max(...d), span = 0.3;
        let lo, hi;
        if (areaOnly) {
            lo = 0;
            hi = 1;
        } else if (fromFloor) {
            lo = 0;
            hi = Math.min(1, Math.max(span, mx * 1.15));
        } else if (mx - mn < span) {
            hi = Math.min(1, Math.max(0, (mx + mn) / 2 - span / 2) + span);
            lo = hi - span;
        } else {
            lo = Math.max(0, mn - 0.02);
            hi = Math.min(1, mx + 0.02);
        }
        const yOf = v => H - 1.5 - (v - lo) / (hi - lo) * (H - 3);
        const pts = d.map((v, i) => [n === 1 ? W : i / (n - 1) * W, yOf(v)]);
        if (n === 1) pts.unshift([0, pts[0][1]]);
        const path = () => {
            c.beginPath();
            c.moveTo(pts[0][0], pts[0][1]);
            for (let i = 1; i < pts.length - 1; i++) {
                const midX = (pts[i][0] + pts[i + 1][0]) / 2, midY = (pts[i][1] + pts[i + 1][1]) / 2;
                c.quadraticCurveTo(pts[i][0], pts[i][1], midX, midY);
            }
            c.lineTo(pts[pts.length - 1][0], pts[pts.length - 1][1]);
        };
        const col = a => Qt.rgba(colour.r, colour.g, colour.b, a);
        if (areaOnly) {
            c.beginPath();
            const l = leftRadius, r = rightRadius;
            c.moveTo(l, 0);
            c.arcTo(W, 0, W, H, r);
            c.arcTo(W, H, 0, H, r);
            c.arcTo(0, H, 0, 0, l);
            c.arcTo(0, 0, W, 0, l);
            c.clip();
            path();
            c.lineTo(W, H);
            c.lineTo(0, H);
            c.closePath();
            c.fillStyle = col(0.17);
            c.fill();
            return;
        }
        path();
        c.lineTo(W, H);
        c.lineTo(0, H);
        c.closePath();
        const g = c.createLinearGradient(0, 0, 0, H);
        g.addColorStop(0, col(0.3));
        g.addColorStop(1, col(0));
        c.fillStyle = g;
        c.fill();
        if (showAverage && n > 1) {
            const ay = yOf(d.reduce((a, b) => a + b, 0) / n);
            c.strokeStyle = averageColour;
            c.lineWidth = 1;
            c.setLineDash([3, 3]);
            c.beginPath();
            c.moveTo(0, ay);
            c.lineTo(W, ay);
            c.stroke();
            c.setLineDash([]);
        }
        path();
        c.strokeStyle = col(1);
        c.lineWidth = 1.6;
        c.lineCap = "round";
        c.lineJoin = "round";
        c.stroke();
        const p = pts[pts.length - 1]; // Now
        c.fillStyle = col(0.3);
        c.beginPath();
        c.arc(p[0] - 1.5, p[1], 4, 0, Math.PI * 2);
        c.fill();
        c.fillStyle = col(1);
        c.beginPath();
        c.arc(p[0] - 1.5, p[1], 2, 0, Math.PI * 2);
        c.fill();
    }
}
