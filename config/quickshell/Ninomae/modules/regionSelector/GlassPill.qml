import qs.modules.common
import QtQuick

/**
 * A glass capsule holding a row: the selector's chips and flyouts (Save and Copy, a drawing's chip, sizes, timer,
 * name tags). Its width follows the row.
 */
Rectangle {
    id: root
    default property alias content: row.data
    property real padding: 6
    property alias spacing: row.spacing
    width: row.implicitWidth + padding * 2
    height: 52
    radius: height / 2
    color: Appearance.colors.colGlassUnblurred
    border { width: 1; color: Appearance.colors.colGlassFieldRim }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
    }
}
