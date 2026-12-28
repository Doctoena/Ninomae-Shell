import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell.Services.UPower

// What stays on the game when the in-game overlay closes: the figures picked for that game (options.items), in one of
// four looks (options.look):
//  - line: a row hung from the top or bottom edge
//  - card: the frame rate big, with its last minutes, the rest under it
//  - side: a slim column on the left or right edge
//  - quiet: only the frame rate, with nothing behind it, and what's wrong in red once something is
// options.seeThrough (0 to 1) is how much of the game comes through the background, options.size (0.5 to 1) how big it
// is. GameOverlay puts it on the game, where clicks go through it, and PinSetup shows it while it's being set up. Its
// own size has the edge's curves in it
Item {
    id: root
    required property var overlay // GameOverlay
    property var options: ({})
    property string place: "t" // Where it is: t, b, l, r, or a corner (tl, tr, bl, br)
    readonly property string look: options.look ?? "line"
    readonly property real solidity: 1 - (options.seeThrough ?? 0.3)
    readonly property real size: Math.max(0.5, Math.min(1, options.size ?? 1))
    readonly property int textRender: size < 1 ? Text.CurveRendering : Text.NativeRendering // Sharp when it's scaled
    readonly property var perf: overlay.perf
    readonly property var controller: UPower.devices.values.filter(d => d.type === UPowerDeviceType.GamingInput && d.ready)
        .sort((a, b) => a.percentage - b.percentage)[0] ?? null // The emptiest, of several
    readonly property bool controllerCharging: controller !== null && [UPowerDeviceState.Charging, UPowerDeviceState.FullyCharged].includes(controller.state)
    readonly property bool gpuReads: ResourceUsage.gpuDetected && !overlay.onIntegrated && !ResourceUsage.gpuAsleep
    // The ones there's something to say about now, in their own order
    readonly property var shown: ["fps", "cpu", "gpu", "memory", "controller", "battery", "clock", "played", "music", "recording"]
        .filter(k => (options.items ?? []).includes(k) && has(k))
    readonly property var wrongs: shown.filter(k => wrong(k))
    readonly property bool hasFps: shown.includes("fps")

    function has(key) {
        return key === "fps" ? (perf.fps ?? -1) > 0
            : key === "gpu" ? gpuReads || (overlay.onIntegrated && (perf.busy ?? -1) >= 0)
            : key === "controller" ? controller !== null
            : key === "battery" ? Battery.available
            : key === "played" ? GameClips.gameStarted > 0
            : key === "music" ? (MprisController.activePlayer?.isPlaying ?? false) && !!MprisController.activePlayer.trackTitle
            : key === "recording" ? ScreenRecorder.state === "recording" : true;
    }
    function label(key) { return ({ fps: Translation.tr("FPS"), cpu: Translation.tr("CPU"), gpu: Translation.tr("GPU"), memory: Translation.tr("RAM") })[key] ?? ""; }
    function symbol(key) {
        return ({ controller: "sports_esports", battery: Battery.isCharging ? "battery_charging_full" : "battery_full", played: "timer",
            music: "music_note", recording: "fiber_manual_record" })[key] ?? "";
    }
    function value(key) {
        switch (key) {
        case "fps": return String(Math.round(perf.fps ?? 0));
        case "cpu": return ResourceUsage.cpuTemp > 0 ? `${Math.round(ResourceUsage.cpuTemp)}°` : `${Math.round(ResourceUsage.cpuUsage * 100)}%`;
        case "gpu": return gpuReads && ResourceUsage.gpuTemp > 0 ? `${Math.round(ResourceUsage.gpuTemp)}°`
            : `${Math.round((overlay.onIntegrated ? perf.busy ?? 0 : ResourceUsage.gpuUsage) * 100)}%`;
        case "memory": return Translation.tr("%1 GB").arg((ResourceUsage.memoryUsed / 1048576).toFixed(1));
        case "controller": return `${Math.round((controller?.percentage ?? 0) * 100)}%`;
        case "battery": return `${Battery.percent}%`;
        case "clock": return DateTime.time;
        case "played": {
            const minutes = DateTime.time !== "" ? Math.max(0, Math.floor((Date.now() - GameClips.gameStarted) / 60000)) : 0; // Again each minute
            return `${Math.floor(minutes / 60)}:${String(minutes % 60).padStart(2, "0")}`;
        }
        case "music": return MprisController.activePlayer?.trackTitle ?? "";
        case "recording": return ScreenRecorder.service?.clock(ScreenRecorder.service.seconds) ?? "";
        }
        return "";
    }
    function room(key) { // The widest its figure usually gets: it keeps that much room, so the pin holds still as they change
        return key === "fps" ? "000" : key === "memory" ? Translation.tr("%1 GB").arg("00.0")
            : key === "cpu" ? (ResourceUsage.cpuTemp > 0 ? "00°" : "100%") : key === "gpu" ? (gpuReads && ResourceUsage.gpuTemp > 0 ? "00°" : "100%") : "";
    }
    function wrong(key) { // Far under this session's frame rate for a while, too hot, nearly full or nearly empty
        return key === "fps" ? perf.fpsDown ?? false
            : key === "cpu" ? ResourceUsage.cpuTemp >= 90
            : key === "gpu" ? gpuReads && ResourceUsage.gpuTemp >= 90
            : key === "memory" ? ResourceUsage.memoryUsed > ResourceUsage.memoryTotal * 0.95
            : key === "controller" ? !controllerCharging && (controller?.percentage ?? 1) <= 0.15
            : key === "battery" ? Battery.isLowAndUnplugged : false;
    }
    // Rounded down, so scaled it still meets a right or bottom edge
    implicitWidth: Math.floor((body.item?.implicitWidth ?? 0) * size)
    implicitHeight: Math.floor((body.item?.implicitHeight ?? 0) * size)
    Loader {
        id: body
        scale: root.size
        transformOrigin: Item.TopLeft
        sourceComponent: root.look === "quiet" ? quiet : root.shown.length === 0 ? null
            : root.look === "card" ? card : root.look === "side" ? side : line
    }

    // One figure: its name or icon beside it, or over it (stacked). Red when it's wrong, the frame rate solid
    component Figure: OverlayPiece {
        id: figure
        required property string key
        property bool stacked: false
        readonly property bool bad: root.wrong(key)
        cap: 16
        solid: bad || key === "fps"
        tone: bad || key === "recording" ? Appearance.colors.colError : Appearance.colors.colPrimary
        implicitWidth: grid.implicitWidth + (stacked ? 12 : 24)
        implicitHeight: stacked ? 48 : 34
        Grid {
            id: grid
            anchors.centerIn: parent
            columns: figure.stacked ? 1 : 2
            columnSpacing: 7
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter
            StyledText {
                renderType: root.textRender
                visible: text !== ""
                text: root.label(figure.key)
                font.pixelSize: figure.stacked ? 11 : Appearance.font.pixelSize.smaller
                color: figure.solid ? figure.ink : Appearance.colors.colOnLayer0
            }
            MaterialSymbol {
                visible: text !== ""
                text: root.symbol(figure.key)
                iconSize: 17
                fill: 1
                color: figure.solid ? figure.ink : figure.tone
            }
            StyledText {
                renderType: root.textRender
                width: Math.min(Math.max(implicitWidth, keeps.implicitWidth), figure.stacked ? 60 : 170) // A song's name
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font.features: { "tnum": 1 }
                text: root.value(figure.key)
                textFormat: Text.PlainText
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: figure.solid ? figure.ink : Appearance.colors.colInk
                StyledText { // Its room, measured
                    id: keeps
                    visible: false
                    text: root.room(figure.key)
                    font: parent.font
                }
            }
        }
    }

    Component {
        id: line
        Item {
            implicitWidth: panel.implicitWidth + panel.flare * 2
            implicitHeight: panel.implicitHeight
            EdgePanel {
                id: panel
                x: flare
                edge: root.place.startsWith("b") ? Qt.BottomEdge : Qt.TopEdge
                out: true
                pad: 7
                round: 23
                solidity: root.solidity
                Row {
                    spacing: 3
                    Repeater {
                        model: root.shown
                        Figure {
                            required property string modelData
                            required property int index
                            key: modelData
                            firstRow: true
                            lastRow: true
                            firstCol: index === 0
                            lastCol: index === root.shown.length - 1
                        }
                    }
                }
            }
        }
    }
    Component {
        id: side
        Item {
            implicitWidth: panel.implicitWidth
            implicitHeight: panel.implicitHeight + panel.flare * 2
            EdgePanel {
                id: panel
                y: flare
                edge: root.place.endsWith("l") ? Qt.LeftEdge : Qt.RightEdge
                out: true
                pad: 7
                round: 23
                solidity: root.solidity
                ColumnLayout {
                    spacing: 3
                    Repeater {
                        model: root.shown
                        Figure {
                            required property string modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.minimumWidth: 62
                            key: modelData
                            stacked: true
                            firstCol: true
                            lastCol: true
                            firstRow: index === 0
                            lastRow: index === root.shown.length - 1
                        }
                    }
                }
            }
        }
    }
    Component {
        id: card
        Rectangle {
            id: slab
            readonly property var rest: root.shown.filter(k => k !== "fps")
            implicitWidth: 260
            implicitHeight: stack.implicitHeight + 20
            radius: 26
            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 1 - root.solidity)
            border { width: 1; color: Appearance.ink(0.1) }
            ColumnLayout {
                id: stack
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                spacing: 8
                Item {
                    Layout.fillWidth: true
                    visible: root.hasFps
                    implicitHeight: 52
                    StyledText {
                        renderType: root.textRender
                        id: big
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.value("fps")
                        font.family: Appearance.font.family.expressive
                        font.pixelSize: 44
                        font.weight: Font.DemiBold
                        color: root.wrong("fps") ? Appearance.colors.colError : Appearance.colors.colPrimary
                    }
                    StyledText {
                        renderType: root.textRender
                        anchors { left: big.right; leftMargin: 6; baseline: big.baseline }
                        text: root.label("fps")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer0
                    }
                    Shape { // Its last two minutes or so, from none to its highest
                        id: spark
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        width: 92
                        height: 34
                        preferredRendererType: Shape.CurveRenderer
                        readonly property var samples: root.overlay.fpsHistory.slice(-40)
                        readonly property real highest: Math.max(1, ...samples)
                        ShapePath {
                            strokeColor: Appearance.colors.colPrimary
                            strokeWidth: 2
                            fillColor: "transparent"
                            joinStyle: ShapePath.RoundJoin
                            PathPolyline {
                                path: spark.samples.length < 2 ? [] : spark.samples.map((v, i) =>
                                    Qt.point(spark.width * i / (spark.samples.length - 1), 1 + (spark.height - 2) * (1 - v / spark.highest)))
                            }
                        }
                    }
                }
                GridLayout {
                    Layout.fillWidth: true
                    visible: slab.rest.length > 0
                    columns: 2
                    rowSpacing: 3
                    columnSpacing: 3
                    Repeater {
                        model: slab.rest
                        Figure {
                            required property string modelData
                            required property int index
                            readonly property bool alone: index === slab.rest.length - 1 && index % 2 === 0
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.columnSpan: alone ? 2 : 1
                            key: modelData
                            firstRow: index < 2
                            lastRow: index >= slab.rest.length - (slab.rest.length % 2 === 0 ? 2 : 1)
                            firstCol: index % 2 === 0
                            lastCol: index % 2 === 1 || alone
                        }
                    }
                }
            }
        }
    }
    Component {
        id: quiet
        Column {
            spacing: 8
            StyledText {
                renderType: root.textRender
                visible: root.hasFps && !root.wrong("fps")
                anchors { right: root.place.endsWith("r") ? parent.right : undefined; horizontalCenter: root.place.length === 1 && !"lr".includes(root.place) ? parent.horizontalCenter : undefined }
                text: root.value("fps")
                font.family: Appearance.font.family.expressive
                font.pixelSize: 26
                font.weight: Font.DemiBold
                color: "white"
                style: Text.Outline
                styleColor: Qt.rgba(0, 0, 0, 0.45)
            }
            Row {
                visible: root.wrongs.length > 0
                spacing: 3
                Repeater {
                    model: root.wrongs
                    Figure {
                        required property string modelData
                        required property int index
                        key: modelData
                        firstRow: true
                        lastRow: true
                        firstCol: index === 0
                        lastCol: index === root.wrongs.length - 1
                    }
                }
            }
        }
    }
}
