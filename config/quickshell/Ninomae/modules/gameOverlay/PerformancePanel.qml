import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// The in-game overlay's performance: the frame rate, when MangoHud gives one, solid beside the CPU and GPU, each with its
// heat and memory (the session's average and peak when pointed at), red when it's at its limit. Joined under them, the
// last few minutes as one graph, the frame rate the strongest line on it. The GPU is the one the game draws on (perf,
// from game_perf.py): on an integrated one, the game's share of it, and a warning when there's a faster one it isn't using
EdgePanel {
    id: root
    signal putAway()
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
    readonly property color cpuColour: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.45)
    readonly property color gpuColour: Appearance.colors.colTertiary
    function detail(temp, stats) { // Its temperature, and the session's average and peak once there are two samples
        const parts = [];
        if (temp > 0) parts.push(Math.round(temp) + "°C");
        if ((stats?.count ?? 0) > 1)
            parts.push(Translation.tr("avg %1").arg(Math.round(stats.sum / stats.count * 100)), Translation.tr("peak %1").arg(Math.round(stats.peak * 100)));
        return parts.join("  ·  ");
    }
    PanelHead {
        Layout.fillWidth: true
        icon: "monitoring"
        title: Translation.tr("Performance")
        detail: Translation.tr("last %1 min").arg(Math.max(1, Math.round(root.cpuHistory.length * root.sampleInterval / 60000)))
        onPutAway: root.putAway()
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3
        RowLayout {
            Layout.fillWidth: true
            spacing: 3
            PerformanceTile {
                visible: root.hasFps
                firstCol: true
                solid: true
                label: Translation.tr("FPS")
                figure: Math.round(root.perf.fps ?? 0)
                under: Translation.tr("avg %1 · low %2").arg(Math.round(root.perf.fpsAvg ?? 0)).arg(Math.round(root.perf.fpsLow ?? 0))
            }
            PerformanceTile {
                firstCol: !root.hasFps
                lastCol: !root.hasGpu
                label: Translation.tr("CPU")
                line: root.cpuColour
                figure: Math.round(ResourceUsage.cpuUsage * 100)
                unit: "%"
                under: [ResourceUsage.cpuTemp > 0 ? Math.round(ResourceUsage.cpuTemp) + "°" : "",
                    Translation.tr("%1 GB").arg((ResourceUsage.memoryUsed / 1048576).toFixed(1))].filter(t => t).join(" · ")
                tip: [root.detail(ResourceUsage.cpuTemp, root.cpuStats), Translation.tr("%1 of %2 GB of memory").arg((ResourceUsage.memoryUsed / 1048576).toFixed(1)).arg((ResourceUsage.memoryTotal / 1048576).toFixed(0))].filter(t => t).join("\n")
                warning: ResourceUsage.cpuTemp >= 90
            }
            PerformanceTile {
                visible: root.hasGpu
                lastCol: true
                label: Translation.tr("GPU")
                line: root.gpuColour
                figure: root.gpuOff ? Translation.tr("Off") : Math.round(root.gpuUsage * 100)
                unit: root.gpuOff ? "" : "%"
                readonly property real heat: root.onIntegrated || root.gpuOff ? 0 : ResourceUsage.gpuTemp
                under: [heat > 0 ? Math.round(heat) + "°" : "",
                    root.vramShown ? Translation.tr("%1 of %2 GB").arg(ResourceUsage.vramUsed.toFixed(1)).arg(ResourceUsage.vramTotal.toFixed(0)) : ""].filter(t => t).join(" · ")
                tip: root.detail(heat, root.gpuStats)
                warning: heat >= 90
            }
        }
        OverlayPiece {
            Layout.fillWidth: true
            implicitHeight: 94
            lastRow: true
            firstCol: true
            lastCol: true
            Item { // The graph: 100 % is also the screen's refresh rate
                anchors { fill: parent; margins: 12; leftMargin: 14; rightMargin: 10 }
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
                        font.pixelSize: 11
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
                    Line { points: plot.pointsOf(root.cpuHistory, 1); colour: root.cpuColour }
                    Line { points: root.hasGpu ? plot.pointsOf(root.gpuHistory, 1) : []; colour: root.gpuColour }
                    Line { points: root.hasFps ? plot.pointsOf(root.fpsHistory, root.refreshRate) : []; colour: Appearance.colors.colPrimary; main: true }
                }
            }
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

    component Line: Shape {
        id: line
        property var points: []
        property color colour
        property bool main: false // The strongest, filled under
        readonly property var end: points.length > 0 ? points[points.length - 1] : null
        anchors.fill: parent
        visible: points.length > 1
        preferredRendererType: Shape.CurveRenderer // Smooth edges without multisampling or a layer
        ShapePath {
            strokeColor: "transparent"
            fillColor: line.main ? ColorUtils.transparentize(line.colour, 0.86) : "transparent"
            PathPolyline {
                path: line.points.length > 1 && line.main
                    ? line.points.concat([Qt.point(line.width, line.height), Qt.point(line.points[0].x, line.height)]) : []
            }
        }
        ShapePath {
            strokeColor: line.colour
            strokeWidth: line.main ? 2.5 : 1.5
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathPolyline { path: line.points }
        }
        Rectangle { // Now
            visible: line.end !== null
            x: (line.end?.x ?? 0) - 3
            y: (line.end?.y ?? 0) - 3
            width: 6
            height: 6
            radius: 3
            color: line.colour
        }
    }
}
