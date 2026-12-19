import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * A group of settings: its name small above, then its rows, each a card of its own (ConfigSwitch, SettingRow…,
 * or SettingsCard for anything else). In a glass window the rows sit straight on one well instead. `busy` puts a spinning "Searching" at the
 * name's end. In an `insetLists` window (Settings, the control centre) the section is one well (GlassWell, as the sidebar's): its name
 * inside at the top in small accent capitals, the rows flat on it with hairlines between them. A window's `namesAbove`
 * (the control centre) puts the name above the well instead, as it's written.
 */
ColumnLayout {
    id: root
    // In a glass window (`glass: true`: Settings, the control centre): the rows in a well
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    // `insetLists`: a card, the name inside it, hairlines between the rows
    readonly property bool inset: glass && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    readonly property bool namesAbove: inset && (QsWindow.window?.namesAbove ?? Window.window?.namesAbove ?? false)
    // `pieceRows` (the control centre): the rows one stack of pieces 2 px apart in the well, no hairlines
    readonly property bool pieces: inset && namesAbove && (QsWindow.window?.pieceRows ?? Window.window?.pieceRows ?? false)
    readonly property real insetHead: pieces ? 6 : title === "" || namesAbove ? 4 : 32 // The card's top, over the first row: room for the name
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
        visible: root.title.length > 0 && (!root.inset || root.namesAbove)
        Layout.leftMargin: 4
        Layout.rightMargin: 4
    }
    Item { // The rows; with glass, in a well (6 px round them)
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitHeight: wellColumn.implicitHeight + (root.pieces ? 12 : root.inset ? root.insetHead + 4 : root.glass ? 12 : 0)
        GlassWell {
            visible: root.glass && !root.inset
            anchors.fill: parent
        }
        GlassWell { // The shell's well (the sidebar's, the launcher's), its name inside
            visible: root.inset
            anchors.fill: parent
            StyledText {
                id: insetTitle
                visible: root.title !== "" && !root.namesAbove
                x: 16
                y: 12
                text: root.title.toUpperCase()
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.2
                color: Appearance.colors.colPrimary
            }
            Row { // Busy: a spinner and "Searching" across from the name
                visible: root.busy && root.title !== "" && !root.namesAbove
                anchors { right: parent.right; rightMargin: 16; verticalCenter: insetTitle.verticalCenter }
                spacing: 5
                Spinner {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 13
                    spinning: root.busy && root.inset && !root.namesAbove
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
                margins: root.pieces ? 6 : root.inset ? 4 : root.glass ? 6 : 0
                topMargin: root.inset ? root.insetHead : root.glass ? 6 : 0
            }
            spacing: 0
            ColumnLayout {
                id: sectionContent
                Layout.fillWidth: true
                spacing: root.pieces ? 2 : root.inset ? 0 : root.glass ? 2 : 4 // Inset: hairlines part the rows
            }
        }
        InsetHairlines {
            rows: root.inset && !root.pieces ? sectionContent : null
            rowsTop: wellColumn.y + sectionContent.y
        }
    }

    // Busy: a turning ring, in steps 30 times a second. A smooth turn redraws the whole window at the screen's rate
    // (240 Hz: ~16 % CPU for as long as Bluetooth searched)
    component Spinner: MaterialSymbol {
        id: spinner
        property bool spinning: false
        text: "progress_activity"
        color: Appearance.colors.colPrimary
        Timer {
            interval: 33
            repeat: true
            running: spinner.spinning
            onTriggered: spinner.rotation = (spinner.rotation + 12) % 360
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
            Spinner {
                iconSize: 15
                spinning: root.busy && titleRow.visible
            }
            StyledText {
                text: root.busyText
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
            }
        }
    }
}
