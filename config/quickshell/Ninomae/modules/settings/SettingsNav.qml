pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import Quickshell
import QtQuick
import QtQuick.Layouts

/**
 * A window's page list (Settings, the control centre): you at the top (your picture or initial, your name, the
 * system; or `title`, `subtitle` and a `badgeIcon` instead), the pages in their groups with a hairline between
 * groups, `extras` and Collapse at the bottom. The open page: its icon on an accent squircle and its name in
 * accent, on a neutral row. Collapse (icons only) is kept for next time in `stateFile`; `narrow` shows icons only
 * too, without changing it. `collapsible: false` leaves Collapse out (the welcome window).
 *   pages: [{ name, icon, iconRotation?, group? }]
 */
Rectangle {
    id: nav
    // In a glass window (`glass: true`: Settings, the control centre): in a well on the glass
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    // Settings' glass (`titledWells`): straight on the glass, the open page marked by an accent bar (NavRow.marked)
    readonly property bool titled: glass && (QsWindow.window?.titledWells ?? Window.window?.titledWells ?? false)
    // The control centre's (`litCapsules`): the list in a glass capsule, its rows round, the open one lit (NavRow.lit)
    readonly property bool lit: glass && (QsWindow.window?.litCapsules ?? Window.window?.litCapsules ?? false)
    required property var pages
    required property int currentPage
    required property string stateFile
    property bool narrow: false
    property real expandedWidth: 236
    property string title: SystemInfo.username
    property string subtitle: SystemInfo.distroName.replace(/\s*\(.*\)$/, "") // "Fedora Linux 44", not the edition
    property string badgeIcon: "" // Shown in the circle instead of your picture
    property bool collapsible: true
    default property alias extras: extraColumn.data
    readonly property bool collapsed: collapsible && (navState.value.navCollapsed ?? false)
    readonly property bool expanded: !collapsed && !narrow
    signal pageChosen(int index)
    color: glass ? "transparent" : Appearance.m3colors.m3surfaceContainerLow
    radius: Appearance.rounding.windowRounding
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

    Rectangle { // Lit: a glass capsule
        visible: nav.lit
        anchors.fill: parent
        radius: nav.expanded ? 26 : width / 2
        color: Qt.rgba(1, 1, 1, 0.04)
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.1) }
    }
    GlassWell { // With glass: the list in a well (not in Settings', where it's straight on the glass)
        visible: nav.glass && !nav.titled && !nav.lit
        anchors.fill: parent
        radius: nav.radius
    }
    ColumnLayout {
        anchors { fill: parent; margins: 10 }
        spacing: 2

        RowLayout { // You
            Layout.fillWidth: true
            Layout.leftMargin: nav.expanded ? 4 : 0
            Layout.alignment: nav.expanded ? Qt.AlignLeft : Qt.AlignHCenter
            Layout.topMargin: 4
            Layout.bottomMargin: 14
            spacing: 12
            Avatar {
                icon: nav.badgeIcon
                tooltipBeside: true
            }
            ColumnLayout {
                visible: nav.expanded
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    text: nav.title
                    font.family: Appearance.font.family.expressive
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    text: nav.subtitle
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: nav.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
            }
        }

        Repeater {
            model: nav.pages
            delegate: ColumnLayout {
                id: entry
                required property int index
                required property var modelData
                readonly property bool startsGroup: index > 0 && nav.pages[index - 1].group !== modelData.group
                Layout.fillWidth: true
                spacing: 2
                Hairline { // Between groups
                    visible: entry.startsGroup
                    Layout.topMargin: 6
                }
                NavRow {
                    Layout.fillWidth: true
                    expanded: nav.expanded
                    marked: nav.titled
                    lit: nav.lit
                    symbol: entry.modelData.icon
                    symbolRotation: entry.modelData.iconRotation || 0
                    text: entry.modelData.name
                    toggled: nav.currentPage === entry.index
                    onClicked: nav.pageChosen(entry.index)
                }
            }
        }
        Item { Layout.fillHeight: true }
        Hairline { visible: nav.collapsible || extraColumn.visible }
        ColumnLayout {
            id: extraColumn
            Layout.fillWidth: true
            visible: children.length > 0
            spacing: 2
        }
        NavRow {
            visible: nav.collapsible
            Layout.fillWidth: true
            expanded: nav.expanded
            marked: nav.titled
            lit: nav.lit
            symbol: nav.expanded ? "left_panel_close" : "left_panel_open"
            text: nav.expanded ? Translation.tr("Collapse") : Translation.tr("Expand")
            onClicked: navState.commit(Object.assign({}, navState.value, { navCollapsed: !nav.collapsed }))
        }
    }
}
