import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Widgets

/**
 * The grid's tag filter: a panel growing up out of the launcher (LauncherTopPanel) from the Tags button at the
 * search's end. One strip of joined banners in a glass well (2 px apart, round only at its ends), All games first,
 * each the art of its games (TagArt: up to three, slanted slices). The one showing (GameLauncherService.selectedTag;
 * All games when none) is open: wide, washed faintly in the accent, with Showing on a solid glowing disc, its games
 * named, their covers, and for a tag Clear and the bin as a joined pair. The rest are slim, the name and how many. Counts and games are what the grid would show (filterGames: the launcher and Show kept). Picking
 * one opens it, and the panel stays out; the Tags button, or Esc, closes it. The bin (on the one you're over or the
 * open one) takes the tag off every game, on a second click. ←/→ move, Enter picks, Delete (twice) removes.
 * More than fit scroll sideways.
 */
LauncherTopPanel {
    id: root
    readonly property real slimWidth: 136
    readonly property real openWidth: 384
    readonly property real bannerHeight: 124
    panelWidth: row.implicitWidth + 56
    panelHeight: bannerHeight + 56
    onShownChanged: if (shown) {
        currentIndex = Math.max(0, entries.indexOf(GameLauncherService.selectedTag));
        keyboardNav = false;
        keys.forceActiveFocus();
        Qt.callLater(() => ensureVisible(currentIndex));
    }

    readonly property var entries: [""].concat(GameLauncherService.allTags) // "": All games
    // Each entry's games, as the grid would show them, played last first (the art and covers are the first three)
    readonly property var info: {
        const _ = [GameLauncherService.favoritesRevision, GameLauncherService.completedGamesRevision, GameLauncherService.tagsRevision];
        const launcher = GameLauncherService.selectedLauncher, show = GameLauncherService.showOnly;
        const out = {};
        for (const tag of root.entries) {
            const games = GameLauncherService.filterGames(launcher, show, tag).slice()
                .sort((a, b) => (b.lastPlayed || 0) - (a.lastPlayed || 0));
            // The first three with banner art (else covers), and the first three covers
            const arts = [], covers = [];
            for (const g of games) {
                if (arts.length < 3) { const a = GameLauncherService.bannerArt(g); if (a) arts.push(a); }
                if (covers.length < 3) { const c = GameLauncherService.localArt(g, "boxArt"); if (c) covers.push(c); }
                if (arts.length === 3 && covers.length === 3) break;
            }
            out[tag] = { games: games, arts: arts.length > 0 ? arts : covers, covers: covers };
        }
        return out;
    }
    function gamesText(n) { return n === 1 ? Translation.tr("1 game") : Translation.tr("%1 games").arg(n); }
    function namesText(games) {
        const names = games.slice(0, 3).map(g => g.name).join(", ");
        return games.length > 3 ? Translation.tr("%1 and %2 more").arg(names).arg(games.length - 3) : names;
    }

    property int currentIndex: 0
    // The keyboard's banner is only marked after a key press; the mouse lights the one it's over
    property bool keyboardNav: false
    // A first press of the bin (or Delete) arms it; a second, within a few seconds, removes the tag
    property string armedTag: ""
    Timer { id: disarm; interval: 3000; onTriggered: root.armedTag = "" }
    function remove(tag) {
        if (!tag) return;
        if (root.armedTag === tag) { root.armedTag = ""; GameLauncherService.removeTagEverywhere(tag); }
        else { root.armedTag = tag; disarm.restart(); }
    }
    function pick(tag) {
        GameLauncherService.selectedTag = tag;
        root.armedTag = "";
    }
    function moveTo(i) {
        root.currentIndex = Math.max(0, Math.min(root.entries.length - 1, i));
        root.keyboardNav = true;
        if (root.armedTag !== root.entries[root.currentIndex]) root.armedTag = "";
        ensureVisible(root.currentIndex);
    }
    function ensureVisible(i) {
        const item = banners.itemAt(i);
        if (!item) return;
        if (item.x < flick.contentX) flick.contentX = item.x;
        else if (item.x + item.width > flick.contentX + flick.width) flick.contentX = item.x + item.width - flick.width;
    }

    Item { // Takes the keys while it's open (the search bar has them otherwise)
        id: keys
        focus: true
        Keys.onPressed: event => {
            const i = root.currentIndex;
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Left) root.moveTo(i + (event.key === Qt.Key_Right ? 1 : -1));
            else if (event.key === Qt.Key_Home || event.key === Qt.Key_End) root.moveTo(event.key === Qt.Key_Home ? 0 : root.entries.length - 1);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.pick(root.entries[i] ?? "");
            else if (event.key === Qt.Key_Delete) { root.keyboardNav = true; root.remove(root.entries[i]); }
            else if (event.key === Qt.Key_Escape) root.closeRequested();
            else return;
            event.accepted = true;
        }
    }

    // No header and no close: the Tags button that opened it closes it, as Esc does

    // A dark piece on the art (Clear, the bin): round at the pair's ends, 5 px where they meet
    component ArtButton: RippleButton {
        id: gb
        property string iconName
        property bool danger: false
        property bool roundLeft: true
        property bool roundRight: true
        implicitWidth: 32; implicitHeight: 30
        padding: 0
        horizontalPadding: 0 // The style adds 2 to padding at the sides
        focusPolicy: Qt.NoFocus
        buttonRadius: height / 2
        buttonRadiusLeft: roundLeft ? -1 : 5
        buttonRadiusRight: roundRight ? -1 : 5
        colBackground: danger ? Appearance.colors.colLayer3Error : ColorUtils.transparentize("black", 0.45)
        colBackgroundHover: danger ? Appearance.colors.colLayer3ErrorHover : ColorUtils.transparentize("black", 0.25)
        colRipple: ColorUtils.transparentize(danger ? Appearance.colors.colError : "white", 0.7)
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: gb.iconName
                iconSize: 16
                color: gb.danger ? Appearance.colors.colError : Appearance.colors.colOnArt
            }
        }
    }

    GlassWell {
        anchors { fill: parent; margins: 14 }
    }
    Flickable {
        id: flick
        anchors { fill: parent; margins: 28 }
        contentWidth: row.implicitWidth
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Behavior on contentX { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Row {
            id: row
            spacing: 2 // Joined
            Repeater {
                id: banners
                model: root.entries
                Item {
                    id: cell
                    required property string modelData
                    required property int index
                    readonly property bool all: modelData === ""
                    readonly property var entry: root.info[modelData] ?? { games: [], arts: [], covers: [] }
                    readonly property bool open: GameLauncherService.selectedTag === modelData
                    readonly property bool lit: hover.hovered || (root.keyboardNav && root.currentIndex === index)
                    readonly property bool armed: !all && root.armedTag === modelData
                    readonly property real radiusLeft: index === 0 ? 18 : 5 // Round only at the strip's ends
                    readonly property real radiusRight: index === root.entries.length - 1 ? 18 : 5
                    width: open ? root.openWidth : root.slimWidth
                    height: root.bannerHeight
                    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                    HoverHandler {
                        id: hover
                        cursorShape: cell.open ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onHoveredChanged: if (hovered && root.settled) { root.currentIndex = cell.index; root.keyboardNav = false; }
                    }
                    TapHandler { onTapped: if (!cell.open) root.pick(cell.modelData) }

                    TagArt {
                        anchors.fill: parent
                        arts: cell.entry.arts
                        radiusLeft: cell.radiusLeft
                        radiusRight: cell.radiusRight
                        washed: cell.open
                        // Lighter while lit: more of the art shows
                        shadeLeft: cell.open ? 0.8 : (cell.lit ? 0.6 : 0.75)
                        shadeRight: cell.open ? 0.3 : (cell.lit ? 0.15 : 0.35)
                    }
                    MaterialSymbol { // No art at all
                        anchors.centerIn: parent
                        visible: cell.entry.arts.length === 0
                        text: cell.all ? "apps" : "sell"
                        iconSize: 28
                        color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.6)
                    }

                    // ── Slim: the name and how many, bottom left ──
                    Column {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
                        visible: !cell.open
                        opacity: cell.open ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                        spacing: 2
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: cell.all ? Translation.tr("All games") : cell.modelData
                            font.pixelSize: Appearance.font.pixelSize.large
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnArt
                        }
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: cell.armed ? Translation.tr("Click again to remove") : root.gamesText(cell.entry.games.length)
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            font.weight: cell.armed ? Font.DemiBold : Font.Normal
                            color: cell.armed ? Appearance.colors.colArtError : ColorUtils.transparentize(Appearance.colors.colOnArt, 0.3)
                        }
                    }

                    // ── Open: Showing, the name with its games named, their covers, Clear and the bin ──
                    Item {
                        anchors.fill: parent
                        visible: opacity > 0
                        opacity: cell.open ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        Rectangle { // Showing, top left: a dark pill, the check on a solid disc with a glow (in use)
                            x: 12; y: 10
                            width: showingRow.implicitWidth + 14; height: 28
                            radius: height / 2
                            color: ColorUtils.transparentize("black", 0.45)
                            Row {
                                id: showingRow
                                x: 4; anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Item {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20; height: 20
                                    Rectangle { anchors.centerIn: parent; width: 25; height: 25; radius: width / 2; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) }
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        color: Appearance.colors.colPrimary
                                        MaterialSymbol { anchors.centerIn: parent; text: "check"; iconSize: 14; fill: 1; color: Appearance.colors.colOnPrimary }
                                    }
                                }
                                StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Showing"); font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.DemiBold; color: Appearance.colors.colOnArt }
                            }
                        }
                        Column {
                            anchors { left: parent.left; leftMargin: 16; right: covers.left; rightMargin: 12; bottom: parent.bottom; bottomMargin: 14 }
                            spacing: 2
                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: cell.all ? Translation.tr("All games") : cell.modelData
                                font.pixelSize: Appearance.font.pixelSize.title
                                font.weight: Font.DemiBold
                                color: ColorUtils.mix(Appearance.colors.colArtAccent, Appearance.colors.colOnArt, 0.35) // The accent's light
                            }
                            StyledText { // Two lines at most: the names wrap under the count
                                width: parent.width
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                text: cell.armed ? Translation.tr("Click again to remove")
                                    : root.gamesText(cell.entry.games.length) + (cell.entry.games.length > 0 ? " · " + root.namesText(cell.entry.games) : "")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: cell.armed ? Font.DemiBold : Font.Normal
                                color: cell.armed ? Appearance.colors.colArtError : ColorUtils.transparentize(Appearance.colors.colOnArt, 0.25)
                            }
                        }
                        Row { // The covers, right
                            id: covers
                            anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 14 }
                            spacing: 6
                            Repeater {
                                model: cell.entry.covers
                                ClippingRectangle {
                                    id: cover
                                    required property string modelData
                                    width: 46; height: 69
                                    radius: 8
                                    color: Appearance.colors.colLayer2
                                    StyledImage {
                                        anchors.fill: parent
                                        source: cover.modelData.startsWith("/") ? "file://" + cover.modelData : cover.modelData
                                        fillMode: Image.PreserveAspectCrop
                                        sourceSize: Qt.size(126, 168)
                                    }
                                }
                            }
                        }
                    }

                    // The buttons, top right, joined: Clear on the open one (a tag), the bin on it and on the one you're over
                    Row {
                        anchors { right: parent.right; top: parent.top; margins: 10 }
                        spacing: 2
                        ArtButton {
                            id: clearButton
                            visible: cell.open && !cell.all
                            roundRight: false
                            iconName: "close"
                            onClicked: root.pick("")
                            StyledToolTip { text: Translation.tr("Show every game") }
                        }
                        ArtButton {
                            visible: !cell.all && (cell.open || cell.lit || cell.armed)
                            roundLeft: !clearButton.visible
                            iconName: cell.armed ? "delete_forever" : "delete"
                            danger: cell.armed || hovered
                            onClicked: root.remove(cell.modelData)
                            StyledToolTip { text: cell.armed ? Translation.tr("Click again to remove") : Translation.tr("Remove from every game") }
                        }
                    }

                    Rectangle { // The rim: fine (the open one is washed instead)
                        anchors.fill: parent
                        topLeftRadius: cell.radiusLeft; bottomLeftRadius: cell.radiusLeft
                        topRightRadius: cell.radiusRight; bottomRightRadius: cell.radiusRight
                        color: "transparent"
                        border { width: 1; color: ColorUtils.transparentize("white", 0.86) }
                    }
                    Rectangle { // The keyboard's: a faint edge
                        anchors { fill: parent; margins: -3 }
                        visible: root.keyboardNav && root.currentIndex === cell.index
                        topLeftRadius: cell.radiusLeft + 3; bottomLeftRadius: topLeftRadius
                        topRightRadius: cell.radiusRight + 3; bottomRightRadius: topRightRadius
                        color: "transparent"
                        border { width: 2; color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.5) }
                    }
                }
            }
            Item { // No tags yet: a quiet card beside All games
                visible: root.entries.length === 1
                width: 240; height: root.bannerHeight
                Rectangle {
                    anchors.fill: parent
                    radius: 18
                    color: Appearance.ink(0.03)
                    border { width: 1; color: Appearance.ink(0.09) }
                }
                Column {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 }
                    spacing: 4
                    MaterialSymbol { text: "sell"; iconSize: 22; color: Appearance.colors.colSubtext }
                    StyledText { text: Translation.tr("No tags yet"); font.weight: Font.DemiBold; color: Appearance.colors.colInk }
                    StyledText {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: Translation.tr("Tag games from their page (the tag button under Play)")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
    }
}
