import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/**
 * A group of settings: its name small above, then its rows, each a card of its own (ConfigSwitch, SettingRow…,
 * or SettingsCard for anything else). In a glass window the rows sit straight on one well instead; in Settings'
 * glass (the window's `titledWells`) the name goes inside the well as its title, after its `icon` on a light
 * squircle, a hairline under it and between the rows. `toggleOption: "crosshair.dot"` puts the group's on/off switch
 * beside its name and hides the rows while it's off. `busy` puts a spinning "Searching" at the name's end.
 * In the control centre (the window's `insetLists`, L2) the section is one glass card: its name inside at the top in
 * small accent capitals, the rows flat on it with hairlines between them.
 */
ColumnLayout {
    id: root
    // In a glass window (`glass: true`: Settings, the control centre): the rows in a well
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    // Settings' glass: the name inside the well, as its title
    readonly property bool titled: glass && (QsWindow.window?.titledWells ?? Window.window?.titledWells ?? false)
    // The control centre's (`insetLists`): a card, the name inside it, hairlines between the rows
    readonly property bool inset: glass && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    readonly property real insetHead: title === "" ? 4 : 32 // The card's top, over the first row: room for the name
    property string title
    property string icon: ""
    property string toggleOption: ""
    property bool busy: false
    property string busyText: Translation.tr("Searching")
    readonly property bool toggledOn: toggleOption === "" || !!Config.get(toggleOption)
    default property alias contentData: sectionContent.data
    Layout.fillWidth: true
    Layout.topMargin: 4
    spacing: 8
    TitleRow { // Above the rows (no glass)
        visible: root.title.length > 0 && !root.titled && !root.inset
        Layout.leftMargin: 4
        Layout.rightMargin: 4
    }
    Item { // The rows; with glass, in a well (6 px round them)
        visible: root.toggledOn || root.titled // Switched off from the name: just the name (in its well, titled)
        Layout.fillWidth: true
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
            TitleRow { // Settings' glass: the title inside the well
                visible: root.titled && root.title.length > 0
                Layout.preferredHeight: 46
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                inWell: true
            }
            Rectangle { // Under the title, over the first row
                visible: root.titled && root.title.length > 0 && root.toggledOn
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                implicitHeight: 1
                color: Appearance.colors.colWellHairline
            }
            ColumnLayout {
                id: sectionContent
                visible: root.toggledOn
                Layout.fillWidth: true
                spacing: root.titled || root.inset ? 0 : root.glass ? 2 : 4 // Titled, inset: hairlines part the rows
            }
        }
        Repeater { // Inset: a hairline over each shown row but the first, from the rows' names to the card's edge
            model: {
                if (!root.inset) return [];
                sectionContent.implicitHeight; // Again when rows come, go, show or hide
                return [...sectionContent.children].filter(c => c.visible && c.height > 0).slice(1);
            }
            delegate: Rectangle {
                required property Item modelData
                x: 62
                y: wellColumn.y + sectionContent.y + modelData.y
                width: parent.width - x - 16
                height: 1
                color: Appearance.ink(0.07)
            }
        }
    }

    // The name with, at its end, the busy spinner and the group's on/off switch. In the well: bigger, after its icon
    component TitleRow: RowLayout {
        id: titleRow
        property bool inWell: false
        Layout.fillWidth: true
        spacing: 12
        Rectangle {
            visible: parent.inWell && root.icon !== ""
            implicitWidth: 30
            implicitHeight: 30
            radius: 10
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.9)
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.icon
                iconSize: 17
                fill: 1
                color: Appearance.colors.colPrimary
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: root.title
            elide: Text.ElideRight
            font.family: parent.inWell ? Appearance.font.family.title : Appearance.font.family.main
            font.pixelSize: parent.inWell ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.small
            font.weight: parent.inWell ? Font.Black : Font.Medium
            color: parent.inWell ? Appearance.colors.colOnLayer1 : root.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
        }
        RowLayout {
            visible: root.busy
            spacing: 5
            MaterialSymbol {
                text: "progress_activity"
                iconSize: 15
                color: Appearance.colors.colPrimary
                RotationAnimation on rotation {
                    running: root.busy && titleRow.visible // Only the shown one of the two title rows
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
        StyledSwitch {
            visible: root.toggleOption !== ""
            sizeScale: 0.6
            checked: root.toggledOn
            onClicked: Config.set(root.toggleOption, checked)
        }
    }
}
