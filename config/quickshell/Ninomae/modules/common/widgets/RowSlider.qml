import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
/**
 * A settings row's slider (S2): the choices' sunken capsule, filled to its level in solid accent with the switch's
 * glow and a dark knob at the fill's end, as a switch's. Its value is shown beside it (ValueChip). Drag or click
 * anywhere on it; every step comes out in moved(), and `pressed` says when a drag ends.
 */
Item {
    id: root
    property real level: 0
    property real from: 0
    property real to: 1
    property real stepSize: 0 // Snaps to it (0: smooth)
    readonly property alias pressed: dragArea.pressed
    signal moved(real value)
    Layout.fillWidth: true
    implicitHeight: 30
    readonly property real fraction: to > from ? Math.max(0, Math.min(1, (level - from) / (to - from))) : 0
    readonly property real inset: 3
    readonly property real fillHeight: height - 2 * inset
    // The fill is never less than a round end, which stands for the lowest value: it grows from there
    readonly property real travel: width - 2 * inset - fillHeight

    function snap(v) { return stepSize > 0 ? Math.round(v / stepSize) * stepSize : v; }
    function set(x) {
        const f = Math.max(0, Math.min(1, (x - inset - fillHeight / 2) / travel)); // The fill's end follows the pointer
        root.moved(snap(from + f * (to - from)));
    }

    Rectangle { // The track
        anchors.fill: parent
        radius: height / 2
        color: Appearance.m3colors.darkmode ? Qt.rgba(0, 0, 0, dragArea.containsMouse ? 0.28 : 0.22) : Appearance.ink(dragArea.containsMouse ? 0.08 : 0.05)
        border { width: 1; color: Appearance.ink(0.1) }
    }
    Item { // The fill
        id: fill
        x: root.inset
        y: root.inset
        height: root.fillHeight
        width: root.fillHeight + root.travel * root.fraction
        Rectangle { // The switch's glow
            anchors { fill: parent; margins: -3 }
            radius: height / 2
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
        }
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Appearance.colors.colPrimary
            EdgeLight {
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
                strength: 0.6
            }
        }
        Rectangle { // The knob, as a switch's: a little bigger while dragged
            property real size: root.fillHeight - (dragArea.pressed ? 4 : 6)
            width: size
            height: size
            radius: size / 2
            anchors { right: parent.right; rightMargin: (root.fillHeight - size) / 2; verticalCenter: parent.verticalCenter }
            color: Appearance.colors.colOnPrimary
            Behavior on size { NumberAnimation { duration: 100 } }
        }
    }
    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: mouse => root.set(mouse.x)
        onPositionChanged: mouse => { if (pressed) root.set(mouse.x); }
    }
}
