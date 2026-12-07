import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.models
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland

/**
 * The bar's workspaces (W2e), on a glass segment (BarContent), with a dot for each workspace. Workspaces with windows
 * share a faintly lit round block with an accent rim (neighbours join up), and the current one sits on a lit pill (an
 * accent tint and rim, as the clock's segment) that stretches toward the next one as it moves, with a soft accent glow
 * round it (no top light: on so small a pill it reads as a stray line); at either end it's concentric with the
 * segment's round end. Click to go there, scroll to step through them, mouse back for the special workspace.
 */
Item {
    id: root
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.QsWindow.window?.screen)
    readonly property int shown: Config.options.bar.workspaces.shown
    readonly property int activeId: monitor?.activeWorkspace?.id ?? 1
    readonly property int firstId: Math.floor((activeId - 1) / shown) * shown + 1 // Groups of `shown`
    readonly property var occupiedIds: Hyprland.workspaces.values.filter(ws => ws.toplevels.values.length > 0).map(ws => ws.id)
    readonly property int cellSize: 24
    readonly property int padding: 3 // Round the cells, so the first and last sit concentric in the segment's round ends
    readonly property int inset: 2 // The current one's pill inside its cell
    readonly property int cellRadius: cellSize / 2 // Round
    // Has windows, by its own window list (Hyprland lists an empty workspace while you're on it, and going by focus
    // instead blinked the blocks while switching)
    function occupied(id) {
        return root.occupiedIds.includes(id);
    }
    // The runs of neighbouring workspaces with windows, as cell indexes: their blocks' rims go round each run
    readonly property var runs: {
        const r = [];
        for (let i = 0; i < root.shown; i++) {
            if (!root.occupied(root.firstId + i)) continue;
            if (r.length && r[r.length - 1].end === i - 1) r[r.length - 1].end = i;
            else r.push({ start: i, end: i });
        }
        return r;
    }
    readonly property bool dark: Appearance.m3colors.darkmode // A light theme's accent is far stronger: lighter tints
    implicitWidth: cellSize * shown + padding * 2
    implicitHeight: Appearance.sizes.barHeight

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (event.angleDelta.y < 0) Hyprland.dispatch(`hl.dsp.focus({ workspace = "r+1" })`);
            else if (event.angleDelta.y > 0) Hyprland.dispatch(`hl.dsp.focus({ workspace = "r-1" })`);
        }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton
        onPressed: Hyprland.dispatch(`hl.dsp.workspace.toggle_special()`)
    }
    Row { // Blocks behind the workspaces with windows; neighbours join into one
        anchors.centerIn: parent
        Repeater {
            model: root.shown
            Rectangle {
                required property int index
                readonly property int workspaceId: root.firstId + index
                property real radiusPrev: root.occupied(workspaceId - 1) && index > 0 ? 0 : root.cellRadius
                property real radiusNext: root.occupied(workspaceId + 1) && index < root.shown - 1 ? 0 : root.cellRadius
                width: root.cellSize
                height: root.cellSize
                topLeftRadius: radiusPrev
                bottomLeftRadius: radiusPrev
                topRightRadius: radiusNext
                bottomRightRadius: radiusNext
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, root.dark ? 0.8 : 0.88)
                opacity: root.occupied(workspaceId) ? 1 : 0
                Behavior on opacity { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
                Behavior on radiusPrev { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
                Behavior on radiusNext { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
            }
        }
    }
    Repeater { // The blocks' accent rims, one round each run (by count: the same rims move, a new list doesn't remake them)
        model: root.runs.length
        Rectangle {
            required property int index
            readonly property var run: root.runs[index] ?? { start: 0, end: 0 }
            x: root.padding + run.start * root.cellSize
            anchors.verticalCenter: parent.verticalCenter
            width: (run.end - run.start + 1) * root.cellSize
            height: root.cellSize
            radius: root.cellRadius
            color: "transparent"
            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, root.dark ? 0.65 : 0.75) }
            opacity: 0 // Fades in: a change of runs makes new ones
            Component.onCompleted: opacity = 1
            Behavior on opacity { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
        }
    }
    Rectangle { // A soft accent glow round the current one's pill, stretching with it
        anchors { fill: currentPill; margins: -3 }
        radius: currentPill.radius + 3
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, root.dark ? 0.8 : 0.86)
    }
    Rectangle { // The current workspace's lit round pill: stretches toward the next one, then catches up
        id: currentPill
        AnimatedTabIndexPair {
            id: idxPair
            index: root.activeId - root.firstId
        }
        x: root.padding + root.inset + Math.min(idxPair.idx1, idxPair.idx2) * root.cellSize
        anchors.verticalCenter: parent.verticalCenter
        width: Math.abs(idxPair.idx1 - idxPair.idx2) * root.cellSize + root.cellSize - root.inset * 2
        height: root.cellSize - root.inset * 2
        radius: root.cellRadius - root.inset
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, root.dark ? 0.38 : 0.6)
        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.3) }
    }
    Row { // Buttons and their dots
        anchors.centerIn: parent
        Repeater {
            model: root.shown
            Button {
                id: button
                required property int index
                readonly property int workspaceId: root.firstId + index
                readonly property bool current: workspaceId === root.activeId
                implicitWidth: root.cellSize
                implicitHeight: Appearance.sizes.barHeight
                onPressed: Hyprland.dispatch(`hl.dsp.focus({ workspace = ${workspaceId} })`)
                background: Item {
                    Item { // Pointed at: the short accent line under the cell (the current one has its own pill)
                        anchors.centerIn: parent
                        width: root.cellSize
                        height: root.cellSize + 4
                        HoverLine { shown: button.hovered && !button.current; inset: 6; capsule: true }
                    }
                    Rectangle { // The dot (the current one's a touch bigger, on its lit pill; even, as the pill is: an
                        // odd size sat half a pixel off its middle)
                        anchors.centerIn: parent
                        width: button.current ? 6 : 4
                        height: width
                        radius: width / 2
                        color: button.current ? Appearance.colors.colOnLayer0
                            : root.occupiedIds.includes(button.workspaceId) ? Appearance.colors.colOnLayer0
                            : Appearance.colors.colOnLayer1Inactive
                    }
                }
            }
        }
    }
}
