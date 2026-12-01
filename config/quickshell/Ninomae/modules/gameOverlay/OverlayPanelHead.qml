import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// The head of one of the in-game overlay's side panels: its icon on a solid round, its name, a line under it (how
// many), and its buttons on the right (children go there)
RowLayout {
    id: root
    property string icon
    property string title
    property string detail
    default property alias buttons: buttonRow.data
    spacing: 12
    Rectangle {
        implicitWidth: 36
        implicitHeight: 36
        radius: 18
        color: Appearance.colors.colPrimary
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.icon
            iconSize: 20
            fill: 1
            color: Appearance.colors.colOnPrimary
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.title
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Appearance.colors.colInk
        }
        StyledText {
            Layout.fillWidth: true
            visible: text !== ""
            elide: Text.ElideRight
            text: root.detail
            font.pixelSize: 11
            color: Appearance.colors.colSubtext
        }
    }
    RowLayout {
        id: buttonRow
        spacing: 6
    }
}
