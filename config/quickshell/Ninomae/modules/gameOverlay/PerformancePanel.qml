import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// The in-game overlay's performance (G2b4): the frame rate as a big dial when MangoHud gives one (full at the screen's
// refresh rate), the CPU and GPU smaller at its sides with their memory as a thin arc inside (without a frame rate, the
// two of them big), and under them the last few minutes as one graph, the frame rate on it dashed. The GPU is the one
// the game draws on (perf, from game_perf.py): on an integrated one, the game's share of it, and a warning when there's
// a faster one it isn't using
GlassWell {
    id: root
    property var cpuHistory: []
    property var gpuHistory: []
    property var fpsHistory: []
    property var cpuStats: null // { sum, count, peak } over the session
    property var gpuStats: null
    property var perf: ({}) // { gpu, integrated, busy, fps, fpsAvg, fpsLow }
    property bool onIntegrated: false // The game draws on an integrated GPU
    property real refreshRate: 60
    property real sampleInterval: 3000 // Between the histories' samples
    readonly property string integratedName: perf.gpu === "amd" ? Translation.tr("AMD graphics") : Translation.tr("Intel graphics")
    readonly property bool hasFps: (perf.fps ?? -1) > 0
    readonly property bool hasGpu: onIntegrated || ResourceUsage.gpuDetected
    readonly property bool gpuOff: !onIntegrated && ResourceUsage.gpuAsleep
    readonly property real gpuUsage: onIntegrated ? Math.max(0, perf.busy) : gpuOff ? 0 : ResourceUsage.gpuUsage
    readonly property bool vramShown: !onIntegrated && ResourceUsage.vramTotal > 0 && !gpuOff
    readonly property color fpsColour: ColorUtils.mix(Appearance.colors.colInk, Appearance.colors.colPrimary, 0.8)
    readonly property color gpuColour: Appearance.colors.colTertiary
    readonly property real bigSize: Math.min(150, width * 0.31)
    readonly property real smallSize: hasFps ? Math.min(112, width * 0.23) : bigSize
    function averageOf(stats) { return (stats?.count ?? 0) > 1 ? stats.sum / stats.count : -1; }
    function detail(temp, stats) { // Its temperature, and the session's average and peak once there are two samples
        const parts = [];
        if (temp > 0) parts.push(Math.round(temp) + "°C");
        if ((stats?.count ?? 0) > 1)
            parts.push(Translation.tr("avg %1").arg(Math.round(stats.sum / stats.count * 100)), Translation.tr("peak %1").arg(Math.round(stats.peak * 100)));
        return parts.join("  ·  ");
    }
    radius: 24
    implicitHeight: content.implicitHeight + 28

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16; topMargin: 12 }
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            Item { Layout.fillWidth: true }
            UsageDial {
                Layout.alignment: Qt.AlignBottom
                size: root.smallSize
                label: Translation.tr("CPU")
                valueText: Math.round(ResourceUsage.cpuUsage * 100)
                unit: "%"
                note: ResourceUsage.cpuTemp > 0 ? Math.round(ResourceUsage.cpuTemp) + "°" : ""
                under: Translation.tr("RAM %1 / %2 GB").arg((ResourceUsage.memoryUsed / 1048576).toFixed(1)).arg((ResourceUsage.memoryTotal / 1048576).toFixed(0))
                tip: root.detail(ResourceUsage.cpuTemp, root.cpuStats)
                fraction: ResourceUsage.cpuUsage
                average: root.averageOf(root.cpuStats)
                inner: ResourceUsage.memoryUsed / Math.max(1, ResourceUsage.memoryTotal)
                warning: ResourceUsage.cpuUsage >= 0.9 || ResourceUsage.cpuTemp >= 90
            }
            Item { Layout.fillWidth: true }
            UsageDial {
                visible: root.hasFps
                size: root.bigSize
                label: Translation.tr("FPS")
                valueText: Math.round(root.perf.fps ?? 0)
                under: Translation.tr("avg %1  ·  low %2").arg(Math.round(root.perf.fpsAvg ?? 0)).arg(Math.round(root.perf.fpsLow ?? 0))
                fraction: (root.perf.fps ?? 0) / root.refreshRate
                average: (root.perf.fpsAvg ?? 0) > 0 ? root.perf.fpsAvg / root.refreshRate : -1
                colour: root.fpsColour
            }
            Item { Layout.fillWidth: true; visible: root.hasFps }
            UsageDial {
                Layout.alignment: Qt.AlignBottom
                visible: root.hasGpu
                size: root.smallSize
                label: Translation.tr("GPU")
                valueText: root.gpuOff ? Translation.tr("Off") : Math.round(root.gpuUsage * 100)
                unit: root.gpuOff ? "" : "%"
                note: !root.onIntegrated && !root.gpuOff && ResourceUsage.gpuTemp > 0 ? Math.round(ResourceUsage.gpuTemp) + "°" : ""
                under: root.vramShown ? Translation.tr("VRAM %1 / %2 GB").arg(ResourceUsage.vramUsed.toFixed(1)).arg(ResourceUsage.vramTotal.toFixed(0)) : ""
                tip: root.detail(root.onIntegrated || root.gpuOff ? 0 : ResourceUsage.gpuTemp, root.gpuStats)
                fraction: root.gpuUsage
                average: root.averageOf(root.gpuStats)
                inner: root.vramShown ? ResourceUsage.vramUsed / ResourceUsage.vramTotal : -1
                colour: root.gpuColour
                warning: root.gpuUsage >= 0.95
            }
            Item { Layout.fillWidth: true; visible: root.hasGpu }
        }
        RowLayout { // What each line is, and how far back they go
            Layout.fillWidth: true
            spacing: 14
            Key { visible: root.hasFps; label: Translation.tr("FPS"); colour: root.fpsColour }
            Key { label: Translation.tr("CPU"); colour: Appearance.colors.colPrimary }
            Key { visible: root.hasGpu; label: Translation.tr("GPU"); colour: root.gpuColour }
            Item { Layout.fillWidth: true }
            StyledText {
                readonly property int minutes: Math.max(1, Math.round(root.cpuHistory.length * root.sampleInterval / 60000))
                text: Translation.tr("last %1 min").arg(minutes)
                font.pixelSize: 11
                color: Appearance.colors.colSubtext
            }
        }
        Item { // The graph: 100 % is also the screen's refresh rate
            Layout.fillWidth: true
            implicitHeight: 70
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    y: Math.round((parent.height - 1) * index / 2)
                    width: plot.width
                    height: 1
                    color: Appearance.ink(0.07)
                }
            }
            Repeater {
                model: ["100", "50", "0"]
                StyledText {
                    required property string modelData
                    required property int index
                    anchors.right: parent.right
                    y: (parent.height - 1) * index / 2 - height / 2
                    text: modelData
                    font.family: Appearance.font.family.numbers
                    font.pixelSize: 10
                    color: Appearance.colors.colSubtext
                }
            }
            Item {
                id: plot
                anchors { fill: parent; rightMargin: 30 }
                // Newest on the right; they share the CPU's time scale, which has the most samples. One sample: a level line
                function pointsOf(history, top) {
                    const samples = history.length === 1 ? [history[0], history[0]] : history;
                    const span = Math.max(1, root.cpuHistory.length - 1, samples.length - 1);
                    return samples.map((v, i) => Qt.point(width * (1 - (samples.length - 1 - i) / span),
                                                          2 + (height - 4) * (1 - Math.max(0, Math.min(1, v / top)))));
                }
                Line { points: plot.pointsOf(root.cpuHistory, 1); colour: Appearance.colors.colPrimary }
                Line { points: root.hasGpu ? plot.pointsOf(root.gpuHistory, 1) : []; colour: root.gpuColour }
                Line { points: root.hasFps ? plot.pointsOf(root.fpsHistory, root.refreshRate) : []; colour: root.fpsColour; dashed: true }
            }
        }
        RowLayout { // On the integrated GPU when there's a faster one
            Layout.fillWidth: true
            visible: root.onIntegrated && ResourceUsage.gpuDetected
            spacing: 8
            MaterialSymbol {
                Layout.alignment: Qt.AlignTop
                text: "warning"
                iconSize: 18
                color: Appearance.colors.colError
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Translation.tr("The game is running on the %1, not the %2, so it's slower than it could be.")
                    .arg(root.integratedName).arg(ResourceUsage.gpuName || Translation.tr("faster GPU"))
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colError
            }
        }
    }

    component Key: Row {
        id: key
        property string label
        property color colour
        spacing: 5
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 12
            height: 3
            radius: 1.5
            color: key.colour
        }
        StyledText {
            text: key.label
            font.pixelSize: 11
            color: Appearance.colors.colOnLayer0
        }
    }
    component Line: Shape {
        id: line
        property var points: []
        property color colour
        property bool dashed: false
        readonly property var end: points.length > 0 ? points[points.length - 1] : null
        anchors.fill: parent
        visible: points.length > 1
        preferredRendererType: Shape.CurveRenderer // Smooth edges without multisampling or a layer
        ShapePath {
            strokeColor: "transparent"
            fillColor: line.dashed ? "transparent" : ColorUtils.transparentize(line.colour, 0.86)
            PathPolyline {
                path: line.points.length > 1 && !line.dashed
                    ? line.points.concat([Qt.point(line.width, line.height), Qt.point(line.points[0].x, line.height)]) : []
            }
        }
        ShapePath {
            strokeColor: line.dashed ? ColorUtils.transparentize(line.colour, 0.25) : line.colour
            strokeWidth: line.dashed ? 1.5 : 2
            strokeStyle: line.dashed ? ShapePath.DashLine : ShapePath.SolidLine
            dashPattern: [2, 2.5]
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: line.dashed ? ShapePath.FlatCap : ShapePath.RoundCap
            PathPolyline { path: line.points }
        }
        Rectangle { // Now
            visible: !line.dashed && line.end !== null
            x: (line.end?.x ?? 0) - 3
            y: (line.end?.y ?? 0) - 3
            width: 6
            height: 6
            radius: 3
            color: line.colour
        }
    }
}
