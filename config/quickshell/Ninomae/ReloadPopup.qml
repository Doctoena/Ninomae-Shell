import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Reload result: a drawer that drops out of the middle of the bar with the gooey blob animation,
// the same pieces as onScreenDisplay/OnScreenDisplay.qml.
// - Reloaded: a lit capsule naming the file you saved. The first good reload after a failure says it's fixed, brighter.
// - Failed (Q1): a well lit red whose title is the error, its icon in a ring that runs out with the time left, the file
//   and line a chip under it; the code around that line, and Open in editor / Copy error / Dismiss in a strip. It stays
//   while hovered.
Scope {
    id: root
    property bool open: false
    property bool failed: false
    property string errorString: ""
    property string savedFile: "" // The file whose save caused this reload, if it can be told
    property string fixedWhat: "" // What the failure before this good reload pointed at ("BarContent.qml line 42")
    readonly property bool fixed: !failed && fixedWhat !== ""

    // Where it broke: the last "caused by @path[line:col]: message" is the root cause
    property string errorPath: "" // Relative to the shell's folder
    property int errorLine: -1
    property int errorColumn: -1
    property string errorMessage: ""
    property var codeLines: [] // [{ n, text }] around errorLine

    readonly property string errorFile: errorPath.split("/").pop()
    readonly property string errorFullPath: errorPath === "" ? "" : FileUtils.trimFileProtocol(Quickshell.shellPath(errorPath))
    readonly property int lifetime: failed ? 10000 : (fixed ? 2800 : 1800)

    // Survives the reload, so the next good one knows the last one failed and where
    PersistentProperties {
        id: persist
        reloadableId: "reloadPopup"
        property string lastFailure: "" // "BarContent.qml line 42"
    }

    function parseError(error) {
        // "[-1:-1]" lines ("Type X unavailable") only pass the blame on, so the cause is the last one with a line
        const pattern = /@([^\s\[]+)\[(-?\d+):(-?\d+)\]:\s*(.+)/g;
        let cause = null;
        let last = null;
        for (let m; (m = pattern.exec(error)) !== null; last = m)
            if (parseInt(m[2]) > 0) cause = m;
        errorPath = cause ? cause[1] : "";
        errorLine = cause ? parseInt(cause[2]) : -1;
        errorColumn = cause ? parseInt(cause[3]) : -1;
        errorMessage = (cause ?? last)?.[4].trim() ?? "";
        codeLines = [];
        if (cause) {
            const first = Math.max(1, errorLine - 2);
            codeProcess.command = ["awk", `NR>=${first} && NR<=${errorLine + 1} { print NR "\\t" $0 }`, errorFullPath];
            codeProcess.running = true;
        }
    }

    function showFailure(error) {
        failed = true;
        errorString = (error ?? "").trim();
        parseError(errorString);
        persist.lastFailure = errorPath !== ""
            ? Translation.tr("%1 line %2").arg(errorFile).arg(errorLine)
            : Translation.tr("The config");
        open = true;
        countdown.restart();
    }

    function showSuccess() {
        failed = false;
        fixedWhat = persist.lastFailure;
        persist.lastFailure = "";
        open = true;
        countdown.restart();
    }

    function openInEditor() {
        if (errorFullPath === "") return;
        Quickshell.execDetached(["bash", "-c",
            'if command -v code >/dev/null; then code -g "$1:$2:$3"; else xdg-open "$1"; fi',
            "_", errorFullPath, String(Math.max(1, errorLine)), String(Math.max(1, errorColumn))]);
        open = false;
    }

    Connections {
        target: Quickshell
        function onReloadCompleted() { savedFileProcess.running = true; } // Shown once it's known what was saved
        function onReloadFailed(error: string) { root.showFailure(error); }
    }

    Process { // The code around the broken line
        id: codeProcess
        stdout: StdioCollector {
            onStreamFinished: {
                root.codeLines = text.split("\n").filter(l => l !== "").map(l => {
                    const tab = l.indexOf("\t");
                    return { n: parseInt(l.slice(0, tab)), text: l.slice(tab + 1).replace(/\t/g, "    ") };
                });
            }
        }
    }

    Process { // The QML file saved in the last few seconds, which is what reloaded the shell
        id: savedFileProcess
        command: ["bash", "-c", 'find "$1" -name "*.qml" -mmin -1 -printf "%T@ %f\\n" 2>/dev/null | sort -n | tail -1 | cut -d" " -f2-',
            "_", FileUtils.trimFileProtocol(Quickshell.shellPath(""))]
        stdout: StdioCollector {
            onStreamFinished: root.savedFile = text.trim()
        }
        onExited: root.showSuccess()
    }

    // 1 → 0 over the lifetime; paused while the pointer is on the drawer
    property real remaining: 1
    NumberAnimation {
        id: countdown
        target: root; property: "remaining"
        from: 1; to: 0
        duration: root.lifetime
        paused: running && drawer.hovered
        onFinished: root.open = false
    }

    PanelWindow {
        id: drawer
        readonly property real sideMargin: 40 // Room for the gooey joins beside the drawer
        readonly property real padding: 10
        readonly property real bottomRadius: 34 // Round the 24 px corners inside it
        readonly property real hiddenExtra: 60
        readonly property real barBottom: Appearance.sizes.barHeight - (Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut : 0)
        readonly property real failureWidth: 508
        readonly property real panelWidth: (root.failed ? failureWidth : successContent.implicitWidth) + padding * 2
        readonly property real fullHeight: (root.failed ? failureContent.implicitHeight : successContent.implicitHeight) + padding * 2
        readonly property bool hovered: hoverArea.containsMouse || contentHover.hovered // Its buttons take the hover from the area under them

        readonly property bool ready: readiness.ready // Slide only once the window is on screen

        // 0 = out, 1 = tucked under the bar
        property real offsetScale: (root.open && ready) ? 0 : 1
        Behavior on offsetScale {
            NumberAnimation {
                duration: root.open ? Appearance.animationCurves.drawerOpenDuration : Appearance.animationCurves.drawerCloseDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.open ? Appearance.animationCurves.drawerOpen : Appearance.animationCurves.drawerClose
            }
        }
        readonly property real drawerTop: -(fullHeight + hiddenExtra) * offsetScale
        readonly property real drawerY: Math.min(0, drawerTop)
        readonly property real drawerHeight: fullHeight + Math.max(0, drawerTop) // Overshoot stretches
        readonly property real visibleHeight: Math.max(0, drawerY + drawerHeight)

        visible: root.open || offsetScale < 1 // Stay mapped while retracting
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
        color: "transparent"
        WlrLayershell.namespace: "quickshell:reloadPopup"
        WlrLayershell.layer: WlrLayer.Overlay
        anchors.top: !GlobalStates.barAtBottom // Horizontally centred
        anchors.bottom: GlobalStates.barAtBottom
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        margins.bottom: GlobalStates.barAtBottom ? barBottom : 0 // Or right above it, along the bottom
        margins.top: GlobalStates.barAtBottom ? 0 : barBottom // Directly below the bar
        implicitWidth: panelWidth + sideMargin * 2
        implicitHeight: Math.ceil(fullHeight * 1.12) // Headroom for the overshoot stretch
        mask: Region { item: maskArea }

        Item {
            id: maskArea
            x: drawer.sideMargin
            y: GlobalStates.barAtBottom ? drawer.height - height : 0
            width: drawer.panelWidth
            height: drawer.visibleHeight
            MouseArea { // Hover pauses the countdown; a click anywhere else on the drawer dismisses it
                id: hoverArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.open = false
            }
        }

        Item {
            id: stage
            anchors.fill: parent
            clip: true
            transform: BarSideFlip { size: stage.height } // Bar along the bottom: rises from it

            DrawerReadiness {
                id: readiness
                active: drawer.visible
            }
            DrawerBackground { // Shared with the other drawers
                id: background
                anchors.fill: parent
                active: drawer.visible
                drawerX: drawer.sideMargin
                drawerY: drawer.drawerY
                drawerWidth: drawer.panelWidth
                drawerHeight: drawer.drawerHeight
                drawerRadius: Math.min(drawer.bottomRadius, drawer.visibleHeight / 2)
                fallbackRadius: drawer.bottomRadius
            }

            Item {
                id: contentFrame
                x: drawer.sideMargin
                y: drawer.drawerY
                width: drawer.panelWidth
                height: drawer.fullHeight
                opacity: 1 - drawer.offsetScale
                transform: [
                    BarSideFlip { size: drawer.fullHeight }, // Upright in a flipped stage
                    Matrix4x4 { matrix: background.deformMatrix } // Wobble with the blob
                ]

                HoverHandler { id: contentHover }

                // ── Reloaded ──
                Item {
                    id: successContent
                    visible: !root.failed
                    x: drawer.padding
                    y: drawer.padding
                    implicitWidth: successText.implicitWidth + 76
                    implicitHeight: 48
                    width: implicitWidth
                    height: implicitHeight
                    LitCapsule {
                        anchors.fill: parent
                        strength: root.fixed ? 2.2 : 1
                    }
                    Halo { // Only for "fixed": the moment worth noticing
                        visible: root.fixed
                        colour: Appearance.colors.colPrimary
                        strength: 0.4
                        reach: 24
                        centreX: 24
                        centreY: 24
                    }
                    Rectangle {
                        x: 6
                        y: 6
                        width: 36
                        height: 36
                        radius: 18
                        color: Appearance.colors.colPrimary
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.fixed ? "task_alt" : "check"
                            iconSize: 20
                            fill: 1
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                    ColumnLayout {
                        id: successText
                        x: 54
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0
                        StyledText {
                            text: root.fixed ? Translation.tr("Fixed, shell reloaded") : Translation.tr("Shell reloaded")
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colInk
                        }
                        StyledText {
                            visible: text !== ""
                            text: root.fixed ? Translation.tr("%1 works now").arg(root.fixedWhat) : root.savedFile
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.2)
                        }
                    }
                }

                // ── Reload failed ──
                ColumnLayout {
                    id: failureContent
                    visible: root.failed
                    x: drawer.padding
                    y: drawer.padding
                    width: drawer.failureWidth
                    spacing: 8

                    GlassWell { // What broke and where
                        Layout.fillWidth: true
                        implicitHeight: Math.max(errorText.implicitHeight + 36, 96)
                        radius: 24
                        LitCapsule {
                            anchors.fill: parent
                            radius: parent.radius
                            colour: Appearance.colors.colError
                            strength: 0.9
                        }
                        Halo {
                            colour: Appearance.colors.colError
                            strength: 0.3
                            reach: 46
                            centreX: 48
                            centreY: 48
                        }
                        Shape { // The time left (paused while hovered)
                            x: 15
                            y: 15
                            width: 66
                            height: 66
                            opacity: drawer.hovered ? 0.5 : 1
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                            preferredRendererType: Shape.CurveRenderer // Smooth edges without multisampling or a layer
                            ShapePath {
                                strokeColor: Appearance.ink(0.1)
                                strokeWidth: 3
                                fillColor: "transparent"
                                PathAngleArc { centerX: 33; centerY: 33; radiusX: 31; radiusY: 31; startAngle: 0; sweepAngle: 360 }
                            }
                            ShapePath {
                                strokeColor: ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, 0.4)
                                strokeWidth: 3
                                fillColor: "transparent"
                                capStyle: ShapePath.RoundCap
                                PathAngleArc { centerX: 33; centerY: 33; radiusX: 31; radiusY: 31; startAngle: -90; sweepAngle: 360 * root.remaining }
                            }
                        }
                        Rectangle {
                            x: 22
                            y: 22
                            width: 52
                            height: 52
                            radius: 26
                            color: Appearance.colors.colError
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "error"
                                iconSize: 28
                                fill: 1
                                color: Appearance.colors.colOnError
                            }
                        }
                        ColumnLayout {
                            id: errorText
                            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 98; rightMargin: 18; topMargin: 18 }
                            spacing: 4
                            StyledText {
                                Layout.fillWidth: true
                                text: root.errorMessage !== "" ? Translation.tr("Reload failed · still running the last working config") : Translation.tr("Still running the last working config")
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: ColorUtils.mix(Appearance.colors.colSubtext, Appearance.colors.colError, 0.65)
                            }
                            StyledText { // The error itself is the title
                                Layout.fillWidth: true
                                text: root.errorMessage !== "" ? root.errorMessage : Translation.tr("Reload failed")
                                wrapMode: Text.Wrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                                font.family: Appearance.font.family.title
                                font.weight: Font.Bold
                                font.pixelSize: Appearance.font.pixelSize.large
                                color: Appearance.colors.colInk
                            }
                            Rectangle { // The file and line, its whole path when pointed at
                                Layout.topMargin: 2
                                visible: root.errorPath !== ""
                                implicitWidth: Math.min(fileRow.implicitWidth + 22, errorText.width)
                                implicitHeight: 26
                                radius: 13
                                color: Appearance.recess(0.3)
                                border { width: 1; color: Appearance.ink(0.12) }
                                RowLayout {
                                    id: fileRow
                                    anchors { fill: parent; leftMargin: 11; rightMargin: 11 }
                                    spacing: 6
                                    MaterialSymbol {
                                        text: "description"
                                        iconSize: 14
                                        fill: 1
                                        color: ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, 0.4)
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: `${root.errorFile}  ·  ${Translation.tr("line %1").arg(root.errorLine)}`
                                        elide: Text.ElideMiddle
                                        font.pixelSize: 11
                                        color: Appearance.colors.colInk
                                    }
                                }
                                HoverHandler { id: fileHover }
                                StyledToolTip {
                                    extraVisibleCondition: fileHover.hovered
                                    text: root.errorPath
                                }
                            }
                        }
                    }

                    GlassWell { // The code around it, the broken line lit
                        Layout.fillWidth: true
                        visible: root.codeLines.length > 0
                        implicitHeight: codeColumn.implicitHeight + 20
                        radius: 20
                        Column {
                            id: codeColumn
                            y: 10
                            width: parent.width
                            Repeater {
                                model: root.codeLines
                                Item {
                                    id: codeLine
                                    required property var modelData
                                    readonly property bool broken: modelData.n === root.errorLine
                                    width: codeColumn.width
                                    height: 24
                                    LitCapsule {
                                        anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                                        visible: codeLine.broken
                                        colour: Appearance.colors.colError
                                        strength: 1.6
                                    }
                                    StyledText {
                                        x: 14
                                        width: 28
                                        anchors.verticalCenter: parent.verticalCenter
                                        horizontalAlignment: Text.AlignRight
                                        text: codeLine.modelData.n
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: codeLine.broken ? ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, 0.4) : Appearance.colors.colSubtext
                                    }
                                    StyledText {
                                        x: 54
                                        width: parent.width - x - 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: codeLine.modelData.text
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: codeLine.broken ? Appearance.colors.colInk : ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.4)
                                    }
                                }
                            }
                        }
                    }

                    GlassWell { // No file to point at: the whole error, as it came
                        Layout.fillWidth: true
                        visible: root.codeLines.length === 0 && root.errorString !== ""
                        implicitHeight: rawError.implicitHeight + 24
                        radius: 20
                        StyledText {
                            id: rawError
                            x: 16
                            y: 12
                            width: parent.width - 32
                            text: root.errorString
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere // Paths and type names have no spaces to break at
                            maximumLineCount: 10
                            elide: Text.ElideRight
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colOnLayer3
                        }
                    }

                    GlassStrip {
                        Layout.fillWidth: true
                        DiscButton {
                            Layout.fillWidth: true
                            visible: root.errorPath !== ""
                            symbol: "code"
                            label: Translation.tr("Open in editor")
                            onClicked: root.openInEditor()
                        }
                        StripAction {
                            id: copyButton
                            property bool copied: false
                            implicitHeight: 44
                            implicitWidth: 120
                            Layout.fillWidth: root.errorPath === ""
                            first: root.errorPath === ""
                            lit: first
                            label: copied ? Translation.tr("Copied") : Translation.tr("Copy error")
                            onClicked: {
                                Quickshell.clipboardText = root.errorString;
                                copied = true;
                                copiedReset.restart();
                            }
                            Timer { id: copiedReset; interval: 1500; onTriggered: copyButton.copied = false }
                        }
                        StripAction {
                            implicitHeight: 44
                            implicitWidth: 100
                            last: true
                            label: Translation.tr("Dismiss")
                            onClicked: root.open = false
                        }
                    }
                }
            }
        }
    }
}
