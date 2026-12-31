import qs.modules.common
import QtQuick

// One soft card on the in-game overlay's dock, round a group of its buttons (or what's playing)
Rectangle {
    default property alias content: row.data
    property alias spacing: row.spacing
    property real pad: 8
    implicitWidth: row.implicitWidth + pad * 2
    implicitHeight: 60
    radius: 20
    color: Appearance.ink(0.055)
    Row {
        id: row
        anchors.centerIn: parent
        height: parent.height
    }
}
