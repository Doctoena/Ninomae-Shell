import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Quickshell
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * Settings' header (and the control centre's): the page's icon on an accent squircle, its group small over its
 * name (large and bold) and the line about it, and the search box (Ctrl K) and Close on the right.
 * The search's keys come out as signals, so the window decides what Up, Down and Enter do. `searchable: false`
 * leaves the search out; children go on the right, before Close (the control centre's on/off switch).
 */
Item {
    id: header
    // In a glass window (`glass: true`: Settings, the control centre): Appearance's colWindowGlass* shades
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    // `insetLists` (Settings, the control centre): the icon on an accent circle, the name in the main font, a round Close
    readonly property bool inset: glass && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    // A window's `headerIcon: false` (the control centre: its list lights the page already): no icon, the name alone
    readonly property bool showIcon: QsWindow.window?.headerIcon ?? Window.window?.headerIcon ?? true
    required property var page // { name, group, icon, iconRotation, description }
    property alias searchField: field
    property alias searchBox: searchBox // The results panel hangs just under it
    property bool searchable: true
    default property alias extras: extraRow.data
    signal closeClicked()
    signal searchMoved(int step) // Up / Down in the results
    signal searchAccepted() // Enter
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors { left: parent.left; right: parent.right }
        spacing: 16

        Rectangle {
            visible: header.showIcon
            Layout.alignment: header.inset ? Qt.AlignVCenter : Qt.AlignBottom
            Layout.bottomMargin: header.inset ? 0 : 4
            implicitWidth: header.inset ? 44 : 52
            implicitHeight: implicitWidth
            radius: header.inset ? width / 2 : Appearance.rounding.normal
            color: Appearance.colors.colPrimary
            Rectangle { // A soft ring round it, as what's in use has
                visible: header.inset
                z: -1
                anchors { fill: parent; margins: -4 }
                radius: width / 2
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: header.page.icon
                rotation: header.page.iconRotation || 0
                iconSize: header.inset ? 24 : 28
                fill: 1
                color: Appearance.colors.colOnPrimary
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            StyledText {
                visible: (header.page.group ?? "") !== "" && !header.inset
                text: header.page.group ?? ""
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.Medium
                color: header.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                text: header.page.name
                font.family: header.inset ? Appearance.font.family.main : Appearance.font.family.title
                font.pixelSize: header.inset ? 24 : 34
                font.weight: header.inset ? Font.Bold : Font.Black
                color: Appearance.colors.colOnLayer0
                elide: Text.ElideRight
            }
            StyledText {
                Layout.fillWidth: true
                Layout.topMargin: 2
                text: header.page.description ?? ""
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: header.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                elide: Text.ElideRight
            }
        }

        RowLayout {
            id: extraRow
            Layout.alignment: header.inset ? Qt.AlignVCenter : Qt.AlignTop
            Layout.minimumHeight: 42 // As tall as Close: what's in it lines up with it
            visible: children.length > 0
            spacing: 8
        }
        Rectangle { // Search: any option on any page, and keybinds
            id: searchBox
            visible: header.searchable
            Layout.alignment: header.inset ? Qt.AlignVCenter : Qt.AlignTop
            Layout.preferredWidth: Math.min(300, header.width * 0.36)
            implicitHeight: header.inset ? 36 : 42
            radius: height / 2
            // Inset: on the glass, so the shell's well (as the groups'), its rim lit while you type
            color: header.inset ? "transparent" : Appearance.m3colors.m3surfaceContainerHigh
            border.width: header.inset ? 0 : field.activeFocus ? 2 : 0
            border.color: field.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) : Appearance.colors.colGlassFieldRim
            GlassWell {
                visible: header.inset
                topLight: false
                anchors.fill: parent
                radius: height / 2
                border.color: field.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45)
                    : ColorUtils.transparentize(Appearance.colors.colInk, searchHover.hovered ? 0.8 : 0.9)
            }
            HoverHandler { id: searchHover; cursorShape: Qt.IBeamCursor }
            MaterialSymbol {
                id: searchIcon
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                text: "search"
                iconSize: 18
                color: Appearance.colors.colOnSurfaceVariant
            }
            TextField {
                id: field
                anchors {
                    left: searchIcon.right; leftMargin: 8
                    right: field.text !== "" ? clearButton.left : keyHint.left; rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                background: null
                padding: 0
                color: Appearance.colors.colOnLayer1
                placeholderText: Translation.tr("Search settings")
                placeholderTextColor: Appearance.colors.colSubtext
                font.family: Appearance.font.family.main
                font.pixelSize: Appearance.font.pixelSize.smallie
                selectionColor: Appearance.colors.colSecondaryContainer
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Down) header.searchMoved(1);
                    else if (event.key === Qt.Key_Up) header.searchMoved(-1);
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) header.searchAccepted();
                    else if (event.key === Qt.Key_Escape && text !== "") text = "";
                    else return;
                    event.accepted = true;
                }
            }
            Rectangle { // The shortcut, until something's typed
                id: keyHint
                visible: field.text === ""
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                implicitWidth: hintText.implicitWidth + 12
                implicitHeight: 22
                radius: Appearance.rounding.chip
                color: "transparent"
                border.width: 1
                border.color: Appearance.colors.colOutlineVariant
                StyledText {
                    id: hintText
                    anchors.centerIn: parent
                    text: "Ctrl K"
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
            }
            RippleButton {
                id: clearButton
                visible: field.text !== ""
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: 15
                colBackgroundHover: Appearance.m3colors.m3surfaceContainerHighest
                onClicked: field.text = ""
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: "close"
                    iconSize: 16
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }
        }
        RippleButton { // Close: a compact squircle in the cards' shade; inset (Settings, the control centre), a round well as the search
            id: closeButton
            Layout.alignment: header.inset ? Qt.AlignVCenter : Qt.AlignTop
            Layout.topMargin: header.inset ? 0 : 6
            implicitWidth: header.inset ? 36 : 30
            implicitHeight: implicitWidth
            buttonRadius: header.inset ? implicitWidth / 2 : 9
            colBackground: header.inset ? "transparent" : header.glass ? Appearance.colors.colWellRowHover : Appearance.m3colors.m3surfaceContainer
            colBackgroundHover: header.inset ? "transparent" : header.glass ? Appearance.colors.colWellRowActive : Appearance.m3colors.m3surfaceContainerHigh
            colRipple: header.inset ? "transparent" : header.glass ? Appearance.colors.colWellRowActive : Appearance.m3colors.m3surfaceContainerHighest
            onClicked: header.closeClicked()
            GlassWell { // Under the cross: its rim brightens when pointed at, more when pressed
                visible: header.inset
                topLight: false
                z: -0.5
                anchors.fill: parent
                radius: width / 2
                border.color: ColorUtils.transparentize(Appearance.colors.colInk, closeButton.down ? 0.65 : closeButton.hovered ? 0.8 : 0.9)
            }
            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                text: "close"
                iconSize: 18
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
    }
}
