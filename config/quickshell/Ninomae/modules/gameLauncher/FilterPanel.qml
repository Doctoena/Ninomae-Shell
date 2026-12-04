import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * The grid's Filter: a panel growing up out of the launcher (LauncherTopPanel) from the search's Filter button,
 * as Tags does from its own. Which launcher's games show and how they're sorted, as two groups of tiles (F2) in a
 * glass well, the chosen one lit. Picking one applies it at once and leaves the panel open; Filter again, or Esc,
 * closes it. Tags aren't here: they have their own button and panel.
 */
LauncherTopPanel {
    id: root
    panelWidth: groups.implicitWidth + 56
    panelHeight: groups.implicitHeight + 56
    onShownChanged: if (shown) keys.forceActiveFocus()

    Item { // Takes the keys while it's open (the search bar has them otherwise)
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) { root.closeRequested(); event.accepted = true; }
        }
    }

    // No header and no close: the toolbar's Filter button that opened it closes it, as Esc does

    GlassWell {
        anchors { fill: parent; margins: 14 }
    }
    Row {
        id: groups
        anchors.centerIn: parent
        spacing: 16
        FilterGroup {
            title: Translation.tr("Launcher")
            current: GameLauncherService.selectedLauncher
            options: [
                { value: "all", icon: "apps", label: Translation.tr("All") },
                { value: "steam", icon: "cloud", label: Translation.tr("Steam") },
                { value: "lutris", icon: "sports_esports", label: Translation.tr("Lutris") }
            ]
            onPicked: value => GameLauncherService.selectedLauncher = value
        }
        Rectangle { // Hairline between the groups
            anchors.bottom: parent.bottom
            width: 1
            height: parent.height - 4
            color: Appearance.ink(0.08)
        }
        FilterGroup {
            title: Translation.tr("Sort")
            current: GameLauncherService.sortOrder
            options: [
                { value: "recency", icon: "schedule", label: Translation.tr("Recent") },
                { value: "favorites", icon: "star", label: Translation.tr("Favorites") },
                { value: "playtime", icon: "timer", label: Translation.tr("Most played") },
                { value: "completed", icon: "check_circle", label: Translation.tr("Completed") }
            ]
            onPicked: value => GameLauncherService.sortOrder = value
        }
    }
}
