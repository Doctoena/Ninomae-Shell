import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * A group of settings: its name bold above, a fine line running after it, then its rows, each a card of its own (ConfigSwitch, SettingRow…,
 * or SettingsCard for anything else). In a glass window the rows sit straight on one well instead. `busy` puts a
 * spinning "Searching" at the name's end. In an `insetLists` window (Settings, the control centre) the well is the
 * sidebar's (GlassWell), the rows flat on it with hairlines between them.
 */
ColumnLayout {
    id: root
    // In a glass window (`glass: true`: Settings, the control centre): the rows in a well
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    // `insetLists`: a card, hairlines between the rows
    readonly property bool inset: glass && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    // `pieceRows` (the control centre): the rows one stack of pieces 2 px apart in the well, no hairlines
    readonly property bool pieces: inset && (QsWindow.window?.pieceRows ?? Window.window?.pieceRows ?? false)
    property string title
    property string tooltip: "" // On an (i) after the name
    property string icon: "" // Not drawn at present: what the section is about
    property bool busy: false
    property string busyText: Translation.tr("Searching")
    default property alias contentData: sectionContent.data
    Layout.fillWidth: true
    Layout.fillHeight: true // In a SectionPair: as tall as the one beside it (in a column, just its own height)
    Layout.topMargin: inset && !pieces ? 14 : 4 // More over the name than under it: it goes with its own rows
    spacing: 8
    TitleRow {
        visible: root.title.length > 0
        Layout.leftMargin: root.inset && !root.pieces ? 20 : 4 // Settings: over the rows' names
        Layout.rightMargin: Layout.leftMargin
    }
    Item { // The rows; with glass, in a well (6 px round them)
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitHeight: wellColumn.implicitHeight + (root.pieces ? 12 : root.inset ? 8 : root.glass ? 12 : 0)
        GlassWell {
            visible: root.glass && !root.inset
            anchors.fill: parent
        }
        GlassWell { // The shell's well (the sidebar's, the launcher's)
            visible: root.inset
            topLight: QsWindow.window?.wellLights ?? Window.window?.wellLights ?? true
            anchors.fill: parent
        }
        ColumnLayout {
            id: wellColumn
            anchors {
                left: parent.left; right: parent.right; top: parent.top
                margins: root.pieces ? 6 : root.inset ? 4 : root.glass ? 6 : 0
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
            shift: wellColumn.x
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

    // The name, the line after it and the busy spinner at its end
    component TitleRow: RowLayout {
        id: titleRow
        Layout.fillWidth: true
        spacing: 12
        StyledText {
            Layout.fillWidth: true // Up to its own width: a long one (a search in it) draws in
            Layout.maximumWidth: Math.ceil(implicitWidth)
            text: root.title
            elide: Text.ElideRight
            font.pixelSize: 18
            font.weight: Font.Bold
            color: Appearance.colors.colOnLayer1
        }
        InfoTip { // More about the section
            Layout.leftMargin: -6
            tip: root.tooltip
            iconSize: 15
        }
        Rectangle { // The line after it
            Layout.fillWidth: true
            implicitHeight: 1
            color: Appearance.ink(0.12)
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
