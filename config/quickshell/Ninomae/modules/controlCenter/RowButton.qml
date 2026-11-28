import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A control centre row you click (a device to use, a network to join, a link out), a glass capsule of its own (C1a):
 * the name and the line about it on the left, `trailing` on the right (a check, a lock, a switch), and `below` under
 * it (a password box) while `expanded`, `leading` before the name (RowSquircle). `current` (the network in use) tints
 * it in the accent with an accent rim, the name in accent.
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
    // Round ends while it's one line; softer corners once it opens (the password box under it)
    readonly property real capsuleRadius: Math.min(height / 2, 26)
    buttonRadius: capsuleRadius
    buttonRadiusTop: capsuleRadius
    buttonRadiusBottom: capsuleRadius
    colBackground: current ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84) : Qt.rgba(1, 1, 1, 0.04)
    colBackgroundHover: current ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78) : Qt.rgba(1, 1, 1, 0.08)
    colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
    Rectangle { // Its rim: glass, or the accent for the one in use
        anchors.fill: parent
        radius: root.capsuleRadius
        color: "transparent"
        border { width: 1; color: root.current ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) : Qt.rgba(1, 1, 1, 0.1) }
    }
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
