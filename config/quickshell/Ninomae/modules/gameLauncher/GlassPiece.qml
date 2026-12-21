import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * A glass capsule on a picture (the Screenshots banner): see-through glass with a fine edge, holding a row of
 * segments or buttons 4 px in. With nothing in it shown it's 0 wide, which a Row skips, and clear (not hidden: what's
 * in it would then count as hidden too, and it'd never come back)
 */
Rectangle {
    id: root
    default property alias content: row.data
    property alias spacing: row.spacing
    width: row.implicitWidth > 0 ? row.implicitWidth + 8 : 0
    height: 40
    opacity: width > 0 ? 1 : 0
    radius: height / 2
    color: Appearance.colors.colGlassOverArt
    border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.92) }

    Row {
        id: row
        x: 4; anchors.verticalCenter: parent.verticalCenter
        spacing: 4
    }
}
