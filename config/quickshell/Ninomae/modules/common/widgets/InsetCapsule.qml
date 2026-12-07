import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * A control's capsule in an `insetLists` window (O2, G1: Settings, the control centre), as a CapsuleSlider's pieces:
 * a soft fill with a fine rim, a shade brighter when `hovered`, tinted in the accent with an accent rim while `active`
 * (a menu open, a box typed in). Behind a dropdown (StyledComboBox) or a text box (ChipField).
 */
Rectangle {
    property bool hovered: false
    property bool active: false
    radius: height / 2
    color: active ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86) : Appearance.ink(hovered ? 0.075 : 0.045)
    border { width: 1; color: active ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) : Appearance.ink(hovered ? 0.14 : 0.08) }
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    Behavior on border.color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
}
