import qs.modules.common
import QtQuick
import QtQuick.Layouts

/**
 * A settings row's box: what every row (SettingRow, ConfigSpinBox…) is built on, and a box on its own for anything
 * that isn't a plain row (pictures, lists, text boxes), so it sits among the rows the way they do. Children go
 * in a column inside, `padding` in (16 px), centred when the card is taller (`minHeight`).
 */
Rectangle {
    id: root
    default property alias content: column.data
    property real padding: 16
    property real leftPadding: padding
    property real rightPadding: padding
    property real verticalPadding: padding
    property real minHeight: 0
    property bool atTop: false // Taller than what's in it: that at the top, not in the middle
    property alias spacing: column.spacing
    Layout.fillWidth: true
    implicitHeight: Math.max(minHeight, column.implicitHeight + verticalPadding * 2)
    readonly property bool settingsRow: true // Joins the rows next to it into one group (GroupCorners)
    GroupCorners { id: corners; item: root; outer: Appearance.rounding.joinedEnd }
    topLeftRadius: corners.topLeft
    topRightRadius: corners.topRight
    bottomLeftRadius: corners.bottomLeft
    bottomRightRadius: corners.bottomRight
    color: Appearance.ink(0.045)
    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; leftMargin: root.leftPadding; rightMargin: root.rightPadding }
        y: root.atTop ? root.verticalPadding : (root.height - height) / 2
        spacing: 10
    }
}
