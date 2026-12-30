import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * A group of settings (Settings, the control centre): its name bold above, a fine line running after it, then its rows
 * (ConfigSwitch, SettingRow…, or SettingsCard for anything else) as one stack of boxes 2 px apart in a well. Nothing
 * goes straight on the well. `busy` puts a spinning "Searching" at the name's end.
 */
ColumnLayout {
    id: root
    property string title
    property string tooltip: "" // On an (i) after the name
    property string icon: "" // Not drawn at present: what the section is about
    property bool busy: false
    property string busyText: Translation.tr("Searching")
    property bool stretch: false // Beside a taller one (SectionPair): its rows (`Layout.fillHeight`) grow to its foot
    default property alias contentData: sectionContent.data
    Layout.fillWidth: true
    Layout.fillHeight: true // In a SectionPair: as tall as the one beside it (in a column, just its own height)
    Layout.topMargin: 4 // More over the name than under it: it goes with its own rows
    spacing: 8
    TitleRow {
        visible: root.title.length > 0
        Layout.leftMargin: 4
        Layout.rightMargin: 4
    }
    Item { // The rows, in a well 6 px round them
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitHeight: sectionContent.implicitHeight + 12
        GlassWell { // The shell's well (the sidebar's, the launcher's)
            topLight: QsWindow.window?.wellLights ?? Window.window?.wellLights ?? true
            anchors.fill: parent
        }
        ColumnLayout {
            id: sectionContent
            anchors {
                left: parent.left; right: parent.right; top: parent.top; margins: 6
                bottom: root.stretch ? parent.bottom : undefined
            }
            spacing: 2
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
                color: Appearance.colors.colSubtextGlass
            }
        }
    }
}
