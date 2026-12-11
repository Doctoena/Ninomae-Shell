import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * A card on the calendar window's glass, as the control centre's sections: a shade lighter, a fine rim, the edge light
 * along its top.
 */
Rectangle {
    radius: 18
    color: Appearance.ink(0.045)
    border { width: 1; color: Appearance.ink(0.08) }
    EdgeLight {
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 20; rightMargin: 20 }
        strength: 0.25
    }
}
