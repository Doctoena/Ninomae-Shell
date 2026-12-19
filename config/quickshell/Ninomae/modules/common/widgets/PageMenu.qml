pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import QtQuick.Layouts

/**
 * A window's page list (the control centre, Settings): one glass card the window's full height. Its name at the top
 * beside a disc (`badgeIcon`, or you: your picture when it's empty), then each page as its icon, its name and its line
 * (`status`); the open one a tinted pill with a fine accent rim, its icon on an accent circle. Pages with a `group`
 * come under its name in small accent capitals. `compact` (a long list): slimmer rows, the line under the open one
 * only. `footLinks` and Collapse at the card's foot, after a hairline. Collapsed (kept for next time in `stateFile`)
 * or `narrow`: the icons alone, a hairline between groups.
 *   pages: [{ name, icon, iconRotation?, status?, group? }]   footLinks: [{ symbol, label }]
 * `statuses` (an array beside `pages`, by index) for lines that change often: `pages` stays put, so its rows aren't
 * built again with every change (the control centre's volume, battery)
 */
Item {
    id: nav
    required property var pages
    required property int currentPage
    required property string stateFile
    property string title
    property string subtitle
    property string badgeIcon: "" // Empty: you (Avatar)
    property bool compact: false
    property var footLinks: []
    property var statuses: []
    property bool narrow: false
    property real expandedWidth: 220
    // A `pieceRows` window (the control centre): the pages one stack of pieces 2 px apart, the open one tinted with
    // its disc solid and a glow
    readonly property bool pieces: (QsWindow.window?.pieceRows ?? Window.window?.pieceRows ?? false)
    readonly property bool collapsed: navState.value.navCollapsed ?? false
    readonly property bool expanded: !collapsed && !narrow
    signal pageChosen(int index)
    signal footClicked(int index)
    Layout.fillHeight: true
    Layout.fillWidth: false
    Layout.preferredWidth: expanded ? expandedWidth : 64
    Behavior on Layout.preferredWidth {
        enabled: navState.ready
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    JsonStore {
        id: navState
        property bool ready: false // Until then the list is at its default: it snaps to the saved state, no slide
        filePath: nav.stateFile
        onLoaded: ready = true
    }
    function startsGroup(index) { return index > 0 && (pages[index].group ?? "") !== (pages[index - 1].group ?? ""); }

    GlassWell { // The shell's well, as the pages' groups
        anchors.fill: parent
    }
    ColumnLayout {
        anchors { fill: parent; topMargin: 5; bottomMargin: 5 }
        spacing: 0
        clip: true // While it slides between widths

        Item { // Its name, beside the disc lit like the page header's (or you)
            Layout.fillWidth: true
            implicitHeight: 62
            Rectangle {
                visible: nav.badgeIcon !== ""
                x: nav.expanded ? 12 : (parent.width - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                width: 38
                height: 38
                radius: 19
                border { width: 1; color: Qt.alpha(Appearance.colors.colPrimary, 0.45) }
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Appearance.colors.colPrimary, 0.35) }
                    GradientStop { position: 1; color: Qt.alpha(Appearance.colors.colPrimary, 0.15) }
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: nav.badgeIcon
                    iconSize: 20
                    color: Appearance.colors.colPrimary
                }
            }
            Avatar {
                visible: nav.badgeIcon === ""
                x: nav.expanded ? 12 : (parent.width - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 38
                implicitHeight: 38
                tooltipBeside: true
            }
            Column {
                visible: nav.expanded
                anchors { left: parent.left; leftMargin: 60; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: nav.title
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: nav.subtitle
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 12; rightMargin: 12 }
                height: 1
                color: Appearance.ink(0.08)
            }
        }

        StyledFlickable { // The pages: they scroll in a short window
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: pageColumn.implicitHeight
            clip: true
            ColumnLayout {
                id: pageColumn
                width: parent.width
                spacing: nav.pieces ? 2 : 0
                Item { implicitHeight: nav.pieces ? 4 : 6 }
                Repeater {
                    model: nav.pages
                    delegate: ColumnLayout {
                        id: entry
                        required property int index
                        required property var modelData
                        readonly property bool open: nav.currentPage === index
                        readonly property bool tall: !nav.compact || (open && nav.expanded) // Room for its line
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText { // Its group's name, over its first page
                            visible: nav.expanded && (entry.modelData.group ?? "") !== "" && (entry.index === 0 || nav.startsGroup(entry.index))
                            Layout.leftMargin: 18
                            Layout.topMargin: entry.index === 0 ? 2 : 10
                            Layout.bottomMargin: 3
                            text: (entry.modelData.group ?? "").toUpperCase()
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            font.letterSpacing: 1.2
                            color: Appearance.colors.colPrimary
                        }
                        Rectangle { // Collapsed: a hairline between groups
                            visible: !nav.expanded && nav.startsGroup(entry.index)
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 5
                            Layout.bottomMargin: 5
                            implicitWidth: 26
                            implicitHeight: 1
                            color: Appearance.ink(0.1)
                        }
                        RippleButton {
                            id: row
                            Layout.fillWidth: true
                            Layout.leftMargin: 6
                            Layout.rightMargin: 6
                            implicitHeight: !nav.compact ? (nav.expanded ? 52 : 48) : entry.tall ? 46 : nav.expanded ? 34 : 40
                            buttonRadius: 16
                            buttonRadiusTop: nav.pieces && entry.index > 0 ? 5 : 16
                            buttonRadiusBottom: nav.pieces && entry.index < nav.pages.length - 1 ? 5 : 16
                            colBackground: entry.open ? Qt.alpha(Appearance.colors.colPrimary, nav.pieces ? 0.2 : 0.16) : nav.pieces ? Appearance.ink(0.045) : "transparent"
                            colBackgroundHover: entry.open ? Qt.alpha(Appearance.colors.colPrimary, nav.pieces ? 0.26 : 0.2) : Appearance.ink(nav.pieces ? 0.08 : 0.05)
                            colRipple: Qt.alpha(Appearance.colors.colPrimary, 0.2)
                            onClicked: nav.pageChosen(entry.index)
                            StyledToolTip { // Icons only: the name on hover
                                text: entry.modelData.name
                                extraVisibleCondition: !nav.expanded && row.hovered
                            }
                            Rectangle { // The open one's rim
                                visible: entry.open && !nav.pieces
                                anchors.fill: parent
                                radius: 16
                                color: "transparent"
                                border { width: 1; color: Qt.alpha(Appearance.colors.colPrimary, 0.3) }
                            }
                            Rectangle { // Between two rows of a group (not compact), unless one is the open one
                                visible: !nav.pieces && !nav.compact && nav.expanded && !entry.open && entry.index < nav.pages.length - 1
                                    && nav.currentPage !== entry.index + 1 && !nav.startsGroup(entry.index + 1)
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 52; rightMargin: 8 }
                                height: 1
                                color: Appearance.ink(0.06)
                            }
                            contentItem: Item {
                                Rectangle { // Pieces: the open one's glow
                                    visible: nav.pieces && entry.open
                                    anchors.centerIn: circle
                                    width: circle.width + 6; height: width; radius: width / 2
                                    color: Qt.alpha(Appearance.colors.colPrimary, 0.25)
                                }
                                Rectangle {
                                    id: circle
                                    readonly property real size: nav.compact && !entry.open ? 28 : 34
                                    x: nav.expanded ? 6 + (34 - size) / 2 : (parent.width - width) / 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: size
                                    height: size
                                    radius: size / 2
                                    // Compact: the others' icons bare, so a long list stays light
                                    color: entry.open ? Appearance.colors.colPrimary : nav.compact ? Qt.alpha(Appearance.colors.colPrimary, 0) : Appearance.ink(0.08)
                                    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: entry.modelData.icon
                                        rotation: entry.modelData.iconRotation || 0
                                        iconSize: nav.compact && !entry.open ? 19 : 18
                                        fill: entry.open || !nav.compact ? 1 : 0
                                        color: entry.open ? Appearance.colors.colOnPrimary : nav.compact ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
                                    }
                                }
                                Column {
                                    visible: nav.expanded
                                    anchors { left: parent.left; leftMargin: 51; right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                    StyledText {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: entry.modelData.name
                                        font.pixelSize: nav.compact ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
                                        font.weight: entry.open ? Font.DemiBold : Font.Normal
                                        color: entry.open && nav.compact ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                                    }
                                    StyledText {
                                        visible: text !== "" && entry.tall
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: nav.statuses[entry.index] ?? entry.modelData.status ?? ""
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: entry.open ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                                    }
                                }
                            }
                        }
                    }
                }
                Item { implicitHeight: 6 }
            }
        }

        Line {}
        Repeater {
            model: nav.footLinks
            delegate: FootRow {
                required property int index
                required property var modelData
                symbol: modelData.symbol
                label: modelData.label
                onClicked: nav.footClicked(index)
            }
        }
        FootRow {
            symbol: nav.expanded ? "left_panel_close" : "left_panel_open"
            label: nav.expanded ? Translation.tr("Collapse") : Translation.tr("Expand")
            onClicked: navState.commit(Object.assign({}, navState.value, { navCollapsed: !nav.collapsed }))
        }
    }

    component Line: Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 12
        Layout.rightMargin: 12
        implicitHeight: 1
        color: Appearance.ink(0.08)
    }
    component FootRow: RippleButton {
        id: foot
        property string symbol
        property string label
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.rightMargin: 6
        implicitHeight: 42
        buttonRadius: 14
        colBackground: "transparent"
        colBackgroundHover: Appearance.ink(0.05)
        colRipple: Appearance.ink(0.1)
        StyledToolTip {
            text: foot.label
            extraVisibleCondition: !nav.expanded && foot.hovered
        }
        contentItem: Item {
            MaterialSymbol {
                id: footIcon
                x: nav.expanded ? 14 : (parent.width - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                text: foot.symbol
                iconSize: 18
                color: Appearance.colors.colSubtextGlass
            }
            StyledText {
                visible: nav.expanded
                anchors { left: footIcon.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                text: foot.label
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer0
            }
        }
    }
}
