import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * One of a menu's joined pieces (a drop-down's options, Settings' search results): a soft fill with a fine rim, a shade
 * brighter when `hovered`, tinted in the accent when it's the chosen one (`lit`). Its corners are nearly square, and
 * the menu rounds the ones at its own ends.
 */
Rectangle {
    property bool lit: false
    property bool hovered: false
    radius: 5
    color: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, hovered ? 0.76 : 0.8) : Appearance.ink(hovered ? 0.1 : 0.055)
    border { width: 1; color: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.68) : Appearance.ink(hovered ? 0.16 : 0.08) }
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
}
