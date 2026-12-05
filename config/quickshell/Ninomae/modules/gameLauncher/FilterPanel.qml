import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * The grid's Filter: a panel growing up out of the launcher (LauncherTopPanel) from the search's Filter button,
 * as Tags does from its own. Three groups of capsule rows in a glass well (F6c): Launcher and Show with how many
 * games each would show (the tag kept, the search left out: GameLauncherService.countGames, the grid's own rules),
 * Order with what each means. Under them a line says what the grid is showing, in words, with Reset at its end
 * (dim while everything's at its default). Picking applies at once and leaves the panel open; Filter again, or Esc,
 * closes it. Tags aren't here: they have their own button and panel.
 */
LauncherTopPanel {
    id: root
    panelWidth: content.implicitWidth + 56
    panelHeight: content.implicitHeight + 56
    onShownChanged: if (shown) keys.forceActiveFocus()

    Item { // Takes the keys while it's open (the search bar has them otherwise)
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) { root.closeRequested(); event.accepted = true; }
        }
    }

    // No header and no close: the toolbar's Filter button that opened it closes it, as Esc does

    readonly property string launcher: GameLauncherService.selectedLauncher
    readonly property string show: GameLauncherService.showOnly
    readonly property string order: GameLauncherService.sortOrder
    readonly property bool atDefault: launcher === "all" && show === "all" && order === "recency"
    // Counts for each choice, worked out only while the panel's out. The stores change in place, so their
    // revisions are what tells the binding to count again
    readonly property var counts: {
        if (!root.shown) return null;
        const _ = [GameLauncherService.favoritesRevision, GameLauncherService.completedGamesRevision, GameLauncherService.tagsRevision];
        const out = { launcher: {}, show: {} };
        for (const l of ["all", "steam", "lutris"]) out.launcher[l] = GameLauncherService.countGames(l, root.show);
        for (const s of ["all", "favorites", "completed"]) out.show[s] = GameLauncherService.countGames(root.launcher, s);
        return out;
    }
    function count(group, value) { return root.counts ? String(root.counts[group][value]) : ""; }

    // What the grid is showing, in words: "Showing 6 games from every launcher, last played first"
    readonly property string summary: {
        const n = GameLauncherService.filteredGames.length;
        const what = root.show === "favorites" ? (n === 1 ? Translation.tr("favorite") : Translation.tr("favorites"))
            : root.show === "completed" ? (n === 1 ? Translation.tr("completed game") : Translation.tr("completed games"))
            : (n === 1 ? Translation.tr("game") : Translation.tr("games"));
        const from = root.launcher === "all" ? Translation.tr("from every launcher")
            : Translation.tr("from %1").arg(root.launcher === "steam" ? "Steam" : "Lutris");
        const bits = [from];
        if (GameLauncherService.selectedTag !== "") bits.push(Translation.tr("tagged “%1”").arg(GameLauncherService.selectedTag));
        if (GameLauncherService.searchQuery !== "") bits.push(Translation.tr("matching “%1”").arg(GameLauncherService.searchQuery));
        bits.push(root.order === "playtime" ? Translation.tr("most played first")
            : root.order === "name" ? Translation.tr("by name") : Translation.tr("last played first"));
        return Translation.tr("Showing <b><font color='%1'>%2 %3</font></b> %4")
            .arg(Appearance.colors.colInk).arg(n).arg(what).arg(bits.join(", "));
    }

    component Hairline: Rectangle { // Between the groups
        anchors.bottom: parent.bottom
        width: 1
        height: parent.height - 4
        color: Appearance.ink(0.08)
    }

    GlassWell {
        anchors { fill: parent; margins: 14 }
    }
    Column {
        id: content
        anchors.centerIn: parent
        spacing: 14
        Row {
            id: groups
            spacing: 14
            FilterGroup {
                title: Translation.tr("Launcher")
                current: root.launcher
                options: [
                    { value: "all", icon: "apps", label: Translation.tr("All"), count: root.count("launcher", "all") },
                    { value: "steam", icon: "cloud", label: "Steam", count: root.count("launcher", "steam") },
                    { value: "lutris", icon: "sports_esports", label: "Lutris", count: root.count("launcher", "lutris") }
                ]
                onPicked: value => GameLauncherService.selectedLauncher = value
            }
            Hairline {}
            FilterGroup {
                title: Translation.tr("Show")
                current: root.show
                options: [
                    { value: "all", icon: "grid_view", label: Translation.tr("Every game"), count: root.count("show", "all") },
                    { value: "favorites", icon: "star", label: Translation.tr("Favorites"), count: root.count("show", "favorites") },
                    { value: "completed", icon: "check_circle", label: Translation.tr("Completed"), count: root.count("show", "completed") }
                ]
                onPicked: value => GameLauncherService.showOnly = value
            }
            Hairline {}
            FilterGroup {
                title: Translation.tr("Order")
                current: root.order
                options: [
                    { value: "recency", icon: "schedule", label: Translation.tr("Recent"), hint: Translation.tr("last played") },
                    { value: "playtime", icon: "timer", label: Translation.tr("Most played"), hint: Translation.tr("most hours") },
                    { value: "name", icon: "sort_by_alpha", label: Translation.tr("A–Z"), hint: Translation.tr("by name") }
                ]
                onPicked: value => GameLauncherService.sortOrder = value
            }
        }
        Item { // The summary line and Reset: its middle 22 below the hairline and 22 above the well's edge (14 of it under this)
            width: groups.width
            height: 30
            Rectangle {
                width: parent.width
                height: 1
                color: Appearance.ink(0.08)
            }
            Row {
                anchors { left: parent.left; leftMargin: 6; right: reset.left; rightMargin: 12; verticalCenter: parent.verticalCenter; verticalCenterOffset: 4 }
                spacing: 8
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "filter_list"
                    iconSize: 17
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 25
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: root.summary
                    color: Appearance.colors.colSubtext
                }
            }
            RippleButton {
                id: reset
                anchors { right: parent.right; verticalCenter: parent.verticalCenter; verticalCenterOffset: 4 }
                implicitWidth: resetRow.implicitWidth + 28
                implicitHeight: 30
                padding: 0
                buttonRadius: height / 2
                enabled: !root.atDefault
                opacity: enabled ? 1 : 0.45
                colBackground: Appearance.ink(0.05)
                colBackgroundHover: Appearance.ink(0.1)
                colRipple: Appearance.colors.colLayer3Active
                onClicked: {
                    GameLauncherService.selectedLauncher = "all";
                    GameLauncherService.showOnly = "all";
                    GameLauncherService.sortOrder = "recency";
                }
                contentItem: Item {
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: "transparent"
                        border { width: 1; color: Appearance.ink(0.1) }
                    }
                    Row {
                        id: resetRow
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "restart_alt"
                            iconSize: 16
                            color: Appearance.colors.colInk
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("Reset")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colInk
                        }
                    }
                }
            }
        }
    }
}
