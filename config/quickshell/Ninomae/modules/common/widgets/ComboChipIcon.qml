import QtQuick
import qs.modules.common

/**
 * What a `lit` StyledComboBox sets: its icon, in a disc in a `insetLists` window. The chip's, and the open menu's right
 * over it. `on`: in the accent.
 */
Item {
    id: root
    required property var combo // The StyledComboBox
    property bool on: false
    visible: combo.lit && combo.icon !== ""
    width: combo.width
    height: combo.height
    Rectangle {
        visible: root.combo.discIcon
        anchors { left: parent.left; leftMargin: 3; verticalCenter: parent.verticalCenter }
        width: 28; height: 28; radius: 14
        color: root.on ? Appearance.colors.colPrimary : Appearance.ink(0.1)
    }
    MaterialSymbol {
        anchors { left: parent.left; leftMargin: root.combo.iconOnly ? (root.width - width) / 2 : root.combo.discIcon ? 3 + (28 - width) / 2 : 12; verticalCenter: parent.verticalCenter }
        text: root.combo.icon
        iconSize: root.combo.discIcon ? 16 : 17
        fill: root.on ? 1 : 0
        color: root.combo.discIcon ? (root.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1)
            : root.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
    }
}
