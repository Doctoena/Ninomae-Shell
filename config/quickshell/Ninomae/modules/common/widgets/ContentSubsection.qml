import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// A smaller group inside a ContentSection: its name with a hairline running after it, then its rows, a stack of their own
ColumnLayout {
    id: root
    property string title: ""
    property string tooltip: ""
    default property alias contentData: sectionContent.data
    Layout.fillWidth: true
    spacing: 0
    RowLayout {
        visible: root.title.length > 0
        Layout.leftMargin: 16 // Over the rows' names
        Layout.rightMargin: 16
        Layout.topMargin: 12
        Layout.bottomMargin: 4
        spacing: 8
        StyledText {
            text: root.title
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.Medium
            color: Appearance.colors.colSubtextGlass
        }
        InfoTip { tip: root.tooltip }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Appearance.ink(0.08)
        }
    }
    ColumnLayout {
        id: sectionContent
        Layout.fillWidth: true
        spacing: 2
    }
}
