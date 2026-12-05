import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

/**
 * Add a game: any installed app (a Flatpak, an AppImage with a desktop entry, an emulator) into the
 * library, as Steam's "Add a non-Steam game" does. A panel growing up out of the launcher
 * (LauncherTopPanel) from the toolbar's Add button (A7). Across the top, the chosen app on its banner art: its
 * cover ringed in the accent (else its icon), its logo (else its name), what it is as chips, and at the right Add to
 * library (a lit capsule built like the game page's Play; art from SteamGridDB, fetched when there's a key, kept in
 * the cache). One that's in shows its own art, time played, its page and a bin. Under it the search, then Games and
 * Apps as two columns of slim rows, each scrolling on its own: Flatpak as a dim word, In your library as a green
 * chip, the chosen row lit with Add. Steam and Lutris, and their game shortcuts, are left out (those games are in
 * already). Adding keeps the panel open to add more (art comes with it, GameLauncherService.addCustomGame).
 * ↑/↓ move, Tab (or ←/→ while the search is empty) goes to the other side, Enter adds (or opens), Delete (twice)
 * takes one out, Esc closes.
 */
LauncherTopPanel {
    id: root
    panelWidth: 1100
    panelHeight: 500
    clipContent: true
    signal openGame(var game)
    onShownChanged: if (shown) {
        search.text = "";
        side = 0;
        for (const l of [gameList, appList]) { l.currentIndex = 0; l.positionViewAtBeginning(); }
        armedId = "";
        search.forceActiveFocus();
        wantArt();
        // Previews not looked at for a month go (a banner is often several MB)
        Quickshell.execDetached(["find", GameLauncherService.sgdbPreviewDir, "-type", "f", "-mtime", "+30", "-delete"]);
    }

    // Apps that can be added: shown, with a command, and not Steam, Lutris or a shortcut into them
    readonly property var apps: {
        const added = {};
        for (const c of GameLauncherService.customGames) added[c.name] = c.id;
        const out = [];
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay || !e.command || e.command.length === 0) continue;
            const exec = e.command.join(" ");
            if (/steam:\/\/rungameid|lutris:rungame|^steam( |$)|\/steam( |$)/.test(exec)) continue;
            if (/^(net\.lutris\.Lutris|lutris|steam)(\.desktop)?$/.test(e.id)) continue;
            out.push({ entry: e, name: e.name, icon: e.icon ?? "", isGame: (e.categories ?? []).includes("Game"),
                       customId: added[e.name] ?? "", flatpak: /(^|\/)flatpak run/.test(exec) });
        }
        return out.sort((a, b) => (b.isGame - a.isGame) || a.name.localeCompare(b.name));
    }
    readonly property var matches: { // The apps the search matches
        const q = search.text.trim().toLowerCase();
        return q === "" ? apps : apps.filter(a => a.name.toLowerCase().includes(q));
    }
    readonly property var split: { // The matches as [games, apps], in one pass
        const games = [], others = [];
        for (const a of matches) (a.isGame ? games : others).push(a);
        return [games, others];
    }
    // The chosen app: on the Games side (0) or Apps (1); an empty side hands over to the other
    property int side: 0
    readonly property int shownSide: split[side].length > 0 ? side : 1 - side
    readonly property var current: split[shownSide][(shownSide === 0 ? gameList : appList).currentIndex] ?? null
    function choose(s, index) {
        root.side = s;
        (s === 0 ? gameList : appList).currentIndex = index;
    }
    function step(by) { // ↑/↓ on the chosen side, kept in view
        const l = root.shownSide === 0 ? gameList : appList;
        l.currentIndex = Math.max(0, Math.min(l.count - 1, l.currentIndex + by));
        l.positionViewAtIndex(l.currentIndex, ListView.Contain);
    }
    function switchSide() { // Tab, or ←/→ with an empty search: the other side, its chosen row in view
        root.side = 1 - root.shownSide;
        const l = root.shownSide === 0 ? gameList : appList;
        l.positionViewAtIndex(l.currentIndex, ListView.Contain);
    }
    readonly property var currentGame: current?.customId ? (GameLauncherService.gamesById[current.customId] ?? null) : null

    function add(app) {
        if (!app || app.customId) return;
        GameLauncherService.addCustomGame({ id: app.entry.id, name: app.entry.name, command: Array.from(app.entry.command),
                                            icon: app.entry.icon, workingDirectory: app.entry.workingDirectory });
    }
    function open(app) { // In already: its page
        const game = app?.customId ? GameLauncherService.gamesById[app.customId] : null;
        if (game) root.openGame(game);
    }
    // A first press of the bin (or Delete) arms it; a second, within a few seconds, takes the game out
    property string armedId: ""
    Timer { id: disarm; interval: 3000; onTriggered: root.armedId = "" }
    function remove(app) {
        if (!app?.customId) return;
        if (root.armedId === app.customId) { root.armedId = ""; GameLauncherService.removeCustomGame(app.customId); }
        else { root.armedId = app.customId; disarm.restart(); }
    }
    onCurrentChanged: {
        if (armedId !== (current?.customId ?? "")) armedId = "";
        wantArt();
    }
    function wantArt() { // The lit app's art, unless it's in (its own) or was looked up already
        if (!canFetch || !current || current.customId || (current.name in previewArt)) return;
        fetchDelay.interval = current.isGame ? 350 : 1200; // Other apps only once they've been rested on
        fetchDelay.restart();
    }

    // ── SteamGridDB art for the preview: the lit app's, once it has been lit a moment; files kept in the cache
    //    (GameLauncherService.sgdbPreviewDir, by app name), so an app seen before shows at once and isn't looked up
    //    again, and adding it moves them into the game's art instead of fetching them twice ──
    readonly property bool canFetch: GameLauncherService.steamGridDbApiKey.length > 0
    property var previewArt: ({}) // App name → { grid, hero, logo } (empty: nothing found)
    readonly property var art: current?.customId ? {
            grid: GameLauncherService.localArt(currentGame, "boxArt"),
            hero: GameLauncherService.bannerArt(currentGame),
            logo: GameLauncherService.logoArt(currentGame)
        } : (current ? (previewArt[current.name] ?? null) : null)
    Timer {
        id: fetchDelay
        onTriggered: {
            if (!root.current || root.current.customId || (root.current.name in root.previewArt)) return;
            if (artProc.running) { restart(); return; }
            artProc.name = root.current.name;
            root.setArt(root.current.name, null, ""); // Looked up: not again
            // The cached files once a lookup has finished (<slug>.done, also when nothing was found), else the
            // lookup again: one cut off by the panel closing left only some of them (it prints "<kind> <path>" per file)
            artProc.command = ["sh", "-c", '[ -e "$1/$2.done" ] && { ls -- "$1"/"$2"_sgdb_* 2>/dev/null; exit 0; }; '
                               + 'python3 -I "$3" "$4" "$1" "$2" && mkdir -p "$1" && touch "$1/$2.done"', "sgdb-preview",
                               GameLauncherService.sgdbPreviewDir, GameLauncherService.sgdbSlug(root.current.name), Quickshell.shellPath("scripts/game-launcher/sgdb_auto_art.py"), root.current.name];
            artProc.running = true;
        }
    }
    Process {
        id: artProc
        property string name
        environment: ({ SGDB_KEY: GameLauncherService.steamGridDbApiKey }) // Not an argument: any process can read those (ps)
        stdout: SplitParser { // Each file as it lands (a banner can take a while): the cover shows first
            onRead: line => {
                const m = line.match(/(\/\S*_sgdb_(grid|hero|logo)_auto\.\w+)$/);
                if (m) root.setArt(artProc.name, m[2], m[1]);
            }
        }
    }
    function setArt(name, kind, path) {
        const next = Object.assign({}, root.previewArt);
        next[name] = Object.assign({}, next[name] ?? {});
        if (kind) next[name][kind] = path;
        root.previewArt = next;
    }

    // ── The banner: the chosen app on its art, its cover ringed, the logo (else the name), what it is, and at the
    //    right Add to library (one that's in: its page and a bin) ──
    readonly property bool currentIn: !!current?.customId
    readonly property bool hasArt: !!(art?.grid || art?.hero || art?.logo)
    readonly property color inColour: Appearance.readable("#7bd88f") // In your library: green, as Downloads' Ready
    ClippingRectangle {
        id: banner
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
        height: 152
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer1
        Image { // The banner art, shaded so the cover and words sit on it
            anchors.fill: parent
            source: root.art?.hero ? "file://" + root.art.hero : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 1536 // Fixed: the banner doesn't resize
            asynchronous: true
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.15) }
                GradientStop { position: 0.55; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.5) }
                GradientStop { position: 1; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.15) } // Under Add
            }
        }
        Item { // The cover (else the app's icon on a tile), ringed in the accent as the library's pointed-at tile
            id: cover
            x: 18; anchors.verticalCenter: parent.verticalCenter
            width: 84; height: 126
            ClippingRectangle {
                anchors.fill: parent
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                Image {
                    id: coverImage
                    anchors.fill: parent
                    source: root.art?.grid ? "file://" + root.art.grid : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 168
                    asynchronous: true
                }
                IconImage {
                    anchors.centerIn: parent
                    visible: coverImage.status !== Image.Ready
                    implicitSize: 44
                    source: Quickshell.iconPath(root.current?.icon ?? "", "application-x-executable")
                }
            }
            Rectangle {
                anchors { fill: parent; margins: -3 }
                radius: Appearance.rounding.small + 3
                color: "transparent"
                border { width: 2; color: Appearance.colors.colPrimary }
            }
        }
        Column { // The logo (else the name), then what it is
            anchors { left: cover.right; leftMargin: 22; right: actions.left; rightMargin: 20; verticalCenter: parent.verticalCenter }
            spacing: 10
            Image {
                id: logo
                width: Math.min(parent.width, 280); height: 54
                source: root.art?.logo ? "file://" + root.art.logo : ""
                fillMode: Image.PreserveAspectFit
                horizontalAlignment: Image.AlignLeft
                verticalAlignment: Image.AlignBottom
                sourceSize.height: 108 // Fixed: twice the most it's shown at
                asynchronous: true
                visible: status === Image.Ready
            }
            StyledText {
                width: parent.width
                visible: !logo.visible
                elide: Text.ElideRight
                text: root.current?.name ?? ""
                font.pixelSize: Appearance.font.pixelSize.title; font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            Row { // What it is as chips: Game, Flatpak; or In your library (lit green) and the time played
                spacing: 6
                Repeater {
                    model: {
                        if (!root.current) return [];
                        if (root.currentIn) {
                            const min = root.currentGame?.playtime ?? 0;
                            return [{ icon: "check_circle", text: Translation.tr("In your library"), lit: true },
                                    min > 0 ? { icon: "schedule", text: min >= 60 ? Translation.tr("%1h played").arg(Math.round(min / 60)) : Translation.tr("%1m played").arg(min) } : null].filter(c => c);
                        }
                        return [root.current.isGame ? { icon: "sports_esports", text: Translation.tr("Game") } : { icon: "apps", text: Translation.tr("App") },
                                root.current.flatpak ? { icon: "deployed_code", text: "Flatpak" } : null].filter(c => c);
                    }
                    Item {
                        id: factChip
                        required property var modelData
                        width: factRow.implicitWidth + 18; height: 24
                        Rectangle {
                            anchors.fill: parent
                            visible: !factChip.modelData.lit
                            radius: height / 2
                            color: Appearance.recess(0.25)
                            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.88) }
                        }
                        LitCapsule { anchors.fill: parent; visible: !!factChip.modelData.lit; colour: root.inColour; strength: 1.6 }
                        Row {
                            id: factRow
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: factChip.modelData.icon; iconSize: 14; fill: 1
                                color: factChip.modelData.lit ? ColorUtils.mix(root.inColour, Appearance.colors.colInk, 0.4) : Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: factChip.modelData.text
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: factChip.modelData.lit ? Font.DemiBold : Font.Medium
                                color: factChip.modelData.lit ? ColorUtils.mix(root.inColour, Appearance.colors.colInk, 0.5) : Appearance.colors.colOnLayer0
                            }
                        }
                    }
                }
            }
        }
        Row { // At the right: Add to library, or for one that's in, its page and the bin
            id: actions
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            spacing: 8
            RippleButton { // As the game page's Play: the icon on a disc
                id: mainButton
                implicitWidth: Math.max(220, mainText.implicitWidth + 80)
                implicitHeight: 58
                enabled: !!root.current
                padding: 0
                buttonRadius: height / 2
                colBackground: "transparent"
                colBackgroundHover: root.currentIn ? Appearance.ink(0.06) : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.88)
                colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                onClicked: root.currentIn ? root.open(root.current) : root.add(root.current)
                contentItem: Item {
                    Rectangle { // One that's in: glass
                        anchors.fill: parent
                        visible: root.currentIn
                        radius: height / 2
                        color: Appearance.recess(0.3)
                        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.86) }
                    }
                    LitCapsule { anchors.fill: parent; visible: !root.currentIn; strength: mainButton.hovered ? 2.6 : 2.2 }
                    Rectangle { // The disc
                        id: mainDisc
                        x: 7; anchors.verticalCenter: parent.verticalCenter
                        width: 44; height: 44; radius: 22
                        color: root.currentIn ? ColorUtils.transparentize(Appearance.colors.colInk, 0.88) : Appearance.colors.colPrimary
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.currentIn ? "open_in_new" : "library_add"
                            iconSize: 21; fill: 1
                            color: root.currentIn ? Appearance.colors.colOnLayer0 : Appearance.colors.colOnPrimary
                        }
                    }
                    Column {
                        id: mainText
                        anchors { left: mainDisc.right; leftMargin: 11; verticalCenter: parent.verticalCenter }
                        spacing: 1
                        StyledText {
                            text: root.currentIn ? Translation.tr("Open its page") : Translation.tr("Add to library")
                            font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.Bold
                            color: Appearance.colors.colInk
                        }
                        StyledText { // What comes with it: its art (once found), else nothing
                            visible: text !== ""
                            text: root.currentIn ? Translation.tr("Launch options, art, captures")
                                : root.hasArt ? Translation.tr("Its art comes with it") : ""
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: root.currentIn ? Appearance.colors.colSubtext : ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.55)
                        }
                    }
                }
            }
            RippleButton { // Take it out of the library (a second click confirms)
                id: bin
                readonly property bool armed: visible && root.armedId === (root.current?.customId ?? "")
                anchors.verticalCenter: mainButton.verticalCenter
                visible: root.currentIn
                implicitWidth: 44; implicitHeight: 44; padding: 0
                buttonRadius: height / 2
                colBackground: armed ? ColorUtils.transparentize(Appearance.colors.colError, 0.75) : Appearance.recess(0.3)
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colError, armed ? 0.65 : 0.75)
                colRipple: ColorUtils.transparentize(Appearance.colors.colError, 0.6)
                onClicked: root.remove(root.current)
                contentItem: Item {
                    Rectangle { anchors.fill: parent; radius: height / 2; color: "transparent"; border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.86) } }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: bin.armed ? "delete_forever" : "delete"
                        iconSize: 19
                        color: bin.armed || bin.hovered ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                    }
                }
                StyledToolTip { text: bin.armed ? Translation.tr("Click again to take it out") : Translation.tr("Take it out of the library") }
            }
        }
    }
    GlassEdge { anchors.fill: banner; radius: banner.radius }

    // ── Under it, in a well: the search (no header and no close: the toolbar's Add closes it, as Esc does), then
    //    Games and Apps side by side ──
    GlassWell {
        id: listWell
        anchors { left: parent.left; right: parent.right; top: banner.bottom; bottom: parent.bottom; leftMargin: 16; rightMargin: 16; topMargin: 10; bottomMargin: 16 }
    }
    Item { // The search: a lit capsule (brighter while it has the keys)
        id: searchBox
        anchors { left: listWell.left; right: listWell.right; top: listWell.top; margins: 8 }
        height: 40
        LitCapsule { anchors.fill: parent; strength: search.activeFocus ? 1.6 : 1.1 }
        MaterialSymbol {
            id: searchIcon
            anchors { left: parent.left; leftMargin: 15; verticalCenter: parent.verticalCenter }
            text: "search"
            iconSize: 18
            color: Appearance.colors.colPrimary
        }
        ToolbarTextField {
            id: search
            anchors { left: searchIcon.right; leftMargin: 6; right: parent.right; rightMargin: 8; top: parent.top; bottom: parent.bottom }
            padding: 0
            verticalAlignment: TextInput.AlignVCenter
            font.pixelSize: Appearance.font.pixelSize.small
            colBackground: "transparent"
            placeholderText: Translation.tr("Search apps: a Flatpak, an AppImage, an emulator…")
            onTextChanged: { gameList.currentIndex = 0; appList.currentIndex = 0; }
            Keys.onPressed: event => {
                const sideways = event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab
                    || (search.text === "" && (event.key === Qt.Key_Left || event.key === Qt.Key_Right));
                if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) root.step(event.key === Qt.Key_Down ? 1 : -1);
                else if (sideways) root.switchSide();
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (root.currentIn) root.open(root.current);
                    else root.add(root.current);
                } else if (event.key === Qt.Key_Delete && search.text === "") root.remove(root.current);
                else if (event.key === Qt.Key_Escape) root.closeRequested();
                else return;
                event.accepted = true;
            }
        }
    }
    Row {
        id: columns
        anchors { left: listWell.left; right: listWell.right; top: searchBox.bottom; bottom: listWell.bottom; leftMargin: 8; rightMargin: 8; topMargin: 6; bottomMargin: 8 }
        spacing: 14
        AppColumn { id: gameList; side: 0; title: Translation.tr("Games"); apps: root.split[0] }
        Rectangle { // Hairline between them
            width: 1; height: parent.height - 8
            anchors.verticalCenter: parent.verticalCenter
            color: Appearance.ink(0.08)
        }
        AppColumn { id: appList; side: 1; title: Translation.tr("Apps"); apps: root.split[1] }
    }

    // A column of slim one-line rows under its name: the icon, the name, then Flatpak dim, In your library (green), or
    // on the chosen one a lit Add
    component AppColumn: ListView {
        id: column
        property int side
        property string title
        property var apps: []
        width: (columns.width - columns.spacing * 2 - 1) / 2
        height: columns.height
        clip: true
        // Its edges fade into the well while there's more to scroll to (only then: a list that fits needs no layer)
        layer.enabled: !(atYBeginning && atYEnd)
        layer.effect: ScrollFadeMask { topActive: !column.atYBeginning; bottomActive: !column.atYEnd }
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0
        model: apps
        header: Item {
            width: column.width; height: 28
            StyledText {
                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                text: column.title
                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                color: Appearance.colors.colPrimary
            }
        }
        footer: StyledText { // Nothing in it, while the other column has some (nothing at all: the empty state)
            visible: column.count === 0 && root.matches.length > 0
            width: column.width
            leftPadding: 10
            text: Translation.tr("None match")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool lit: root.shownSide === column.side && ListView.isCurrentItem
            readonly property bool added: !!modelData.customId
            width: ListView.view.width
            height: 40
            LitCapsule { anchors.fill: parent; visible: row.lit; strength: 1.8 } // Chosen
            HoverHandler {
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: if (hovered && root.settled) root.choose(column.side, row.index)
            }
            TapHandler { onTapped: row.added ? root.open(row.modelData) : root.add(row.modelData) }
            IconImage {
                id: rowIcon
                anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                implicitSize: 24
                source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
            }
            StyledText {
                anchors { left: rowIcon.right; leftMargin: 11; right: rowTrail.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                elide: Text.ElideRight
                text: row.modelData.name
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: row.lit ? Font.Medium : Font.Normal
                color: row.lit ? Appearance.colors.colInk : Appearance.colors.colOnLayer3
            }
            Item { // In the library (a green chip); lit, Add as a lit capsule; else Flatpak, dim
                id: rowTrail
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                width: row.added ? inChip.width : row.lit ? addChip.width : (row.modelData.flatpak ? flatpakText.implicitWidth + 8 : 0)
                height: 30
                StyledText {
                    id: flatpakText
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    visible: !row.added && !row.lit && row.modelData.flatpak
                    text: "Flatpak"
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
                Item {
                    id: inChip
                    visible: row.added
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: inRow.implicitWidth + 18; height: 24
                    LitCapsule { anchors.fill: parent; colour: root.inColour; strength: 1.6 }
                    Row {
                        id: inRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "check_circle"; iconSize: 13; fill: 1; color: ColorUtils.mix(root.inColour, Appearance.colors.colInk, 0.4) }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("In your library")
                            font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.DemiBold
                            color: ColorUtils.mix(root.inColour, Appearance.colors.colInk, 0.5)
                        }
                    }
                }
                Item {
                    id: addChip
                    visible: row.lit && !row.added
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: addRow.implicitWidth + 24; height: 30
                    LitCapsule { anchors.fill: parent; strength: 2.4 }
                    Row {
                        id: addRow
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "library_add"; iconSize: 16; fill: 1; color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.4) }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("Add")
                            font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                            color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5)
                        }
                    }
                }
            }
        }
    }
    SheetEmptyState {
        anchors.centerIn: columns
        visible: root.matches.length === 0
        icon: "search_off"
        text: Translation.tr("No apps match")
        hint: ""
    }
}
