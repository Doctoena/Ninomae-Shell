import qs.modules.common
import QtQuick

/**
 * The box behind a row that draws itself (SettingsCard, ConfigSwitch and RowButton have their own): a piece of its section's
 * stack, round only at the stack's ends, a shade up while `hovered`. Put it first in the row, which says
 * `settingsRow: true`. `row` is what sits in the section, if that isn't the row itself (a Loader)
 */
Rectangle {
    id: root
    property Item row: parent
    property bool hovered: false
    anchors.fill: parent
    GroupCorners { id: corners; item: root.row; outer: Appearance.rounding.joinedEnd }
    topLeftRadius: corners.topLeft
    topRightRadius: corners.topRight
    bottomLeftRadius: corners.bottomLeft
    bottomRightRadius: corners.bottomRight
    color: Appearance.ink(hovered ? 0.08 : 0.045)
    Behavior on color { ColorAnimation { duration: 120 } }
}
