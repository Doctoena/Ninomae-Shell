import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Reload result: a drawer that drops out of the middle of the bar with the gooey blob animation,
// the same pieces as onScreenDisplay/OnScreenDisplay.qml, in the shell's flat pieces.
// - Reloaded: one line, a disc and "Reloaded · the file you saved". The first good reload after a failure is tinted
//   and says what works now.
// - Failed: one red-tinted piece. The error is its title, the file and line under it, its disc in a ring that runs
//   out with the time left, and Open in editor / Copy error / Close as round buttons joined in its corner; the lines
//   round the broken one set in below (or the whole error when there's no line to point at). It stays while hovered.
Scope {
    id: root

    property bool open: false
    property bool copied: false // "Copied" on the copy button for a moment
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
            const first = Math.max(1, errorLine - 1);
            codeProcess.command = ["awk", `NR>=${first} && NR<=${errorLine + 1} { print NR "\\t" $0 }`, errorFullPath];
            codeProcess.running = true;
        }
    }

    function showFailure(error) {
        failed = true;
        copied = false;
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
                const lines = text.split("\n").filter(l => l !== "").map(l => {
                    const tab = l.indexOf("\t");
                    return { n: parseInt(l.slice(0, tab)), text: l.slice(tab + 1).replace(/\t/g, "    ") };
                });
                // Without the indent they share, so the code fits the narrow piece
                const indent = Math.min(...lines.filter(l => l.text.trim() !== "").map(l => l.text.search(/\S/)));
                root.codeLines = lines.map(l => ({ n: l.n, text: l.text.slice(Number.isFinite(indent) ? indent : 0) }));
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
        readonly property real bottomRadius: 30 // Round the 20 px corners inside it
        readonly property real hiddenExtra: 60
        readonly property real barBottom: Appearance.sizes.barHeight - (Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut : 0)
        readonly property real failureWidth: 420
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

                // ── Reloaded: one line ──
                Rectangle {
                    id: successContent
                    visible: !root.failed
                    x: drawer.padding
                    y: drawer.padding
                    implicitWidth: successText.implicitWidth + 62
                    implicitHeight: 40
                    width: implicitWidth
                    height: implicitHeight
                    radius: 20
                    color: root.fixed ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86) : Appearance.ink(0.045)
                    border { width: 1; color: root.fixed ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Appearance.ink(0.08) }
                    Rectangle { // The disc's glow
                        anchors { fill: successDisc; margins: -4 }
                        radius: width / 2
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                    }
                    Rectangle {
                        id: successDisc
                        x: 7
                        y: 7
                        width: 26
                        height: 26
                        radius: 13
                        color: Appearance.colors.colPrimary
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.fixed ? "task_alt" : "check"
                            iconSize: 15
                            fill: 1
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                    Row {
                        id: successText
                        x: 46
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        StyledText {
                            id: successTitle
                            text: root.fixed ? Translation.tr("Fixed") : Translation.tr("Reloaded")
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colInk
                        }
                        StyledText {
                            anchors.baseline: successTitle.baseline
                            visible: text !== ""
                            text: root.fixed ? Translation.tr("%1 works now").arg(root.fixedWhat) : root.savedFile
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: root.fixed ? ColorUtils.mix(Appearance.colors.colSubtextGlass, Appearance.colors.colPrimary, 0.4) : Appearance.colors.colSubtextGlass
                        }
                    }
                }

                // ── Reload failed: one red-tinted piece ──
                Rectangle {
                    id: failureContent
                    visible: root.failed
                    x: drawer.padding
                    y: drawer.padding
                    width: drawer.failureWidth
                    implicitHeight: failureHead.height + failureBody.height + 18
                    height: implicitHeight
                    radius: 20
                    color: ColorUtils.transparentize(Appearance.colors.colError, 0.9)
                    border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colError, 0.78) }

                    Item {
                        id: failureHead
                        x: 14
                        y: 12
                        width: parent.width - 26
                        height: Math.max(errorText.implicitHeight, 44)
                        Shape { // The time left round the disc (dimmer while hovered: paused)
                            x: 0
                            y: 4
                            width: 44
                            height: 44
                            opacity: drawer.hovered ? 0.5 : 1
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                            preferredRendererType: Shape.CurveRenderer // Smooth edges without multisampling or a layer
                            ShapePath {
                                strokeColor: ColorUtils.transparentize(Appearance.colors.colError, 0.82)
                                strokeWidth: 3
                                fillColor: "transparent"
                                PathAngleArc { centerX: 22; centerY: 22; radiusX: 20.5; radiusY: 20.5; startAngle: 0; sweepAngle: 360 }
                            }
                            ShapePath {
                                strokeColor: Appearance.colors.colError
                                strokeWidth: 3
                                fillColor: "transparent"
                                capStyle: ShapePath.RoundCap
                                PathAngleArc { centerX: 22; centerY: 22; radiusX: 20.5; radiusY: 20.5; startAngle: -90; sweepAngle: 360 * root.remaining }
                            }
                        }
                        Rectangle {
                            x: 6
                            y: 10
                            width: 32
                            height: 32
                            radius: 16
                            color: Appearance.colors.colError
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "error"
                                iconSize: 18
                                fill: 1
                                color: Appearance.colors.colOnError
                            }
                        }
                        Column {
                            id: errorText
                            anchors { left: parent.left; leftMargin: 54; right: cornerButtons.left; rightMargin: 10 }
                            spacing: 2
                            StyledText { // The error itself is the title
                                width: parent.width
                                text: root.errorMessage !== "" ? root.errorMessage : Translation.tr("Reload failed")
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                color: Appearance.colors.colInk
                            }
                            StyledText { // The file and line, its whole path when pointed at
                                width: parent.width
                                text: root.errorPath !== "" ? `${root.errorFile} · ${Translation.tr("line %1").arg(root.errorLine)}`
                                    : Translation.tr("Still running the last working config")
                                elide: Text.ElideMiddle
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: ColorUtils.mix(Appearance.colors.colSubtextGlass, Appearance.colors.colError, 0.5)
                                HoverHandler { id: fileHover }
                                StyledToolTip {
                                    extraVisibleCondition: fileHover.hovered && root.errorPath !== ""
                                    text: Translation.tr("%1 · still running the last working config").arg(root.errorPath)
                                }
                            }
                        }
                        Row { // Open, copy, close: round buttons joined in the corner, their names on tooltips
                            id: cornerButtons
                            anchors.right: parent.right
                            spacing: 2
                            Repeater {
                                model: [
                                    { key: "open", symbol: "code", tip: Translation.tr("Open in editor") },
                                    { key: "copy", symbol: root.copied ? "check" : "content_copy", tip: root.copied ? Translation.tr("Copied") : Translation.tr("Copy error") },
                                    { key: "close", symbol: "close", tip: Translation.tr("Close") }
                                ].filter(b => b.key !== "open" || root.errorPath !== "")
                                Rectangle {
                                    id: cornerButton
                                    required property var modelData
                                    required property int index
                                    readonly property bool lead: modelData.key === "open"
                                    readonly property real roundLeft: index === 0 ? 17 : 5
                                    readonly property real roundRight: modelData.key === "close" ? 17 : 5
                                    width: 34
                                    height: 34
                                    topLeftRadius: roundLeft
                                    bottomLeftRadius: roundLeft
                                    topRightRadius: roundRight
                                    bottomRightRadius: roundRight
                                    color: lead ? (buttonArea.containsMouse ? Qt.lighter(Appearance.colors.colPrimary, 1.1) : Appearance.colors.colPrimary)
                                        : Appearance.ink(buttonArea.containsMouse ? 0.12 : 0.07)
                                    border { width: lead ? 0 : 1; color: Appearance.ink(0.08) }
                                    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: cornerButton.modelData.symbol
                                        iconSize: 17
                                        fill: 1
                                        color: cornerButton.lead ? Appearance.colors.colOnPrimary : Appearance.colors.colInk
                                    }
                                    MouseArea {
                                        id: buttonArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const key = cornerButton.modelData.key;
                                            if (key === "open") {
                                                root.openInEditor();
                                            } else if (key === "copy") {
                                                Quickshell.clipboardText = root.errorString;
                                                root.copied = true;
                                                copiedReset.restart();
                                            } else {
                                                root.open = false;
                                            }
                                        }
                                    }
                                    StyledToolTip {
                                        extraVisibleCondition: buttonArea.containsMouse
                                        text: cornerButton.modelData.tip
                                    }
                                }
                            }
                            Timer { id: copiedReset; interval: 1500; onTriggered: root.copied = false }
                        }
                    }

                    Rectangle { // Set in below: the lines round the broken one, or the whole error
                        id: failureBody
                        x: 6
                        anchors { top: failureHead.bottom; topMargin: 10 }
                        width: parent.width - 12
                        height: (root.codeLines.length > 0 ? codeColumn.implicitHeight : rawError.implicitHeight) + 10
                        topLeftRadius: 6
                        topRightRadius: 6
                        bottomLeftRadius: 14
                        bottomRightRadius: 14
                        color: Appearance.recess(0.35)
                        border { width: 1; color: Appearance.ink(0.06) }
                        Column {
                            id: codeColumn
                            visible: root.codeLines.length > 0
                            y: 5
                            width: parent.width
                            Repeater {
                                model: root.codeLines
                                Item {
                                    id: codeLine
                                    required property var modelData
                                    readonly property bool broken: modelData.n === root.errorLine
                                    width: codeColumn.width
                                    height: 22
                                    Rectangle {
                                        anchors { fill: parent; leftMargin: 4; rightMargin: 4 }
                                        visible: codeLine.broken
                                        radius: 5
                                        color: ColorUtils.transparentize(Appearance.colors.colError, 0.8)
                                    }
                                    StyledText {
                                        x: 8
                                        width: 26
                                        anchors.verticalCenter: parent.verticalCenter
                                        horizontalAlignment: Text.AlignRight
                                        text: codeLine.modelData.n
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 11
                                        color: codeLine.broken ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                                    }
                                    StyledText {
                                        x: 44
                                        width: parent.width - x - 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: codeLine.modelData.text
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 11
                                        color: codeLine.broken ? Appearance.colors.colInk : ColorUtils.transparentize(Appearance.colors.colInk, 0.45)
                                    }
                                }
                            }
                        }
                        StyledText { // No line to point at: the whole error, as it came
                            id: rawError
                            visible: root.codeLines.length === 0
                            x: 12
                            y: 5
                            width: parent.width - 24
                            text: root.errorString
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere // Paths and type names have no spaces to break at
                            maximumLineCount: 8
                            elide: Text.ElideRight
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: ColorUtils.transparentize(Appearance.colors.colInk, 0.2)
                        }
                    }
                }
            }
        }
    }
}
