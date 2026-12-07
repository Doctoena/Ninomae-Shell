pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * The control centre's page list (S2): one glass card the window's full height. Its name at the top beside the tune
 * disc, then each page as its icon on a circle, its name and a line saying where it stands (`status`); the open one
 * a tinted pill with a fine accent rim, its circle filled in the accent. Settings and Collapse at the card's foot,
 * after a hairline. Collapsed (kept for next time in `stateFile`) or `narrow`: the circles alone.
 *   pages: [{ name, icon, status }]
 */
Item {
    id: nav
    required property var pages
    required property int currentPage
    required property string stateFile
    property bool narrow: false
    property real expandedWidth: 220
    readonly property bool collapsed: navState.value.navCollapsed ?? false
    readonly property bool expanded: !collapsed && !narrow
    signal pageChosen(int index)
    signal settingsClicked()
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

    Rectangle { // The card
        anchors.fill: parent
        radius: 18
        color: Appearance.ink(0.045)
        border { width: 1; color: Appearance.ink(0.08) }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 16; rightMargin: 16 }
            strength: 0.25
        }
    }
    ColumnLayout {
        anchors { fill: parent; topMargin: 5; bottomMargin: 5 }
        spacing: 0
        clip: true // While it slides between widths

        Item { // Its name, beside the tune disc lit like the page header's
            Layout.fillWidth: true
            implicitHeight: 62
            Rectangle {
                id: tune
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
                    text: "tune"
                    iconSize: 20
                    color: Appearance.colors.colPrimary
                }
            }
            Column {
                visible: nav.expanded
                anchors { left: tune.right; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: Translation.tr("Control centre")
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: Translation.tr("Quick settings")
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
        Item { implicitHeight: 6 }

        Repeater {
            model: nav.pages
            delegate: RippleButton {
                id: entry
                required property int index
                required property var modelData
                readonly property bool open: nav.currentPage === index
                Layout.fillWidth: true
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                implicitHeight: nav.expanded ? 52 : 48
                buttonRadius: 16
                colBackground: open ? Qt.alpha(Appearance.colors.colPrimary, 0.16) : "transparent"
                colBackgroundHover: open ? Qt.alpha(Appearance.colors.colPrimary, 0.2) : Appearance.ink(0.05)
                colRipple: Qt.alpha(Appearance.colors.colPrimary, 0.2)
                onClicked: nav.pageChosen(index)
                Rectangle { // The open one's rim
                    visible: entry.open
                    anchors.fill: parent
                    radius: 16
                    color: "transparent"
                    border { width: 1; color: Qt.alpha(Appearance.colors.colPrimary, 0.3) }
                }
                Rectangle { // Between two rows, unless one is the open one
                    visible: nav.expanded && !entry.open && entry.index < nav.pages.length - 1 && nav.currentPage !== entry.index + 1
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 52; rightMargin: 8 }
                    height: 1
                    color: Appearance.ink(0.06)
                }
                contentItem: Item {
                    Rectangle {
                        id: circle
                        x: nav.expanded ? 6 : (parent.width - width) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 34
                        radius: 17
                        color: entry.open ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: entry.modelData.icon
                            iconSize: 18
                            fill: 1
                            color: entry.open ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                        }
                    }
                    Column {
                        visible: nav.expanded
                        anchors { left: circle.right; leftMargin: 11; right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: entry.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: entry.open ? Font.DemiBold : Font.Normal
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            visible: text !== ""
                            width: parent.width
                            elide: Text.ElideRight
                            text: entry.modelData.status ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: entry.open ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                        }
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }

        Line {}
        FootRow {
            symbol: "settings"
            label: Translation.tr("Settings")
            onClicked: nav.settingsClicked()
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
