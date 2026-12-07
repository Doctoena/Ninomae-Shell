import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * A group of settings: its name small above, then its rows, each a card of its own (ConfigSwitch, SettingRow…,
 * or SettingsCard for anything else). In a glass window the rows sit straight on one well instead. `busy` puts a spinning "Searching" at the
 * name's end. In an `insetLists` window (Settings, the control centre: L2, O2) the section is one glass card: its name
 * inside at the top in small accent capitals, the rows flat on it with hairlines between them.
 */
ColumnLayout {
    id: root
    // In a glass window (`glass: true`: Settings, the control centre): the rows in a well
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    // `insetLists`: a card, the name inside it, hairlines between the rows
    readonly property bool inset: glass && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    readonly property real insetHead: title === "" ? 4 : 32 // The card's top, over the first row: room for the name
    property string title
    property string icon: "" // Not drawn at present: what the section is about
    property bool busy: false
    property string busyText: Translation.tr("Searching")
    default property alias contentData: sectionContent.data
    Layout.fillWidth: true
    Layout.fillHeight: true // In a SectionPair: as tall as the one beside it (in a column, just its own height)
    Layout.topMargin: 4
    spacing: 8
    TitleRow { // Above the rows (no glass)
        visible: root.title.length > 0 && !root.inset
        Layout.leftMargin: 4
        Layout.rightMargin: 4
    }
    Item { // The rows; with glass, in a well (6 px round them)
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitHeight: wellColumn.implicitHeight + (root.inset ? root.insetHead + 4 : root.glass ? 12 : 0)
        GlassWell {
            visible: root.glass && !root.inset
            anchors.fill: parent
        }
        Rectangle { // The control centre's card, its name inside
            visible: root.inset
            anchors.fill: parent
            radius: 18
            color: Appearance.ink(0.045)
            border { width: 1; color: Appearance.ink(0.08) }
            EdgeLight {
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 20; rightMargin: 20 }
                strength: 0.25
            }
            StyledText {
                id: insetTitle
                visible: root.title !== ""
                x: 16
                y: 12
                text: root.title.toUpperCase()
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.2
                color: Appearance.colors.colPrimary
            }
            Row { // Busy: a spinner and "Searching" across from the name
                visible: root.busy && root.title !== ""
                anchors { right: parent.right; rightMargin: 16; verticalCenter: insetTitle.verticalCenter }
                spacing: 5
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "progress_activity"
                    iconSize: 13
                    color: Appearance.colors.colPrimary
                    RotationAnimation on rotation {
                        running: root.busy && root.inset
                        from: 0; to: 360; duration: 1000
                        loops: Animation.Infinite
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.busyText
                    font.pixelSize: 10
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
        ColumnLayout {
            id: wellColumn
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: root.inset ? 4 : root.glass ? 6 : 0
                topMargin: root.inset ? root.insetHead : root.glass ? 6 : 0
            }
            spacing: 0
            ColumnLayout {
                id: sectionContent
                Layout.fillWidth: true
                spacing: root.inset ? 0 : root.glass ? 2 : 4 // Inset: hairlines part the rows
            }
        }
        InsetHairlines {
            rows: root.inset ? sectionContent : null
            rowsTop: wellColumn.y + sectionContent.y
        }
    }

    // The name with the busy spinner at its end
    component TitleRow: RowLayout {
        id: titleRow
        Layout.fillWidth: true
        spacing: 12
        StyledText {
            Layout.fillWidth: true
            text: root.title
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.Medium
            color: root.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
        }
        RowLayout {
            visible: root.busy
            spacing: 5
            MaterialSymbol {
                text: "progress_activity"
                iconSize: 15
                color: Appearance.colors.colPrimary
                RotationAnimation on rotation {
                    running: root.busy && titleRow.visible
                    from: 0; to: 360; duration: 1000
                    loops: Animation.Infinite
                }
            }
            StyledText {
                text: root.busyText
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
            }
        }
    }
}
