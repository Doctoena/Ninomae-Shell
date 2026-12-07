import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets

// A smaller group inside a ContentSection: its name, then its rows (cards of their own). In an `insetLists` window
// (O2) its name in small capitals with a hairline running after it, and hairlines between its rows
ColumnLayout {
    id: root
    property string title: ""
    property string tooltip: ""
    default property alias contentData: sectionContent.data
    readonly property bool subsection: true // Its section draws no hairline over it (InsetHairlines)
    readonly property bool inset: (QsWindow.window?.glass ?? Window.window?.glass ?? false)
        && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    Layout.fillWidth: true
    Layout.topMargin: inset ? 0 : 8
    spacing: inset ? 0 : 6
    RowLayout {
        visible: root.title.length > 0
        Layout.leftMargin: root.inset ? (QsWindow.window?.insetIndent ?? 12) : 4
        Layout.rightMargin: root.inset ? 12 : 0
        Layout.topMargin: root.inset ? 12 : 0
        Layout.bottomMargin: root.inset ? 4 : 0
        spacing: 8
        ContentSubsectionLabel {
            visible: !root.inset
            text: root.title
        }
        StyledText {
            visible: root.inset
            text: root.title.toUpperCase()
            font.pixelSize: 9
            font.weight: Font.Bold
            font.letterSpacing: 1.1
            color: Qt.alpha(Appearance.colors.colPrimary, 0.75)
        }
        InfoTip { tip: root.tooltip }
        Rectangle { // Inset: the line running after its name
            visible: root.inset
            Layout.fillWidth: true
            implicitHeight: 1
            color: Appearance.ink(0.08)
        }
        Item { visible: !root.inset; Layout.fillWidth: true }
    }
    Item {
        Layout.fillWidth: true
        implicitHeight: sectionContent.implicitHeight
        ColumnLayout {
            id: sectionContent
            width: parent.width
            spacing: root.inset ? 0 : 4
        }
        InsetHairlines { rows: root.inset ? sectionContent : null }
    }
}
