import qs.modules.common
import QtQuick
import QtQuick.Layouts

// A glass capsule of actions (StripAction) side by side: a capture's, a notification's
Rectangle {
    default property alias actions: row.data
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    radius: height / 2
    color: Appearance.ink(0.05)
    border { width: 1; color: Appearance.ink(0.1) }
    RowLayout {
        id: row
        anchors.fill: parent
        spacing: 0
    }
}
