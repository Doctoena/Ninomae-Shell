pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.regionSelector
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

/**
 * Picking what the recorder films, on the live screen (nothing's frozen: what moves keeps moving). A window: the one
 * under the pointer lit in the accent, a click records it. An area: drag a box (the screenshot tool's, AdjustBox), fit
 * it with its handles, then Record or Enter. The last box on this screen comes back ready. Esc or Cancel goes back
 * to nothing. This window is gone before the count ends, so it's never in the video.
 */
PanelWindow {
    id: root
    required property RecorderService recorder
    readonly property string mode: root.recorder.picking // "window" or "area"
    readonly property var hyprMonitor: HyprlandData.monitors.find(m => m.name === root.screen?.name) ?? null
    readonly property real offsetX: hyprMonitor?.x ?? 0
    readonly property real offsetY: hyprMonitor?.y ?? 0
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell:recorderPick"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    readonly property color dim: Qt.rgba(0, 0, 0, 0.35)

    // ── A window ──
    // This screen's windows on its workspace, the ones on top first: floating, then the last used
    readonly property var windows: mode !== "window" ? [] : HyprlandData.windowList
        .filter(w => w.mapped && !w.hidden && w.workspace?.id === root.hyprMonitor?.activeWorkspace?.id)
        .sort((a, b) => (b.floating - a.floating) || (a.focusHistoryID - b.focusHistoryID))
    property var hovered: null
    function windowAt(x, y) {
        return windows.find(w => x >= w.at[0] - offsetX && x < w.at[0] - offsetX + w.size[0]
            && y >= w.at[1] - offsetY && y < w.at[1] - offsetY + w.size[1]) ?? null;
    }

    // ── An area ──
    property rect box: ScreenRecorder.lastAreas[root.screen?.name] ?? Qt.rect(0, 0, 0, 0)
    property bool drawing: false
    property real fromX
    property real fromY
    readonly property bool drawn: box.width >= 8 && box.height >= 8
    // The recorder films 128 px at the least each way: a smaller box grows to that, so it's what you see that's filmed
    function grown(b) {
        const w = Math.max(128, b.width), h = Math.max(128, b.height);
        return Qt.rect(Math.max(0, Math.min(b.x, width - w)), Math.max(0, Math.min(b.y, height - h)), w, h);
    }
    function record() {
        if (mode === "area" && drawn) root.recorder.pickedArea(root.screen.name, grown(box));
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) root.recorder.cancelPick();
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.record();
            else return;
            event.accepted = true;
        }

        // A window: the screen dimmed, the one under the pointer clear with an accent rim
        Item {
            anchors.fill: parent
            visible: root.mode === "window"
            Rectangle { // The dim round it: a border as wide as the screen, its hole the window
                readonly property var w: root.hovered
                readonly property real hx: w ? w.at[0] - root.offsetX : 0
                readonly property real hy: w ? w.at[1] - root.offsetY : 0
                x: hx - border.width
                y: hy - border.width
                width: (w ? w.size[0] : 0) + border.width * 2
                height: (w ? w.size[1] : 0) + border.width * 2
                color: "transparent"
                border { width: Math.max(root.width, root.height) * 2; color: root.dim }
            }
            Rectangle {
                visible: !!root.hovered
                x: (root.hovered?.at[0] ?? 0) - root.offsetX
                y: (root.hovered?.at[1] ?? 0) - root.offsetY
                width: root.hovered?.size[0] ?? 0
                height: root.hovered?.size[1] ?? 0
                radius: Appearance.rounding.windowRounding
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.9)
                border { width: 3; color: Appearance.colors.colPrimary }
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root.hovered ? Qt.PointingHandCursor : Qt.ArrowCursor
                onPositionChanged: mouse => root.hovered = root.windowAt(mouse.x, mouse.y)
                onClicked: mouse => {
                    const w = root.windowAt(mouse.x, mouse.y);
                    if (w) root.recorder.pickedWindow(w.address);
                }
            }
        }

        // An area: drag anywhere for a new box; the box itself and its handles fit it
        MouseArea {
            anchors.fill: parent
            visible: root.mode === "area"
            cursorShape: Qt.CrossCursor
            onPressed: mouse => {
                root.drawing = true;
                root.fromX = mouse.x;
                root.fromY = mouse.y;
                root.box = Qt.rect(mouse.x, mouse.y, 0, 0);
            }
            onPositionChanged: mouse => {
                if (!root.drawing) return;
                const x = Math.max(0, Math.min(mouse.x, root.width)), y = Math.max(0, Math.min(mouse.y, root.height));
                root.box = Qt.rect(Math.min(root.fromX, x), Math.min(root.fromY, y), Math.abs(x - root.fromX), Math.abs(y - root.fromY));
            }
            onReleased: {
                root.drawing = false;
                if (root.drawn) root.box = root.grown(root.box);
            }
        }
        AdjustBox {
            anchors.fill: parent
            visible: root.mode === "area"
            boxX: root.box.x
            boxY: root.box.y
            boxWidth: root.box.width
            boxHeight: root.box.height
            overlayColor: root.dim
            pixelRatio: root.hyprMonitor?.scale ?? 1
            editable: root.drawn && !root.drawing
            onChanged: (x, y, w, h) => root.box = Qt.rect(x, y, w, h)
        }

        // At the foot: what to do, Cancel, and for an area Record
        Rectangle {
            id: foot
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 28 }
            width: footRow.implicitWidth + 16
            height: 58
            radius: 29
            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.04)
            border { width: 1; color: Appearance.colors.colGlassFieldRim }
            visible: !root.drawing
            RowLayout {
                id: footRow
                anchors.centerIn: parent
                spacing: 8
                StyledText {
                    Layout.leftMargin: 12
                    Layout.rightMargin: 4
                    text: root.mode === "window" ? Translation.tr("Click the window to record")
                        : root.drawn ? Translation.tr("Fit the box, then Record") : Translation.tr("Drag a box to record")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer0
                }
                RippleButton {
                    implicitHeight: 42
                    implicitWidth: cancelText.implicitWidth + 32
                    buttonRadius: 21
                    colBackground: Appearance.ink(0.07)
                    colBackgroundHover: Appearance.ink(0.12)
                    onClicked: root.recorder.cancelPick()
                    contentItem: StyledText {
                        id: cancelText
                        anchors.centerIn: parent
                        text: Translation.tr("Cancel")
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                }
                RippleButton {
                    visible: root.mode === "area"
                    enabled: root.drawn
                    opacity: enabled ? 1 : 0.5
                    implicitHeight: 42
                    implicitWidth: recordText.implicitWidth + 64
                    buttonRadius: 21
                    colBackground: "transparent"
                    colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colError, 0.85)
                    onClicked: root.record()
                    contentItem: Item {
                        LitCapsule { anchors.fill: parent; colour: Appearance.colors.colError; strength: 2 }
                        Rectangle {
                            id: dot
                            x: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30
                            height: 30
                            radius: 15
                            color: Appearance.colors.colError
                            Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: Appearance.colors.colOnError }
                        }
                        StyledText {
                            id: recordText
                            anchors { left: dot.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: Translation.tr("Record")
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                    }
                }
            }
        }
    }
}
