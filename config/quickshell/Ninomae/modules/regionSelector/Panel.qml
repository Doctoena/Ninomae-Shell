import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * The selector's floating capsule: a dark solid panel with a hairline, holding a row of pieces. The frozen frame
 * isn't blurred behind it, so it's nearly opaque. The dock, the actions under the box, a drawing's chip, the tags.
 * `blocking` keeps a click between its buttons from reaching what's under it (it would start a new box).
 */
Rectangle {
    id: root
    default property alias content: row.data
    property bool blocking: false
    property real padding: 8
    property real horizontalPadding: padding
    property alias spacing: row.spacing
    width: row.implicitWidth + horizontalPadding * 2
    height: row.implicitHeight + padding * 2
    radius: height / 2
    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.04)
    border { width: 1; color: Appearance.ink(0.1) }
    MouseArea { anchors.fill: parent; enabled: root.blocking; visible: enabled; hoverEnabled: true; acceptedButtons: Qt.AllButtons }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 3
    }
}
