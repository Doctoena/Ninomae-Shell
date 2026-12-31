import qs.modules.common
import qs.modules.common.functions
import QtQuick

// One of the in-game overlay's separate cards (a message, an achievement), as the sidebar's notifications: the same
// corners all round, washed across from the left in `tone` as strongly as `wash` says (0: not at all)
Rectangle {
    id: root
    property color tone: Appearance.colors.colPrimary
    property real wash: 0
    property bool pointed: false
    radius: 16
    color: Appearance.ink(pointed ? 0.1 : 0.055)
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    Rectangle {
        visible: root.wash > 0
        anchors.fill: parent
        radius: root.radius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: ColorUtils.transparentize(root.tone, 1 - root.wash) }
            GradientStop { position: 1; color: ColorUtils.transparentize(root.tone, 0.95) }
        }
    }
}
