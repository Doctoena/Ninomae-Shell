import qs.modules.common.widgets

import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * A card on the calendar window's glass: a well set into it, darker than the glass round it, outlined by the shell's fine light rim (brighter
 * along the middle of its top), as the wells in Settings, the control centre and the launcher
 */
Rectangle {
    radius: Appearance.rounding.normal
    color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
    border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }

    EdgeLight {
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 24; rightMargin: 24 }
        strength: 0.22
    }
}
