import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Quickshell
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * Settings' header (and the control centre's): the page's icon on a softly tinted disc, its name and the line about it,
 * and on the right the search box (Ctrl K) and Close, joined. As the page scrolls (`slim`, 0 to 1) it draws in to one
 * line: the icon and name smaller, and the `section` you're in after them instead of the line about the page.
 * The search's keys come out as signals, so the window decides what Up, Down and Enter do. `searchable: false`
 * leaves the search out; children go on the right, before Close (the control centre's on/off switch).
 */
Item {
    id: header
    // A window's `headerIcon: false` (the control centre: its list lights the page already): no icon, the name alone
    readonly property bool showIcon: QsWindow.window?.headerIcon ?? Window.window?.headerIcon ?? true
    required property var page // { name, icon, iconRotation, description }
    property real slim: 0
    property string section: ""
    readonly property real fullHeight: 48
    readonly property real slimHeight: 38 // The tools'
    property alias searchField: field
    // For the search results, which grow round the search and Close: where those are, how far they've joined on (0 to 1,
    // the corners towards them square up) and how many there are
    readonly property real searchTop: tools.y
    readonly property real searchWidth: searchBox.width + tools.spacing + closeButton.width
    readonly property real closeWidth: closeButton.width
    property real joined: 0
    property int found: 0
    property int foundInAll: 0 // With those the list has no room for
    readonly property real footRadius: slimHeight / 2 - (slimHeight / 2 - 5) * joined
    property bool searchable: true
    default property alias extras: extraRow.data
    signal closeClicked()
    signal searchMoved(int step) // Up / Down in the results
    signal searchAccepted() // Enter
    function between(full, small) { return full + (small - full) * slim; }
    implicitHeight: between(fullHeight, slimHeight)

    Rectangle { // Tinted: the solid one is the open page's in the list beside it. Drawn full size and scaled, so it glides
        id: disc
        readonly property real shownSize: header.showIcon ? width * scale : 0
        visible: header.showIcon
        anchors.verticalCenter: parent.verticalCenter
        width: 44
        height: 44
        radius: 22
        scale: header.between(1, 30 / 44)
        transformOrigin: Item.Left
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.76) }
        MaterialSymbol {
            anchors.centerIn: parent
            text: header.page.icon
            rotation: header.page.iconRotation || 0
            iconSize: 23
            fill: 1
            color: Appearance.colors.colPrimary
        }
    }
    Item { // The name and the line about the page, or the section
        id: words
        anchors { left: parent.left; leftMargin: disc.shownSize + (header.showIcon ? header.between(14, 11) : 0); right: tools.left; rightMargin: 16; top: parent.top; bottom: parent.bottom }
        StyledText {
            id: name
            readonly property real fullY: about.text !== "" ? (words.height - height - about.height - 1) / 2 : (words.height - height) / 2
            y: header.between(fullY, (words.height - height) / 2)
            width: Math.min(implicitWidth, words.width)
            scale: header.between(1, 0.75)
            transformOrigin: Item.Left
            renderType: Text.QtRendering // Stays sharp as it's scaled
            text: header.page.name
            font.pixelSize: 24
            font.weight: Font.Bold
            color: Appearance.colors.colOnLayer0
            elide: Text.ElideRight
        }
        StyledText {
            id: about
            y: name.fullY + name.height + 1
            width: words.width
            opacity: Math.max(0, 1 - 2 * header.slim) // Gone halfway, when the section comes in
            visible: opacity > 0
            text: header.page.description ?? ""
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtextGlass
            elide: Text.ElideRight
        }
        Row {
            id: crumb
            x: name.width * name.scale + 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            opacity: header.section !== "" ? Math.max(0, 2 * header.slim - 1) : 0
            visible: opacity > 0
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: "chevron_right"
                iconSize: 17
                color: Appearance.colors.colSubtextGlass
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, Math.max(0, words.width - crumb.x - 23))
                text: header.section
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtextGlass
                elide: Text.ElideRight
            }
        }
    }

    RowLayout {
        id: tools
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        height: header.slimHeight
        spacing: 3 // Joined: search and Close
        RowLayout {
            id: extraRow
            Layout.rightMargin: 5
            visible: children.length > 0
            spacing: 8
        }
        InsetCapsule { // Search: any option on any page, and keybinds
            id: searchBox
            visible: header.searchable
            Layout.preferredWidth: Math.min(300, header.width * 0.36)
            Layout.fillHeight: true
            topRightRadius: 5
            bottomRightRadius: 5
            bottomLeftRadius: header.footRadius
            hovered: searchHover.hovered
            active: field.activeFocus
            HoverHandler { id: searchHover; cursorShape: Qt.IBeamCursor }
            MaterialSymbol {
                id: searchIcon
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                text: "search"
                iconSize: 18
                color: Appearance.colors.colOnSurfaceVariant
            }
            MouseArea { // Anywhere in the box starts typing: the icon and the shortcut too
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onPressed: field.forceActiveFocus()
            }
            TextField {
                id: field
                anchors {
                    left: searchIcon.right; leftMargin: 8
                    right: field.text === "" ? keyHint.left : count.visible ? count.left : clearButton.left; rightMargin: 8
                    top: parent.top; bottom: parent.bottom // All of the box's height takes a click
                }
                verticalAlignment: TextInput.AlignVCenter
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
            StyledText {
                id: count
                visible: header.found > 0
                anchors { right: clearButton.left; rightMargin: 2; verticalCenter: parent.verticalCenter }
                text: header.foundInAll > header.found ? Translation.tr("%1 of %2").arg(header.found).arg(header.foundInAll) : Translation.tr("%1 found").arg(header.found)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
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
        RippleButton { // Close: the search's other end, or round on its own
            id: closeButton
            Layout.preferredWidth: header.searchable ? 44 : header.slimHeight
            Layout.fillHeight: true
            buttonRadius: height / 2
            colBackground: "transparent"
            colBackgroundHover: "transparent"
            colRipple: "transparent"
            onClicked: header.closeClicked()
            InsetCapsule {
                z: -0.5
                anchors.fill: parent
                topLeftRadius: header.searchable ? 5 : height / 2
                bottomLeftRadius: topLeftRadius
                bottomRightRadius: header.footRadius
                hovered: closeButton.hovered
                active: closeButton.down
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
