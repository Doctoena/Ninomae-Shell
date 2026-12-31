import qs.modules.common
import QtQuick

/** The card behind one of the recorder's rows (a recording, an option), a shade brighter when `hovered` */
Rectangle {
    property bool hovered: false
    radius: 14
    color: Appearance.ink(hovered ? 0.11 : 0.07)
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
}
