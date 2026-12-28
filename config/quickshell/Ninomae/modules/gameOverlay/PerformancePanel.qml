import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// The in-game overlay's performance: the frame rate over its last few minutes, on a scale of its own with its worst drop
// marked, and joined under it the CPU and GPU, each with its heat, red when it's at its limit. Without MangoHud there's no
// frame rate, and the GPU has the graph (the CPU when there's no GPU to read). Averages, peaks, memory and what holds the
// game back are said when pointed at. The GPU is the one the game draws on (perf, from game_perf.py): on an integrated
// one, the game's share of it, and a warning when there's a faster one it isn't using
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
    property real sampleInterval: 3000 // Between the histories' samples
    readonly property string integratedName: perf.gpu === "amd" ? Translation.tr("AMD graphics") : Translation.tr("Intel graphics")
    readonly property bool hasFps: (perf.fps ?? -1) > 0
    readonly property bool hasGpu: onIntegrated || ResourceUsage.gpuDetected
    readonly property bool gpuOff: !onIntegrated && ResourceUsage.gpuAsleep
    readonly property real gpuUsage: onIntegrated ? Math.max(0, perf.busy) : gpuOff ? 0 : ResourceUsage.gpuUsage
    readonly property bool vramShown: !onIntegrated && ResourceUsage.vramTotal > 0 && !gpuOff
    // What the graph shows
    readonly property string graphed: hasFps ? "fps" : hasGpu && !gpuOff ? "gpu" : "cpu"
    readonly property var history: graphed === "fps" ? fpsHistory : graphed === "gpu" ? gpuHistory : cpuHistory
    readonly property color graphColour: graphed === "gpu" ? Appearance.colors.colTertiary : Appearance.colors.colPrimary
    function percent(value) { return `${Math.round(value * 100)}%`; }
    function detail(stats) { // The session's average and peak, once there are two samples
        return (stats?.count ?? 0) > 1 ? Translation.tr("avg %1  ·  peak %2").arg(percent(stats.sum / stats.count)).arg(percent(stats.peak)) : "";
    }
    PanelHead {
        Layout.fillWidth: true
        icon: "monitoring"
        title: Translation.tr("Performance")
        onPutAway: root.putAway()
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3
        OverlayPiece {
            id: graph
            Layout.fillWidth: true
            implicitHeight: 122
            firstRow: true
            firstCol: true
            lastCol: true
            HoverHandler { id: graphHover }
            StyledToolTip {
                extraVisibleCondition: graphHover.hovered && text !== ""
                text: [Translation.tr("The last %1 min").arg(Math.max(1, Math.round(root.history.length * root.sampleInterval / 60000)))
                        + (root.hasFps ? "  ·  " + Translation.tr("avg %1").arg(Math.round(root.perf.fpsAvg ?? 0)) : ""),
                    root.hasFps && root.hasGpu && root.gpuUsage >= 0.95 ? Translation.tr("The GPU is what limits it now") : ""].filter(t => t).join("\n")
            }
            StyledText {
                id: figure
                x: 14
                y: 4
                text: root.graphed === "fps" ? Math.round(root.perf.fps) : Math.round((root.graphed === "gpu" ? root.gpuUsage : ResourceUsage.cpuUsage) * 100)
                font.family: Appearance.font.family.expressive
                font.pixelSize: 34
                font.weight: Font.DemiBold
                color: root.graphColour
            }
            StyledText {
                anchors { left: figure.right; leftMargin: 5; baseline: figure.baseline }
                text: root.graphed === "fps" ? Translation.tr("FPS") : root.graphed === "gpu" ? Translation.tr("% GPU") : Translation.tr("% CPU")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer0
            }
            StyledText { // The slowest hundredth of the session
                visible: root.hasFps
                anchors { right: parent.right; rightMargin: 16; baseline: figure.baseline }
                text: Translation.tr("low %1").arg(Math.round(root.perf.fpsLow ?? 0))
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            Item { // Edge to edge, the newest on the right. One sample: a level line
                id: plot
                anchors { fill: parent; margins: 1; topMargin: 46; bottomMargin: 1 }
                readonly property var samples: root.history.length === 1 ? [root.history[0], root.history[0]] : root.history
                readonly property real most: root.graphed === "fps" ? Math.max(1, ...samples) * 1.05 : 1
                readonly property var points: samples.map((v, i) => Qt.point(width * i / (samples.length - 1), 2 + (height - 4) * (1 - Math.max(0, Math.min(1, v / most)))))
                // The worst drop, when there's one worth the name: under three quarters of the usual
                readonly property int worst: {
                    if (root.graphed !== "fps" || samples.length < 5) return -1;
                    const lowest = Math.min(...samples);
                    return lowest < samples.reduce((a, b) => a + b, 0) / samples.length * 0.75 ? samples.lastIndexOf(lowest) : -1;
                }
                Shape {
                    anchors.fill: parent
                    visible: plot.points.length > 1
                    preferredRendererType: Shape.CurveRenderer // Smooth edges without multisampling or a layer
                    ShapePath {
                        strokeColor: "transparent"
                        fillGradient: LinearGradient {
                            y1: 0
                            y2: plot.height
                            GradientStop { position: 0; color: ColorUtils.transparentize(root.graphColour, 0.72) }
                            GradientStop { position: 1; color: ColorUtils.transparentize(root.graphColour, 1) }
                        }
                        PathPolyline { path: plot.points.length > 1 ? plot.points.concat([Qt.point(plot.width, plot.height), Qt.point(0, plot.height)]) : [] }
                    }
                    ShapePath {
                        strokeColor: root.graphColour
                        strokeWidth: 2
                        fillColor: "transparent"
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.FlatCap
                        PathPolyline { path: plot.points }
                    }
                }
                Rectangle {
                    visible: plot.worst >= 0
                    readonly property point at: plot.points[plot.worst] ?? Qt.point(0, 0)
                    x: Math.max(0, Math.min(plot.width - width, at.x - width / 2))
                    y: at.y - height / 2
                    width: 7
                    height: 7
                    radius: 3.5
                    color: Appearance.colors.colError
                    StyledText { // On its other side near the right end
                        readonly property bool before: parent.x > plot.width - 40
                        x: before ? -width - 5 : parent.width + 5
                        anchors.verticalCenter: parent.verticalCenter
                        text: plot.worst >= 0 ? Math.round(plot.samples[plot.worst]) : ""
                        font.pixelSize: 11
                        color: Appearance.colors.colError
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 3
            PerformanceTile {
                firstCol: true
                lastCol: !root.hasGpu
                label: Translation.tr("CPU")
                figure: root.percent(ResourceUsage.cpuUsage)
                heat: ResourceUsage.cpuTemp
                warning: heat >= 90
                tip: [root.detail(root.cpuStats), Translation.tr("%1 of %2 GB of memory").arg((ResourceUsage.memoryUsed / 1048576).toFixed(1)).arg((ResourceUsage.memoryTotal / 1048576).toFixed(0))].filter(t => t).join("\n")
            }
            PerformanceTile {
                visible: root.hasGpu
                lastCol: true
                label: Translation.tr("GPU")
                figure: root.gpuOff ? Translation.tr("Off") : root.percent(root.gpuUsage)
                heat: root.onIntegrated || root.gpuOff ? 0 : ResourceUsage.gpuTemp
                warning: heat >= 90
                tip: [root.detail(root.gpuStats), root.vramShown ? Translation.tr("%1 of %2 GB of its memory").arg(ResourceUsage.vramUsed.toFixed(1)).arg(ResourceUsage.vramTotal.toFixed(0)) : ""].filter(t => t).join("\n")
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
}
