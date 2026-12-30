import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A control centre row you click (a device to use, a network to join, a link out), flat on its section's card,
 * lit softly while pointed at: the name and the line about it on the left, `trailing` on the right (a check, a lock,
 * a switch), and `below` under it (a password box) while `expanded`, `leading` before the name (RowSquircle).
 * `current` (the network in use) puts its name in the accent. A piece of its section's stack
 */
RippleButton {
    id: root
    property string description
    property bool current: false
    default property alias trailing: trailingRow.data
    property alias below: belowColumn.data
    property alias leading: leadingRow.data
    property bool expanded: false // Shows `below`
    readonly property bool settingsRow: true // One stack with the rows beside it (GroupCorners)
    GroupCorners { id: corners; item: root; outer: Appearance.rounding.joinedEnd }
    Layout.fillWidth: true
    leftPadding: leadingRow.visible ? 12 : 16
    rightPadding: 12
    topPadding: 9
    bottomPadding: 9
    implicitHeight: Math.max(52, contentItem.implicitHeight + topPadding + bottomPadding)
    buttonRadius: 12
    buttonRadiusTop: corners.top
    buttonRadiusBottom: corners.bottom
    colBackground: Appearance.ink(0.045)
    colBackgroundHover: Appearance.ink(0.08)
    colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.85)
    contentItem: ColumnLayout {
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            RowLayout {
                id: leadingRow
                visible: children.length > 0
                spacing: 8
            }
            RowText {
                opacity: root.enabled ? 1 : Appearance.fadeOff
                text: root.text
                description: root.description
                color: root.current ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            }
            RowLayout {
                id: trailingRow
                spacing: 8
            }
        }
        ColumnLayout {
            id: belowColumn
            Layout.fillWidth: true
            visible: root.expanded
            spacing: 8
        }
    }
}
