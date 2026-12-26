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
        topLight: QsWindow.window?.wellLights ?? Window.window?.wellLights ?? true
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
                spacing: 0
                Item { implicitHeight: 6 }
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
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 1.2
                            color: Appearance.colors.colPrimary
                        }
                        Rectangle { // Collapsed: a dot between groups
                            visible: !nav.expanded && nav.startsGroup(entry.index)
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 4
                            Layout.bottomMargin: 4
                            implicitWidth: 4
                            implicitHeight: 4
                            radius: 2
                            color: Appearance.ink(0.16)
                        }
                        // Bare icons: only the open page has a disc, solid in the accent with a soft glow. Hover: a faint
                        // disc collapsed, a faint pill open
                        RippleButton {
                            id: row
                            Layout.fillWidth: true
                            Layout.leftMargin: 6
                            Layout.rightMargin: 6
                            implicitHeight: !nav.compact ? (nav.expanded ? 50 : 46) : entry.tall ? 46 : 40
                            buttonRadius: height / 2
                            colBackground: "transparent"
                            colBackgroundHover: nav.expanded && !entry.open ? Appearance.ink(0.06) : "transparent"
                            colRipple: Qt.alpha(Appearance.colors.colPrimary, 0.16)
                            onClicked: nav.pageChosen(entry.index)
                            StyledToolTip { // Icons only: the name on hover
                                text: entry.modelData.name
                                extraVisibleCondition: !nav.expanded && row.hovered
                            }
                            contentItem: Item {
                                Rectangle { // The open one's glow
                                    anchors.centerIn: circle
                                    width: circle.width + 10; height: width; radius: width / 2
                                    color: Qt.alpha(Appearance.colors.colPrimary, 0.18)
                                    opacity: entry.open ? 1 : 0
                                    Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                                }
                                Rectangle {
                                    id: circle
                                    readonly property real size: entry.open ? 32 : 30
                                    x: nav.expanded ? 6 + (34 - size) / 2 : (parent.width - width) / 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: size
                                    height: size
                                    radius: size / 2
                                    color: entry.open ? Appearance.colors.colPrimary
                                        : row.hovered && !nav.expanded ? Appearance.ink(0.08) : Qt.alpha(Appearance.colors.colPrimary, 0)
                                    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: entry.modelData.icon
                                        rotation: entry.modelData.iconRotation || 0
                                        iconSize: 18
                                        fill: entry.open ? 1 : 0
                                        color: entry.open ? Appearance.colors.colOnPrimary : row.hovered ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass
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
                                        color: entry.open ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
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
