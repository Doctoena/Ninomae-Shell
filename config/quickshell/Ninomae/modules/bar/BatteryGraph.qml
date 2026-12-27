import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Shapes
// The battery drawer's graph, on one time axis: the charge over the last 12 hours (washed while plugged in, faint
// dashes while the laptop was off or asleep), a dot for now, and dashes on to when it's empty or full. Under it bars
// of how much power it drew on battery, the heavy stretches brighter, and the hours. Point at it for the time, charge
// and power there
BarSegment {
    id: root
    property real now // Unix seconds, as every time here
    property real ahead: 0 // Seconds until it's empty or full, 0 when there's no telling
    property color accent: Appearance.colors.colPrimary
    // Plugged in or not over the span, [{ a, b, on }] in unix seconds: from the log's changes, then the live state (the
    // log lags by minutes). Where the log starts inside the span, they start with it
    readonly property var spans: {
        const from = root.from;
        const changes = Battery.historyChanges.filter(c => c.t > from && c.t < root.now);
        let state = Battery.historyStartPlugged;
        const last = changes.length ? changes[changes.length - 1].plugged : state;
        if (last !== null && last !== Battery.isPluggedIn)
            changes.push({ t: Math.max(from, Math.min(root.now, Battery.pluggedSince > 0 ? Battery.pluggedSince : root.now)), plugged: Battery.isPluggedIn });
        const out = [];
        let start = from;
        for (const c of changes) {
            if (state !== null && c.t > start) out.push({ a: start, b: c.t, on: state });
            start = Math.max(start, c.t);
            state = c.plugged;
        }
        if (state !== null && root.now > start) out.push({ a: start, b: root.now, on: state });
        return out.filter(s => s.b - s.a >= 60);
    }
    readonly property real from: now - Battery.historySpan
    readonly property real shownAhead: Math.min(ahead, 4 * 3600) // More would squeeze what's been
    readonly property real inset: 12
    readonly property real lineTop: 12
    readonly property real lineHeight: 46
    readonly property real barsFoot: lineTop + lineHeight + (Battery.draw.length > 0 ? 28 : 6) // No room for bars there are none of
    readonly property real target: Battery.isCharging ? 1 : 0
    readonly property var samples: Battery.history.filter(s => s.t < now).concat([{ t: now, v: Battery.percentage }]) // The log, and a live point for now
    readonly property real drawTop: Math.max(40, ...Battery.draw.map(d => d.w)) // What the tallest bar stands for
    readonly property real drawMean: Battery.draw.length ? Battery.draw.reduce((sum, d) => sum + d.w, 0) / Battery.draw.length : 0
    function xAt(t) { return inset + (width - inset * 2) * Math.max(0, Math.min(1, (t - from) / (now + shownAhead - from))); }
    function yAt(v) { return lineTop + lineHeight * (1 - Math.max(0, Math.min(1, v))); }
    function levelAt(t) { // Between the samples round it, -1 before the first. Ahead, along the dashes
        if (t > now) return Battery.percentage + (target - Battery.percentage) * Math.min(1, (t - now) / ahead);
        const next = samples.findIndex(s => s.t >= t);
        if (next < 0 || (next === 0 && samples[0].t > t)) return -1;
        if (next === 0) return samples[0].v;
        const a = samples[next - 1], b = samples[next];
        return b.t > a.t ? a.v + (b.v - a.v) * (t - a.t) / (b.t - a.t) : b.v;
    }
    function clock(t) { return Qt.locale().toString(new Date(t * 1000), DateTime.is12Hour ? "h:mm AP" : "HH:mm"); }
    height: barsFoot + 24
    // Made anew each time the drawer opens, on every screen's bar
    Component.onCompleted: Battery.drawWatchers++
    Component.onDestruction: Battery.drawWatchers--
    roundStart: true
    roundEnd: true
    cap: 18

    function gapAt(t) { return Battery.historyGaps.find(g => t > g.a && t < g.b) ?? null; }
    // The line in its stretches, broken where the laptop was off or asleep, and what joins them there
    readonly property var stretches: {
        const out = [];
        if (width <= 0) return out;
        const starts = new Set(Battery.historyGaps.map(g => g.b));
        for (const s of samples) {
            if (out.length === 0 || starts.has(s.t)) out.push([]);
            out[out.length - 1].push(Qt.point(xAt(s.t), yAt(s.v)));
        }
        return out;
    }
    readonly property var bridges: stretches.slice(1).map((s, i) => [stretches[i][stretches[i].length - 1], s[0]])
    readonly property var lines: stretches.filter(s => s.length > 1)
    Repeater { // Plugged in: washed
        model: root.spans.filter(s => s.on)
        Rectangle {
            required property var modelData
            x: root.xAt(modelData.a)
            width: root.xAt(modelData.b) - x
            y: root.lineTop - 4
            height: root.lineHeight + 4
            color: ColorUtils.transparentize(root.accent, 0.92)
        }
    }
    Shape {
        anchors.fill: parent
        visible: root.stretches.length > 0
        preferredRendererType: Shape.CurveRenderer // Smooth edges without multisampling or a layer
        ShapePath {
            strokeColor: "transparent"
            fillColor: ColorUtils.transparentize(root.accent, 0.85)
            PathMultiline {
                paths: root.lines.map(s => s.concat([Qt.point(s[s.length - 1].x, root.yAt(0)), Qt.point(s[0].x, root.yAt(0))]))
            }
        }
        ShapePath {
            strokeColor: root.accent
            strokeWidth: 2
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathMultiline { paths: root.lines }
        }
        ShapePath { // Off or asleep
            strokeColor: Appearance.ink(0.28)
            strokeWidth: 1.5
            strokeStyle: ShapePath.DashLine
            dashPattern: [1.5, 3]
            capStyle: ShapePath.FlatCap
            fillColor: "transparent"
            PathMultiline { paths: root.bridges }
        }
        ShapePath { // On to empty or full
            strokeColor: root.shownAhead > 0 ? ColorUtils.transparentize(root.accent, 0.35) : "transparent"
            strokeWidth: 1.5
            strokeStyle: ShapePath.DashLine
            dashPattern: [2, 2.5]
            capStyle: ShapePath.FlatCap
            fillColor: "transparent"
            startX: root.xAt(root.now)
            startY: root.yAt(Battery.percentage)
            PathLine {
                x: root.xAt(root.now + root.shownAhead)
                y: root.yAt(root.shownAhead > 0 ? root.levelAt(root.now + root.shownAhead) : Battery.percentage)
            }
        }
    }
    Repeater { // And says so, for how long when there's room, clear of the line
        model: Battery.historyGaps
        StyledText {
            id: label
            required property var modelData
            readonly property real start: root.xAt(modelData.a)
            readonly property real room: root.xAt(modelData.b) - start - 8
            readonly property string word: modelData.off ? Translation.tr("Off") : Translation.tr("Asleep")
            readonly property string full: (modelData.off ? Translation.tr("Off for %1") : Translation.tr("Asleep for %1")).arg(Battery.formatTime(modelData.b - modelData.a))
            readonly property bool above: root.levelAt((Math.max(root.from, modelData.a) + modelData.b) / 2) < 0.5
            visible: implicitWidth <= room && !pointer.shown // Its own words say so then
            x: start + 4 + (room - width) / 2
            y: above ? root.lineTop + 4 : root.lineTop + root.lineHeight - height - 1
            text: fullSize.width + 4 <= room ? full : word
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtextGlass
            TextMetrics { id: fullSize; font: label.font; text: label.full }
        }
    }
    StyledText {
        visible: Battery.history.length === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.lineTop + (root.lineHeight - height) / 2
        text: Translation.tr("No history yet")
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtextGlass
    }
    Rectangle { // Where it's empty or full, when that's on the graph
        visible: root.ahead > 0 && root.ahead <= root.shownAhead
        x: root.xAt(root.now + root.ahead) - 4
        y: root.yAt(root.target) - 4
        width: 8
        height: 8
        radius: 4
        color: Appearance.colors.colLayer0
        border { width: 1.5; color: root.accent }
    }
    Rectangle { // Now
        x: root.xAt(root.now) - 5.5
        y: root.yAt(Battery.percentage) - 5.5
        width: 11
        height: 11
        radius: 5.5
        color: root.accent
        border { width: 2; color: Appearance.colors.colLayer0 }
    }

    Repeater { // The power it drew, a quarter of an hour each
        model: Battery.draw
        Rectangle {
            required property var modelData
            readonly property real start: Math.max(root.from, modelData.t)
            readonly property real end: Math.min(root.now, modelData.t + Battery.drawStep)
            visible: end > start
            x: root.xAt(start) + 0.75
            width: Math.max(1.5, root.xAt(end) - root.xAt(start) - 1.5)
            height: Math.max(2, 20 * modelData.w / root.drawTop)
            y: root.barsFoot - height
            radius: Math.min(1.5, width / 2)
            color: ColorUtils.transparentize(root.accent, modelData.w > root.drawMean * 1.25 ? 0.1 : 0.6)
        }
    }

    // The hours along the foot, every fourth, clear of now's
    readonly property var hours: {
        const out = [];
        const at = new Date(from * 1000);
        at.setMinutes(0, 0, 0);
        for (at.setHours(at.getHours() + 1); at.getTime() / 1000 < now - 5400; at.setHours(at.getHours() + 1))
            if (at.getHours() % 4 === 0) out.push(at.getTime() / 1000);
        return out;
    }
    Repeater {
        model: root.hours
        StyledText {
            required property real modelData
            visible: !pointer.shown
            x: Math.max(root.inset, root.xAt(modelData) - width / 2)
            y: root.barsFoot + 4
            text: Qt.locale().toString(new Date(modelData * 1000), DateTime.is12Hour ? "h AP" : "HH:mm")
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtextGlass
        }
    }
    StyledText {
        visible: !pointer.shown
        x: Math.min(root.width - root.inset - width, root.xAt(root.now) - width / 2)
        y: root.barsFoot + 4
        text: Translation.tr("Now")
        font.pixelSize: Appearance.font.pixelSize.smallest
        font.weight: Font.DemiBold
        color: root.accent
    }

    MouseArea { // What it was, or will be, where you point
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        readonly property real time: root.from + (root.now + root.shownAhead - root.from)
            * Math.max(0, Math.min(1, (mouseX - root.inset) / Math.max(1, root.width - root.inset * 2)))
        readonly property real level: containsMouse ? root.levelAt(time) : -1
        readonly property bool shown: level >= 0
        readonly property string words: {
            if (!shown) return "";
            const gap = root.gapAt(time);
            if (gap) return root.clock(time) + " · " + (gap.off ? Translation.tr("Off") : Translation.tr("Asleep"));
            const percent = Math.round(level * 100) + "%";
            const parts = [root.clock(time), time > root.now ? Translation.tr("about %1").arg(percent) : percent];
            const drew = time > root.now ? null : Battery.draw.find(d => time >= d.t && time < d.t + Battery.drawStep);
            if (drew) parts.push(Math.round(drew.w) + " W");
            return parts.join(" · ");
        }
        Rectangle {
            visible: pointer.shown
            x: root.xAt(pointer.time) - 0.5
            y: root.lineTop - 4
            width: 1
            height: root.barsFoot - y
            color: Appearance.ink(0.35)
        }
        Rectangle {
            visible: pointer.shown
            x: root.xAt(pointer.time) - 3
            y: root.yAt(pointer.level) - 3
            width: 6
            height: 6
            radius: 3
            color: Appearance.colors.colInk
        }
        StyledText {
            visible: pointer.shown
            x: Math.max(root.inset, Math.min(root.width - root.inset - width, root.xAt(pointer.time) - width / 2))
            y: root.barsFoot + 4
            text: pointer.words
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
    }
}
