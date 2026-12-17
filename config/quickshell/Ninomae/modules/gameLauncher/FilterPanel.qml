import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * The grid's Filter: a panel growing up out of the launcher (LauncherTopPanel) from the search's Filter button,
 * as Tags does from its own. Three groups in a glass well, each a stack of joined rows (FilterGroup): Launcher and
 * Show with how many games each would show (the tag kept, the search left out: GameLauncherService.countGames, the
 * grid's own rules), Order with an icon for each way. Under them one piece says what the grid is showing, in words,
 * with Reset joined on as its end (tinted while there's something to reset, dim at the defaults). Picking applies at once and leaves the panel open; Filter again, or Esc,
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

    GlassWell {
        anchors { fill: parent; margins: 14 }
    }
    Column {
        id: content
        anchors.centerIn: parent
        spacing: 14
        Row {
            id: groups
            spacing: 22 // The gaps part the groups: no hairlines
            FilterGroup {
                title: Translation.tr("Launcher")
                current: root.launcher
                defaultValue: "all"
                options: [
                    { value: "all", icon: "apps", label: Translation.tr("All"), count: root.count("launcher", "all") },
                    { value: "steam", icon: "cloud", label: "Steam", count: root.count("launcher", "steam") },
                    { value: "lutris", icon: "sports_esports", label: "Lutris", count: root.count("launcher", "lutris") }
                ]
                onPicked: value => GameLauncherService.selectedLauncher = value
            }
            FilterGroup {
                title: Translation.tr("Show")
                current: root.show
                defaultValue: "all"
                options: [
                    { value: "all", icon: "grid_view", label: Translation.tr("Every game"), count: root.count("show", "all") },
                    { value: "favorites", icon: "star", label: Translation.tr("Favorites"), count: root.count("show", "favorites") },
                    { value: "completed", icon: "check_circle", label: Translation.tr("Completed"), count: root.count("show", "completed") }
                ]
                onPicked: value => GameLauncherService.showOnly = value
            }
            FilterGroup {
                title: Translation.tr("Order")
                current: root.order
                defaultValue: "recency"
                options: [
                    { value: "recency", icon: "schedule", label: Translation.tr("Recent"), end: "history", hint: Translation.tr("Last played first") },
                    { value: "playtime", icon: "timer", label: Translation.tr("Most played"), end: "trending_down", hint: Translation.tr("Most hours first") },
                    { value: "name", icon: "sort_by_alpha", label: Translation.tr("A–Z"), end: "arrow_downward", hint: Translation.tr("By name") }
                ]
                onPicked: value => GameLauncherService.sortOrder = value
            }
        }
        Row { // What the grid is showing, in one plain piece, with Reset joined on as its round end
            width: groups.width
            spacing: 2
            Rectangle {
                width: parent.width - reset.width - parent.spacing
                height: 40
                topLeftRadius: height / 2; bottomLeftRadius: height / 2
                topRightRadius: 5; bottomRightRadius: 5
                color: Appearance.ink(0.045)
                border { width: 1; color: Appearance.ink(0.07) }
                Rectangle { // Its icon on a disc
                    id: summaryDisc
                    x: 6; anchors.verticalCenter: parent.verticalCenter
                    width: 28; height: 28; radius: 14
                    color: Appearance.ink(0.08)
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "filter_list"
                        iconSize: 16
                        color: Appearance.colors.colSubtext
                    }
                }
                StyledText {
                    anchors { left: summaryDisc.right; leftMargin: 10; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: root.summary
                    color: Appearance.colors.colSubtext
                }
            }
            RippleButton {
                id: reset
                implicitWidth: resetRow.implicitWidth + 22
                implicitHeight: 40
                padding: 0
                horizontalPadding: 0 // The style adds 2 to padding at the sides
                enabled: !root.atDefault
                opacity: 1 // Dim by its colours at the defaults, not faded
                buttonRadius: height / 2
                buttonRadiusLeft: 5
                colBackground: "transparent" // The piece draws it
                colBackgroundHover: "transparent"
                colRipple: Appearance.colors.colLayer3Active
                onClicked: {
                    GameLauncherService.selectedLauncher = "all";
                    GameLauncherService.showOnly = "all";
                    GameLauncherService.sortOrder = "recency";
                }
                contentItem: Item {
                    Rectangle { // Tinted while there's something to reset
                        anchors.fill: parent
                        topLeftRadius: 5; bottomLeftRadius: 5
                        topRightRadius: height / 2; bottomRightRadius: height / 2
                        color: root.atDefault ? Appearance.ink(0.03)
                            : ColorUtils.transparentize(Appearance.colors.colPrimary, reset.hovered ? 0.74 : 0.8)
                        border { width: root.atDefault ? 1 : 0; color: Appearance.ink(0.06) }
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }
                    Row {
                        id: resetRow
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: root.atDefault ? Appearance.ink(0.05) : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "restart_alt"
                                iconSize: 16
                                color: root.atDefault ? Appearance.colors.colSubtext : Appearance.colors.colPrimary
                            }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("Reset")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.Medium
                            color: root.atDefault ? Appearance.colors.colSubtext : Appearance.colors.colPrimary
                        }
                    }
                }
            }
        }
    }
}
