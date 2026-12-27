import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.models
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland

/**
 * The bar's workspaces, on a flat piece (BarContent), with a dot for each workspace. Workspaces with windows
 * share a faintly lit round block (neighbours join up), and the current one sits on a solid accent disc, as play in the
 * media drawer, that stretches toward the next one as it moves, with a soft glow round it; at either end it's
 * concentric with the piece's round end. Click to go there, scroll to step through them, mouse back for the special workspace.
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
    readonly property int inset: 3 // The current one's disc inside its cell
    readonly property int cellRadius: cellSize / 2 // Round
    // Has windows, by its own window list (Hyprland lists an empty workspace while you're on it, and going by focus
    // instead blinked the blocks while switching)
    function occupied(id) {
        return root.occupiedIds.includes(id);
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
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, root.dark ? 0.86 : 0.88)
                opacity: root.occupied(workspaceId) ? 1 : 0
                Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                Behavior on radiusPrev { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                Behavior on radiusNext { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
            }
        }
    }
    Rectangle { // A soft accent glow round the current one's disc, stretching with it
        anchors { fill: currentPill; margins: -3 }
        radius: currentPill.radius + 3
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, root.dark ? 0.76 : 0.82)
    }
    Rectangle { // The current workspace's solid disc: stretches toward the next one, then catches up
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
        color: Appearance.colors.colPrimary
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
                    Item { // Pointed at: the short accent line under the cell (the current one has its own disc)
                        anchors.centerIn: parent
                        width: root.cellSize
                        height: root.cellSize + 4
                        HoverLine { shown: button.hovered && !button.current; inset: 6; capsule: true }
                    }
                    Rectangle { // The dot (the current one's a touch bigger, on its disc; even, as the disc is: an
                        // odd size sat half a pixel off its middle)
                        anchors.centerIn: parent
                        width: button.current ? 6 : 4
                        height: width
                        radius: width / 2
                        color: button.current ? Appearance.colors.colOnPrimary
                            : root.occupiedIds.includes(button.workspaceId) ? Appearance.colors.colOnLayer0
                            : Appearance.colors.colOnLayer1Inactive
                    }
                }
            }
        }
    }
}
