import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A control centre row you click (a device to use, a network to join, a link out), flat on its section's card (L2),
 * lit softly while pointed at: the name and the line about it on the left, `trailing` on the right (a check, a lock,
 * a switch), and `below` under it (a password box) while `expanded`, `leading` before the name (RowSquircle).
 * `current` (the network in use) puts its name in the accent.
 */
RippleButton {
    id: root
    property string description
    property bool current: false
    default property alias trailing: trailingRow.data
    property alias below: belowColumn.data
    property alias leading: leadingRow.data
    property bool expanded: false // Shows `below`
    Layout.fillWidth: true
    leftPadding: leadingRow.visible ? 12 : 16
    rightPadding: 14
    topPadding: 12
    bottomPadding: 12
    implicitHeight: Math.max(52, contentItem.implicitHeight + topPadding + bottomPadding)
    buttonRadius: 14
    buttonRadiusTop: 14
    buttonRadiusBottom: 14
    colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 1) // Not black: no dark flash
    colBackgroundHover: Appearance.ink(0.05)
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
                opacity: root.enabled ? 1 : 0.4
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
