import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
/**
 * The shell's switch (W4a): on, a solid accent track with a soft glow and a light along its top, a dark knob with an
 * accent check; off, a glass track (a faint fill and a fine rim) and a pale knob. `sizeScale` scales it (0.6: 52×30).
 */
Switch {
    id: root
    property real sizeScale: 0.6
    readonly property real s: sizeScale / 0.6
    implicitHeight: 30 * s
    implicitWidth: 52 * s
    property color activeColor: Appearance.colors.colPrimary
    PointingHandInteraction {}
    background: Item {
        width: parent.width
        height: parent.height
        Rectangle { // The glow, on
            anchors.centerIn: parent
            width: parent.width + 6 * root.s
            height: parent.height + 6 * root.s
            radius: height / 2
            color: ColorUtils.transparentize(root.activeColor, 0.8)
            opacity: root.checked ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
        Rectangle { // The track
            anchors.fill: parent
            radius: height / 2
            color: root.checked ? root.activeColor : Qt.rgba(1, 1, 1, root.hovered ? 0.08 : 0.04)
            border { width: root.checked ? 0 : 1; color: Qt.rgba(1, 1, 1, 0.12) }
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            EdgeLight {
                visible: root.checked
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
                strength: 0.6
            }
        }
    }
    indicator: Rectangle { // The knob
        readonly property real size: (root.pressed || root.down ? 24 : 22) * root.s
        width: size
        height: size
        radius: size / 2
        color: root.checked ? Appearance.colors.colOnPrimary : Qt.rgba(1, 1, 1, 0.35)
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? root.width - width - 4 * root.s : 4 * root.s
        Behavior on x {
            NumberAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        MaterialSymbol {
            anchors.centerIn: parent
            text: "check"
            iconSize: 14 * root.s
            color: root.activeColor
            opacity: root.checked ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
    }
}
