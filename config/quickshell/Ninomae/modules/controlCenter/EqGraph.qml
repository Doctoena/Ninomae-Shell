import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

// The output's EQ as a graph, Sonar's way: what the five points (EasyEffects.bands) do together as one curve over the
// frequencies (20 Hz–20 kHz, spaced as heard), ±12 dB. Drag a point: across for where, up and down for how much; the
// wheel on it, how wide; a double click flattens it. Moves are heard as they're made, and letting go keeps the curve
// as the Custom preset
Item {
    id: root
    readonly property var bands: EasyEffects.bands
    readonly property real from: EasyEffects.eqFrom
    readonly property real to: EasyEffects.eqTo
    readonly property real range: EasyEffects.eqRange
    readonly property real labelHeight: 18 // The frequencies along the bottom
    readonly property real plotHeight: height - labelHeight
    property int held: -1 // The point being dragged, or -1
    property int hovered: -1
    readonly property int shown: held >= 0 ? held : hovered // The point whose figures show
    implicitHeight: 176

    function xOf(frequency) {
        return Math.log(frequency / from) / Math.log(to / from) * width;
    }
    function frequencyAt(x) {
        return from * Math.pow(to / from, Math.max(0, Math.min(1, x / width)));
    }
    function yOf(gain) {
        return plotHeight / 2 - gain / range * (plotHeight / 2 - 10);
    }
    function gainAt(y) {
        return (plotHeight / 2 - y) / (plotHeight / 2 - 10) * range;
    }
    function hertz(frequency) {
        return frequency >= 1000 ? `${Number((frequency / 1000).toPrecision(3))} kHz` : `${Math.round(frequency)} Hz`;
    }
    function decibels(gain) {
        return `${gain > 0 ? "+" : gain < 0 ? "−" : ""}${Math.abs(gain)} dB`;
    }

    // A band's filter: the usual biquads (Robert Bristow-Johnson's), at 48 kHz. Easy Effects' filters are close enough
    // to these to draw. Null for one that's off
    readonly property real rate: 48000
    function coefficients(band) {
        if (band.type === "Off") return null;
        const rate = root.rate;
        const A = Math.pow(10, band.gain / 40);
        const w0 = 2 * Math.PI * band.frequency / rate;
        const c = Math.cos(w0), alpha = Math.sin(w0) / (2 * band.q), root2 = 2 * Math.sqrt(A) * alpha;
        let b0, b1, b2, a0, a1, a2;
        switch (band.type) {
        case "Lo-shelf":
            b0 = A * ((A + 1) - (A - 1) * c + root2); b1 = 2 * A * ((A - 1) - (A + 1) * c); b2 = A * ((A + 1) - (A - 1) * c - root2);
            a0 = (A + 1) + (A - 1) * c + root2; a1 = -2 * ((A - 1) + (A + 1) * c); a2 = (A + 1) + (A - 1) * c - root2;
            break;
        case "Hi-shelf":
            b0 = A * ((A + 1) + (A - 1) * c + root2); b1 = -2 * A * ((A - 1) + (A + 1) * c); b2 = A * ((A + 1) + (A - 1) * c - root2);
            a0 = (A + 1) - (A - 1) * c + root2; a1 = 2 * ((A - 1) - (A + 1) * c); a2 = (A + 1) - (A - 1) * c - root2;
            break;
        case "Hi-pass":
            b0 = (1 + c) / 2; b1 = -(1 + c); b2 = (1 + c) / 2; a0 = 1 + alpha; a1 = -2 * c; a2 = 1 - alpha;
            break;
        case "Lo-pass":
            b0 = (1 - c) / 2; b1 = 1 - c; b2 = (1 - c) / 2; a0 = 1 + alpha; a1 = -2 * c; a2 = 1 - alpha;
            break;
        default: // Bell, and what's drawn as one
            b0 = 1 + alpha * A; b1 = -2 * c; b2 = 1 - alpha * A; a0 = 1 + alpha / A; a1 = -2 * c; a2 = 1 - alpha / A;
        }
        // Its response's square at a frequency is a ratio of these sums against cos w and cos 2w: kept ready
        return [b0 * b0 + b1 * b1 + b2 * b2, 2 * (b0 * b1 + b1 * b2), 2 * b0 * b2,
            a0 * a0 + a1 * a1 + a2 * a2, 2 * (a0 * a1 + a1 * a2), 2 * a0 * a2];
    }
    // The bands together at a frequency, in dB (within the graph, a little past its edges)
    function curveAt(filters, frequency) {
        const w = 2 * Math.PI * frequency / root.rate, cw = Math.cos(w), c2w = Math.cos(2 * w);
        let sum = 0;
        for (const k of filters) sum += 10 * Math.log10((k[0] + k[1] * cw + k[2] * c2w) / (k[3] + k[4] * cw + k[5] * c2w));
        return Math.max(-range - 2, Math.min(range + 2, sum));
    }
    function nearest(x, y) {
        let best = -1, bestDistance = 22; // Within reach of a finger's width
        root.bands.forEach((band, i) => {
            if (band.type === "Off") return;
            const distance = Math.hypot(xOf(band.frequency) - x, yOf(band.gain) - y);
            if (distance < bestDistance) { best = i; bestDistance = distance; }
        });
        return best;
    }

    Rectangle { // The well it's drawn in
        width: parent.width
        height: root.plotHeight
        radius: Appearance.rounding.small
        color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.96)
        border.width: 1
        border.color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.92)
    }
    EqSound { // What's playing, behind it all
        graph: root
        x: 6
        y: 6
        width: parent.width - 12
        height: root.plotHeight - 12
    }
    Canvas {
        id: canvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        readonly property color accent: Appearance.colors.colPrimary
        readonly property color grid: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.93)
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width, h = root.plotHeight;
            ctx.lineWidth = 1;
            ctx.strokeStyle = grid;
            for (const f of [50, 100, 200, 500, 1000, 2000, 5000, 10000]) { // Where the labels are
                const x = Math.round(root.xOf(f)) + 0.5;
                ctx.beginPath(); ctx.moveTo(x, 6); ctx.lineTo(x, h - 6); ctx.stroke();
            }
            for (const g of [-6, 6]) {
                const y = Math.round(root.yOf(g)) + 0.5;
                ctx.beginPath(); ctx.moveTo(6, y); ctx.lineTo(w - 6, y); ctx.stroke();
            }
            const zero = Math.round(root.yOf(0)) + 0.5;
            ctx.strokeStyle = ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.84);
            ctx.beginPath(); ctx.moveTo(6, zero); ctx.lineTo(w - 6, zero); ctx.stroke();
            if (root.bands.length === 0) return;

            // The curve, a point every 3 px (the last on the edge), filled to the flat line
            const filters = root.bands.map(root.coefficients).filter(k => k !== null);
            const points = [];
            for (let x = 0; x < w + 3; x += 3) {
                const at = Math.min(x, w);
                points.push([at, root.yOf(root.curveAt(filters, root.frequencyAt(at)))]);
            }
            const trace = () => {
                ctx.beginPath();
                points.forEach(([x, y], i) => i === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y));
            };
            trace();
            ctx.lineTo(w, zero); ctx.lineTo(0, zero); ctx.closePath();
            ctx.fillStyle = ColorUtils.transparentize(accent, 0.84);
            ctx.fill();
            trace();
            ctx.lineWidth = 2.5;
            ctx.lineJoin = "round";
            ctx.strokeStyle = accent;
            ctx.stroke();
        }
        Connections {
            target: root
            function onBandsChanged() { canvas.requestPaint(); }
            function onWidthChanged() { canvas.requestPaint(); }
            function onHeightChanged() { canvas.requestPaint(); }
        }
        Connections {
            target: Appearance.colors
            function onColPrimaryChanged() { canvas.requestPaint(); }
        }
    }

    // The frequencies under it
    Repeater {
        model: [{ f: 50, t: "50" }, { f: 100, t: "100" }, { f: 200, t: "200" }, { f: 500, t: "500" }, { f: 1000, t: "1k" },
            { f: 2000, t: "2k" }, { f: 5000, t: "5k" }, { f: 10000, t: "10k" }]
        delegate: StyledText {
            required property var modelData
            x: root.xOf(modelData.f) - width / 2
            y: root.plotHeight + 3
            text: modelData.t
            font.family: Appearance.font.family.numbers
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtext
        }
    }
    StyledText { // And the gains at the side
        x: 10
        y: root.yOf(root.range) - height / 2 + 2
        text: `+${root.range}`
        font.family: Appearance.font.family.numbers
        font.pixelSize: Appearance.font.pixelSize.smallest
        color: Appearance.colors.colSubtext
    }
    StyledText {
        x: 10
        y: root.yOf(-root.range) - height / 2 - 2
        text: `−${root.range}`
        font.family: Appearance.font.family.numbers
        font.pixelSize: Appearance.font.pixelSize.smallest
        color: Appearance.colors.colSubtext
    }

    // The points: numbered, the one held or under the pointer bigger, its figures over it
    Repeater {
        model: root.bands
        delegate: Item {
            id: point
            required property var modelData
            required property int index
            readonly property bool active: root.shown === index
            visible: modelData.type !== "Off"
            x: root.xOf(modelData.frequency)
            y: root.yOf(modelData.gain)
            Rectangle {
                anchors.centerIn: parent
                width: point.active ? 22 : 18
                height: width
                radius: width / 2
                color: point.active ? Appearance.colors.colPrimary : Appearance.colors.colLayer1
                border.width: 2
                border.color: Appearance.colors.colPrimary
                Behavior on width { NumberAnimation { duration: 120 } }
                StyledText {
                    anchors.centerIn: parent
                    text: point.index + 1
                    font.family: Appearance.font.family.numbers
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: Font.Medium
                    color: point.active ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                }
            }
            Rectangle { // Its figures: where, how much, how wide
                visible: point.active
                readonly property real halfWidth: width / 2
                x: Math.max(-point.x + 4, Math.min(root.width - point.x - width - 4, -halfWidth))
                y: point.y > 44 ? -height - 16 : 16
                width: figures.implicitWidth + 16
                height: figures.implicitHeight + 8
                radius: height / 2
                color: Appearance.colors.colTooltip
                StyledText {
                    id: figures
                    anchors.centerIn: parent
                    text: `${root.hertz(point.modelData.frequency)} · ${root.decibels(point.modelData.gain)} · Q ${point.modelData.q}`
                    font.family: Appearance.font.family.numbers
                    font.pixelSize: Appearance.font.pixelSize.smallest + 1
                    color: Appearance.colors.colOnTooltip
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true // A point's drag is its own, not the page's to scroll
        cursorShape: root.held >= 0 ? Qt.ClosedHandCursor : root.hovered >= 0 ? Qt.OpenHandCursor : Qt.ArrowCursor
        onPositionChanged: mouse => {
            if (root.held >= 0)
                EasyEffects.setBand(root.held, root.frequencyAt(mouse.x), root.gainAt(Math.min(mouse.y, root.plotHeight)));
            else
                root.hovered = root.nearest(mouse.x, mouse.y);
        }
        onPressed: mouse => {
            root.held = root.nearest(mouse.x, mouse.y);
            mouse.accepted = root.held >= 0; // Not on a point: the page's, to scroll
        }
        onReleased: {
            if (root.held >= 0) EasyEffects.saveCurve();
            root.held = -1;
        }
        onExited: if (root.held < 0) root.hovered = -1
        onDoubleClicked: mouse => {
            const i = root.nearest(mouse.x, mouse.y);
            if (i < 0) return;
            EasyEffects.setBand(i, undefined, 0);
            EasyEffects.saveCurve();
        }
        onWheel: wheel => {
            const i = root.hovered;
            if (i < 0) { wheel.accepted = false; return; } // Not on a point: the page scrolls
            const band = root.bands[i];
            EasyEffects.setBand(i, undefined, undefined, band.q * (wheel.angleDelta.y > 0 ? 1.15 : 1 / 1.15));
            saveLater.restart();
        }
    }
    Timer { // The wheel's turns kept once they stop
        id: saveLater
        interval: 600
        onTriggered: EasyEffects.saveCurve()
    }
}
