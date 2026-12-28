import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// The head of one of the in-game overlay's side panels: its icon, its name, a few words after it, its buttons
// (children), and the one that puts the panel away (putAway; the dock's Panels brings it back)
RowLayout {
    id: root
    property string icon
    property string title
    property string detail
    property string closeTip: Translation.tr("Put away. Panels brings it back")
    default property alias buttons: buttonRow.data
    signal putAway()
    spacing: 8
    MaterialSymbol {
        Layout.leftMargin: 2
        text: root.icon
        iconSize: 18
        fill: 1
        color: Appearance.colors.colPrimary
    }
    StyledText {
        text: root.title
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.DemiBold
        color: Appearance.colors.colInk
    }
    StyledText {
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: root.detail
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
    Row { id: buttonRow; spacing: 4 }
    HeadButton {
        symbol: "close"
        tip: root.closeTip
        onClicked: root.putAway()
    }
}
