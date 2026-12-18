import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "ParticlePresets.js" as Presets

/**
 * A game's look, in a panel growing up out of the launcher (LauncherTopPanel): its background, cover and
 * logo (from SteamGridDB, or a file) and the particle effect over its page.
 * On the left, the four parts as art banners (each its own art, what it's set to under its name); the one being
 * changed opens up to fill the column. Under them one joined piece: Choose file | Reset | close.
 * On the right, one well: the search joined with SteamGridDB's styles for the part (or the effect's sliders), then
 * the art or the effects. The game's own art leads the results. Hover a result or an effect to try it on the game's
 * page below (a cover, which the page doesn't show, on its open banner); a click applies it and the panel stays open. Each art tab's results are fetched once per opening,
 * a page at a time (Load more), for the game or a name searched instead, in a style or any; small art says its size,
 * and the one pointed at "Use this". The effect's amount and strength are per game too. Keys: ←/→ switch parts,
 * ↑/↓ scroll, Esc closes.
 */
LauncherTopPanel {
    id: root
    required property var game
    panelWidth: 1240
    panelHeight: 600
    clipContent: true

    readonly property int _join: Appearance.rounding.joined // Where joined pieces meet
    readonly property color _artPiece: Qt.rgba(0.05, 0.04, 0.07, 0.7) // A piece on art (dark on any theme: the art is)
    readonly property var tabs: [
        { key: "hero", label: Translation.tr("Background"), icon: "panorama" },
        { key: "grid", label: Translation.tr("Cover"), icon: "photo_library" },
        { key: "logo", label: Translation.tr("Logo"), icon: "title" },
        { key: "effect", label: Translation.tr("Effect"), icon: "auto_awesome" }
    ]
    property string tab: "hero" // hero, grid, logo (art, as SteamGridDB names them), effect (particles)
    readonly property bool isArt: tab !== "effect"
    readonly property bool hasKey: GameLauncherService.steamGridDbApiKey.length > 0

    // ── What the game uses now (as GameDetailsPanel and the grid pick it) ──
    readonly property var custom: {
        const _ = GameLauncherService.customArtRevision;
        return game ? GameLauncherService.getCustomArt(game.id) : {};
    }
    function _file(p) { return p && p.startsWith("/") ? p : ""; }
    readonly property string heroNow: _file(custom.heroArt) || _file(game?.heroArt) || (game?.derivedHeroArt ?? "")
    readonly property string coverNow: _file(custom.boxArt) || _file(game?.boxArt)
    readonly property string logoNow: _file(custom.logo) || _file(game?.icon)
    readonly property string effectNow: {
        const _ = GameLauncherService.particleOverridesRevision;
        return (game ? GameLauncherService.getParticleOverride(game.id) : "") || "auto";
    }
    // The effect's amount and strength: the saved ones, or the sliders' while they're moved
    readonly property var tweakNow: {
        const _ = GameLauncherService.particleTweaksRevision;
        return GameLauncherService.getParticleTweak(game?.id ?? "");
    }
    property real density: tweakNow.density
    property real effectOpacity: tweakNow.opacity
    function saveTweak() { if (game) GameLauncherService.setParticleTweak(game.id, density, effectOpacity); }
    readonly property bool tweaked: Math.abs(tweakNow.density - 1) >= 0.01 || Math.abs(tweakNow.opacity - 1) >= 0.01
    readonly property bool isCustom: tab === "hero" ? _file(custom.heroArt) !== ""
        : tab === "grid" ? _file(custom.boxArt) !== ""
        : tab === "logo" ? _file(custom.logo) !== ""
        : effectNow !== "auto" || tweaked

    // ── Hovered to try: a result's thumbnail, or an effect ──
    property string hoverArt: ""
    property var hoverResult: null // The result pointed at: its size and style, for the open banner
    property string hoverEffect: ""
    readonly property bool trying: hoverArt !== "" || hoverEffect !== "" // Hovering one: the page shows it
    function _src(p) { return !p ? "" : p.startsWith("/") ? "file://" + p : p; }
    readonly property string shownHero: _src(tab === "hero" && hoverArt ? hoverArt : heroNow)
    readonly property string shownLogo: _src(tab === "logo" && hoverArt ? hoverArt : logoNow)
    readonly property string shownCover: _src(tab === "grid" && hoverArt ? hoverArt : coverNow)
    // A result's thumbnail is decoded at this width, in the grid and on the open banner alike: Qt keeps a picture by
    // its address and size, so a hovered one shows there at once instead of being fetched and decoded again.
    // In 256 px steps: a size following the cell's would reload every thumbnail as the panel grows
    readonly property int thumbWidth: Math.ceil(artGrid.cellWidth * 2 / 256) * 256

    // ── SteamGridDB results: fetched the first time a tab shows, kept while the panel is open ──
    // Per tab and search: { results, hasMore, matched }
    property string query: "" // A name searched instead of the game's own, for all three art tabs
    // SteamGridDB's styles for each part ("" any), and the one chosen for each
    readonly property var styleOptions: ({
        hero: [["", Translation.tr("All")], ["alternate", Translation.tr("Alternate")], ["blurred", Translation.tr("Blurred")], ["material", Translation.tr("Material")]],
        grid: [["", Translation.tr("All")], ["no_logo", Translation.tr("No logo")], ["alternate", Translation.tr("Alternate")], ["white_logo", Translation.tr("White logo")], ["blurred", Translation.tr("Blurred")], ["material", Translation.tr("Material")]],
        logo: [["", Translation.tr("All")], ["official", Translation.tr("Official")], ["white", Translation.tr("White")], ["black", Translation.tr("Black")], ["custom", Translation.tr("Custom")]]
    })
    property var styleBy: ({ hero: "", grid: "", logo: "" })
    readonly property string style: styleBy[tab] ?? ""
    function setStyle(value) {
        const s = Object.assign({}, styleBy);
        s[tab] = value;
        styleBy = s;
        hoverArt = ""; hoverResult = null;
        fetch();
    }
    function styleLabel(value) { return (styleOptions[tab] ?? []).find(o => o[0] === value)?.[1] ?? value; }
    property var cache: ({})
    readonly property string cacheKey: tab + "|" + query + "|" + style
    readonly property var entry: cache[cacheKey]
    readonly property var results: entry?.results ?? []
    readonly property bool loading: isArt && hasKey && entry === undefined
    // The service's search is this one (another tab's may be loaded in it): only then can it fetch the next page
    readonly property bool serviceOnThis: GameLauncherService.sgdbArtType === tab && GameLauncherService.sgdbQuery === query
        && GameLauncherService.sgdbStyle === style
    readonly property bool loadingMore: entry !== undefined && GameLauncherService.sgdbLoading && serviceOnThis
    // Read from tab, query and style, not entry / serviceOnThis: run from onTabChanged, those can still be the last tab's
    function fetch() {
        const st = styleBy[tab] ?? "";
        if (tab === "effect" || !hasKey || !game || cache[tab + "|" + query + "|" + st] !== undefined) return;
        if (GameLauncherService.sgdbLoading && GameLauncherService.sgdbArtType === tab && GameLauncherService.sgdbQuery === query
            && GameLauncherService.sgdbStyle === st)
            return; // Already on its way
        GameLauncherService.fetchSteamGridDbArt(game, tab, query, st);
    }
    property string _moreAfter: "" // Fetch the next page once this search has loaded again
    function loadMore() {
        const key = cacheKey;
        if (!cache[key]?.hasMore || GameLauncherService.sgdbLoading) return;
        if (serviceOnThis) GameLauncherService.fetchMoreSteamGridDbArt();
        else { _moreAfter = key; GameLauncherService.fetchSteamGridDbArt(game, tab, query, style); } // Its first page again, then more
    }
    function search(name) { query = name.trim(); fetch(); }
    Connections {
        target: GameLauncherService
        function onSgdbLoadingChanged() {
            if (GameLauncherService.sgdbLoading || !root.shown) return;
            const key = GameLauncherService.sgdbArtType + "|" + GameLauncherService.sgdbQuery + "|" + GameLauncherService.sgdbStyle;
            // A page added to what's shown: keep the place (a new list puts a GridView back at the top)
            if (key === root.cacheKey && root.cache[key] !== undefined) artGrid.keepY = artGrid.contentY;
            const c = Object.assign({}, root.cache);
            c[key] = { results: GameLauncherService.sgdbResults, hasMore: GameLauncherService.sgdbHasMore,
                       matched: GameLauncherService.sgdbMatchedName };
            root.cache = c;
            if (root._moreAfter === key) { root._moreAfter = ""; GameLauncherService.fetchMoreSteamGridDbArt(); }
        }
        function onSteamGridDbApiKeyChanged() { root.cache = ({}); root.fetch(); }
        function onCustomArtRevisionChanged() { // A download done: that result is the one in use
            if (root.applyingUrl === "") return;
            const a = Object.assign({}, root.appliedUrl);
            a[root.applyingTab] = root.applyingUrl;
            root.appliedUrl = a;
            root.applyingUrl = "";
        }
    }
    onTabChanged: { hoverArt = ""; hoverResult = null; hoverEffect = ""; fetch(); }
    // What's pointed at, on the game's page below: its background, logo or effect (Auto resolved), and the effect's
    // sliders while they move. Cleared when the panel closes
    readonly property var tryState: shown && game ? ({
        gameId: game.id,
        hero: tab === "hero" ? hoverArt : "",
        heroFull: tab === "hero" ? (hoverResult?.url ?? "") : "", // Full size, over the thumbnail once it's in
        logo: tab === "logo" ? (hoverResult?.url || hoverArt) : "", // Logos are small: full size straight away
        effect: hoverEffect === "auto" ? autoEffect : hoverEffect,
        density: density,
        opacity: effectOpacity
    }) : ({})
    onTryStateChanged: GameLauncherService.tryArt = tryState
    Component.onDestruction: if (GameLauncherService.tryArt?.gameId === game?.id) GameLauncherService.tryArt = ({})
    // Leaving one for the next: a moment before letting go, so the page doesn't flick back to its own in between
    function hoverArtOn(result) { hoverLeave.stop(); hoverArt = result.thumb; hoverResult = result; }
    function hoverEffectOn(key) { hoverLeave.stop(); hoverEffect = key; }
    Timer {
        id: hoverLeave
        interval: 150
        onTriggered: { root.hoverArt = ""; root.hoverResult = null; root.hoverEffect = ""; }
    }
    onQueryChanged: { hoverArt = ""; hoverResult = null; }

    // ── The results: the game's own art first (with no search or style), then SteamGridDB's ──
    readonly property string gameOwnArt: tab === "hero" ? (_file(game?.heroArt) || (game?.derivedHeroArt ?? ""))
        : tab === "grid" ? _file(game?.boxArt) : tab === "logo" ? _file(game?.icon) : ""
    readonly property var gridModel: (query === "" && style === "" && gameOwnArt !== ""
        ? [{ own: true, url: "", thumb: _src(gameOwnArt), width: 0, height: 0, style: "" }] : []).concat(results)
    // Small art: under what the page (or the library) shows it at
    readonly property int smallBelow: tab === "hero" ? 1920 : tab === "grid" ? 600 : 0
    onShownChanged: {
        if (!shown) return;
        KeyringStorage.fetchKeyringData(); // A key added in Settings (its own process) since
        fetch();
    }

    // ── Applying: the result being downloaded, and the ones in use (this opening) ──
    property string applyingUrl: ""
    property string applyingTab: ""
    property var appliedUrl: ({})
    function apply(result) {
        if (!game || applyingUrl !== "") return;
        applyingUrl = result.url;
        applyingTab = tab;
        applyTimeout.restart();
        GameLauncherService.applySteamGridDbArt(game, result.url, tab);
    }
    Timer { id: applyTimeout; interval: 35000; onTriggered: root.applyingUrl = "" } // The download failed
    function chooseFile() { if (game) GameLauncherService.launchFilePicker(game.id, tab === "grid" ? "boxart" : tab); }
    function reset() {
        if (!game) return;
        if (tab === "hero") GameLauncherService.clearCustomHeroArt(game.id);
        else if (tab === "grid") GameLauncherService.clearCustomBoxArt(game.id);
        else if (tab === "logo") GameLauncherService.clearCustomLogo(game.id);
        else {
            GameLauncherService.setParticleOverride(game.id, "auto");
            GameLauncherService.setParticleTweak(game.id, 1, 1);
            density = 1; effectOpacity = 1; // The sliders too (moving them set these by hand)
        }
        const a = Object.assign({}, appliedUrl);
        delete a[tab];
        appliedUrl = a;
    }

    function handleKey(key) {
        if (key === Qt.Key_Escape) { closeRequested(); return true; }
        if (key === Qt.Key_Left || key === Qt.Key_Right) {
            const i = tabs.findIndex(t => t.key === tab);
            tab = tabs[(i + (key === Qt.Key_Left ? tabs.length - 1 : 1)) % tabs.length].key;
            return true;
        }
        if (key === Qt.Key_Up || key === Qt.Key_Down) {
            const v = isArt ? artGrid : effectFlick;
            if (!v.visible) return true;
            const maxY = Math.max(0, v.contentHeight - v.height);
            v.contentY = Math.max(0, Math.min(v.contentY + (key === Qt.Key_Up ? -1 : 1) * 120, maxY));
            return true;
        }
        return false;
    }

    // The particle effects (GameParticles' presets)
    readonly property var effects: [
        { key: "auto", label: Translation.tr("Auto"), icon: "hdr_auto" },
        { key: "ambient", label: Translation.tr("Ambient"), icon: "blur_on" },
        { key: "fog", label: Translation.tr("Fog"), icon: "foggy" },
        { key: "ash", label: Translation.tr("Ash"), icon: "volcano" },
        { key: "snow", label: Translation.tr("Snow"), icon: "ac_unit" },
        { key: "rain", label: Translation.tr("Rain"), icon: "rainy" },
        { key: "storm", label: Translation.tr("Storm"), icon: "thunderstorm" },
        { key: "sakura", label: Translation.tr("Sakura"), icon: "filter_vintage" },
        { key: "leaves", label: Translation.tr("Leaves"), icon: "eco" },
        { key: "fireflies", label: Translation.tr("Fireflies"), icon: "flare" },
        { key: "bubbles", label: Translation.tr("Bubbles"), icon: "bubble_chart" },
        { key: "embers", label: Translation.tr("Embers"), icon: "local_fire_department" },
        { key: "tracers", label: Translation.tr("Tracers"), icon: "trending_flat" },
        { key: "wasteland", label: Translation.tr("Dust storm"), icon: "air" },
        { key: "horror", label: Translation.tr("Horror"), icon: "skull" },
        { key: "magic", label: Translation.tr("Magic"), icon: "auto_fix_high" },
        { key: "cavern", label: Translation.tr("Cavern"), icon: "diamond" },
        { key: "stars", label: Translation.tr("Stars"), icon: "star" },
        { key: "warp", label: Translation.tr("Warp"), icon: "rocket_launch" },
        { key: "arcs", label: Translation.tr("Arcs"), icon: "bolt" },
        { key: "neon", label: Translation.tr("Neon"), icon: "nightlife" },
        { key: "circuit", label: Translation.tr("Circuit"), icon: "memory" },
        { key: "pixel", label: Translation.tr("Pixel"), icon: "grid_view" },
        { key: "none", label: Translation.tr("None"), icon: "visibility_off" }
    ]
    function effectLabel(key) { return effects.find(e => e.key === key)?.label ?? key; }
    // What Auto picks for this game (its name, else its Steam tags)
    readonly property string autoEffect: game ? Presets.pick(game.name, game.storeTags) : "ambient"

    // ── Left: the four parts as art banners, the one being changed open; under them one joined piece:
    //    Choose file | Reset (back to the game's own, or Auto) | close ──
    ColumnLayout {
        id: side
        anchors { top: parent.top; topMargin: 16; bottom: parent.bottom; bottomMargin: 16; left: parent.left; leftMargin: 16 }
        width: 290
        spacing: 2 // The banners one stack
        readonly property real slim: 62
        // The open one takes what the others and the foot leave
        readonly property real openHeight: Math.max(slim, height - foot.implicitHeight - 3 * slim - 4 * spacing - 6)
        Repeater {
            model: root.tabs
            PartBand {
                required property var modelData
                required property int index
                first: index === 0
                last: index === root.tabs.length - 1
                key: modelData.key
                label: modelData.label
                icon: modelData.icon
            }
        }
        Item { Layout.fillHeight: true }
        RowLayout { // The foot: joined pieces
            id: foot
            Layout.fillWidth: true
            spacing: 2
            readonly property bool choose: root.isArt
            readonly property bool back: root.isCustom
            PillButton {
                Layout.fillWidth: true
                visible: foot.choose
                buttonRadiusRight: root._join
                symbol: "folder_open"; caption: Translation.tr("Choose file")
                onClicked: root.chooseFile()
            }
            PillButton { // Its own width (short: Choose file takes the rest); the whole width alone (the effect)
                Layout.fillWidth: !foot.choose
                visible: foot.back
                buttonRadiusLeft: foot.choose ? root._join : -1
                buttonRadiusRight: root._join
                symbol: "restart_alt"
                caption: Translation.tr("Reset")
                onClicked: root.reset()
                StyledToolTip { text: root.tab === "effect" ? Translation.tr("Back to Auto") : Translation.tr("Back to the game's own") }
            }
            Item { Layout.fillWidth: true; visible: !foot.choose && !foot.back }
            PillButton { // Close
                buttonRadiusLeft: foot.choose || foot.back ? root._join : -1
                symbol: "close"
                onClicked: root.closeRequested()
                StyledToolTip { text: Translation.tr("Close") }
            }
        }
    }

    // A part as a slim art banner (as the Tags panel's): its own art across it, faded from the left under its icon in a
    // disc and its name. The four one stack, round only at its ends. The one being changed opens up, a fine accent rim
    // round it and its disc solid with a glow; trying a result, its size and style show under the name
    component PartBand: Item {
        id: band
        property bool first: false
        property bool last: false
        readonly property real topR: first ? 16 : root._join
        readonly property real bottomR: last ? 16 : root._join
        property string key
        property string label
        property string icon
        readonly property bool open: root.tab === key
        readonly property bool trying: open && root.hoverResult !== null && !root.hoverResult.own
        Layout.fillWidth: true
        property real bandHeight: open ? side.openHeight : side.slim
        Behavior on bandHeight { BandAnim {} }
        Layout.preferredHeight: bandHeight
        readonly property string art: key === "hero" ? root.shownHero : key === "grid" ? root.shownCover
            : key === "logo" ? root.shownLogo : root.shownHero
        ClippingRectangle {
            anchors.fill: parent
            topLeftRadius: band.topR; topRightRadius: band.topR
            bottomLeftRadius: band.bottomR; bottomRightRadius: band.bottomR
            color: "#0d0b11"
            Image { // The background or the cover across it (the effect's: the background, dim)
                anchors.fill: parent
                visible: band.key !== "logo"
                source: band.art
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                retainWhileLoading: true
                sourceSize.width: band.open && root.hoverArt !== "" && band.key !== "effect" ? root.thumbWidth : 600
                opacity: band.key === "effect" ? (band.open ? 0.45 : 0.3) : band.open ? 1 : 0.55
                Behavior on opacity { BandAnim {} }
            }
            Image { // The logo on the dark: to the right on a slim banner, centred over the name on the open one
                visible: band.key === "logo"
                width: band.open ? parent.width * 0.75 : parent.width * 0.5
                height: band.open ? parent.height - 88 : parent.height - 16 // Open: clear of the name under it
                x: band.open ? (parent.width - width) / 2 : parent.width - width - 14
                y: band.open ? 20 : 8
                source: band.art
                fillMode: Image.PreserveAspectFit
                horizontalAlignment: band.open ? Image.AlignHCenter : Image.AlignRight
                asynchronous: true
                retainWhileLoading: true
                sourceSize.width: band.open && root.hoverArt !== "" ? root.thumbWidth : 400
                opacity: band.open ? 1 : 0.6
            }
            MaterialSymbol { // The effect's sign, large on the right
                visible: band.key === "effect"
                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                text: root.effects.find(e => e.key === (root.effectNow === "auto" ? root.autoEffect : root.effectNow))?.icon ?? "auto_awesome"
                iconSize: band.open ? 64 : 30
                fill: 1
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.25)
            }
            Rectangle { // Fades the art from the left, under the name (dark on any theme: the art is)
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(0.05, 0.04, 0.07, 0.95) }
                    GradientStop { position: 0.55; color: Qt.rgba(0.05, 0.04, 0.07, 0.4) }
                    GradientStop { position: 1; color: Qt.rgba(0.05, 0.04, 0.07, 0) }
                }
            }
        }
        Rectangle { // Its rim: the accent's on the open one
            anchors.fill: parent
            topLeftRadius: band.topR; topRightRadius: band.topR
            bottomLeftRadius: band.bottomR; bottomRightRadius: band.bottomR
            color: "transparent"
            border { width: band.open ? 1.5 : 1; color: band.open ? Appearance.colors.colPrimary : bandArea.containsMouse ? Qt.rgba(1, 1, 1, 0.3) : Qt.rgba(1, 1, 1, 0.08) }
        }
        RowLayout {
            anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: band.open ? 14 : (parent.height - implicitHeight) / 2 }
            spacing: 10
            Item { // Its icon in a disc: solid with a glow on the open one
                readonly property real size: band.open ? 34 : 28
                implicitWidth: size; implicitHeight: size
                Layout.alignment: Qt.AlignVCenter
                Rectangle {
                    anchors.centerIn: parent
                    visible: band.open
                    width: parent.size + 6; height: width; radius: width / 2
                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: band.open ? Appearance.colors.colPrimary : Qt.rgba(1, 1, 1, 0.12)
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: band.icon
                    iconSize: Math.round(parent.size * 0.55)
                    fill: 1
                    color: band.open ? Appearance.colors.colOnPrimary : "white"
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                StyledText {
                    text: band.label
                    font.pixelSize: band.open ? Appearance.font.pixelSize.larger : Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: "white"
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.partSource(band.key)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: band.open ? ColorUtils.mix(Appearance.colors.colPrimary, "white", 0.4) : Qt.rgba(1, 1, 1, 0.75)
                }
                StyledText { // Trying one: its size and style
                    visible: band.trying && text !== ""
                    text: [(root.hoverResult?.width ?? 0) > 0 ? `${root.hoverResult.width} × ${root.hoverResult.height}` : "",
                           root.hoverResult?.style ? root.styleLabel(root.hoverResult.style) : ""].filter(t => t).join("  ·  ")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Qt.rgba(1, 1, 1, 0.6)
                }
            }
        }
        MouseArea {
            id: bandArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: band.open ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: root.tab = band.key
        }
    }

    // ── Right: one well with the search (or the effect's sliders) and the art or the effects. What's pointed at
    //    shows on the game's page below (tryState) ──
    GlassWell {
        id: rightWell
        anchors { top: parent.top; topMargin: 16; bottom: parent.bottom; bottomMargin: 16; left: side.right; leftMargin: 16; right: parent.right; rightMargin: 16 }
    }
    Item { // At the well's top: the search and its styles, or the effect's sliders
        id: topRow
        anchors { top: rightWell.top; topMargin: 6; left: rightWell.left; leftMargin: 6; right: rightWell.right; rightMargin: 6 }
        height: 40
        RowLayout { // The effect's sliders, where the art tabs have their search
            anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            visible: root.tab === "effect" && root.effectNow !== "none"
            spacing: 24
            EffectSlider {
                label: Translation.tr("Amount")
                value: root.density
                from: 0.25; to: 2
                onMoved: v => root.density = v
                onReleased: root.saveTweak()
            }
            EffectSlider {
                label: Translation.tr("Strength")
                value: root.effectOpacity
                from: 0.3; to: 1.2
                onMoved: v => root.effectOpacity = v
                onReleased: root.saveTweak()
            }
        }
    }
    // The banners opening and closing, on the shell's emphasized curve
    component BandAnim: NumberAnimation {
        duration: 320
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
    }
    // Where each part comes from, for its row ("Trying one" while one is hovered)
    function partSource(key) {
        if (key === tab && trying) return Translation.tr("Trying one");
        if (key === "effect") return effectNow === "auto" ? Translation.tr("Auto · %1").arg(effectLabel(autoEffect)) : effectLabel(effectNow);
        const c = key === "hero" ? custom.heroArt : key === "grid" ? custom.boxArt : custom.logo;
        return _file(c) !== "" ? Translation.tr("Custom") : Translation.tr("The game's own");
    }
    // A button as a piece (on the panel, or in the well): an icon if it has one (spinning while it works), its caption
    // (round without one). primary: tinted, for the one thing to do
    component PillButton: RippleButton {
        id: pill
        property string symbol: ""
        property string caption
        property bool primary: false
        property bool spinning: false
        readonly property color fg: primary ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
        implicitHeight: 40
        implicitWidth: caption === "" ? implicitHeight : pillRow.implicitWidth + 32
        padding: 0
        buttonRadius: height / 2
        colBackground: primary ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.045)
        colBackgroundHover: primary ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.08)
        colRipple: ColorUtils.transparentize(primary ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3, 0.8)
        contentItem: Item {
            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: 7
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pill.symbol !== ""
                    text: pill.symbol; iconSize: 17; color: pill.fg
                    RotationAnimation on rotation { running: pill.spinning; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                }
                StyledText { anchors.verticalCenter: parent.verticalCenter; visible: pill.caption !== ""; text: pill.caption; font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: pill.primary ? Font.DemiBold : Font.Medium; color: pill.fg }
            }
        }
    }
    // An effect on the well: a piece, tinted while it's the one on
    component PieceButton: RippleButton {
        id: pieceButton
        property bool on: false
        padding: 0
        buttonRadius: height / 2
        colBackground: on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.045)
        colBackgroundHover: on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.08)
        colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.85)
    }

    // ── Right: SteamGridDB's art for the tab, or the effects ──
    RowLayout { // Search SteamGridDB by another name (a non-Steam game it matched wrongly, or another game's art), joined
        // to the part's styles, the chosen one tinted
        visible: root.isArt && root.hasKey
        anchors.fill: topRow
        spacing: 2
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Rectangle { // A piece, lit while it's typed in
                anchors.fill: parent
                topLeftRadius: height / 2; bottomLeftRadius: height / 2; topRightRadius: root._join; bottomRightRadius: root._join
                color: searchField.activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.9) : Appearance.ink(0.045)
                border { width: searchField.activeFocus ? 1 : 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) }
            }
            Rectangle { // Its icon in a disc
                id: searchIcon
                anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                width: 28; height: 28; radius: 14
                color: searchField.activeFocus ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "search"; iconSize: 16
                    color: searchField.activeFocus ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                }
            }
            ToolbarTextField {
                id: searchField
                anchors { left: searchIcon.right; leftMargin: 6; right: searchEnd.left; rightMargin: 6; top: parent.top; bottom: parent.bottom }
                colBackground: "transparent"
                placeholderText: Translation.tr("Search another name")
                font.pixelSize: Appearance.font.pixelSize.small
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.search(text); event.accepted = true; }
                    else if (event.key === Qt.Key_Escape) { root.closeRequested(); event.accepted = true; }
                }
            }
            Row { // A search: whose art this is, and ✕ back to the game's own
                id: searchEnd
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                spacing: 6
                visible: root.query !== ""
                width: visible ? implicitWidth : 0
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: (root.entry?.matched ?? "") !== ""
                    width: Math.min(implicitWidth, 200)
                    elide: Text.ElideRight
                    text: Translation.tr("Art for %1").arg(root.entry?.matched ?? "")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
                PillButton {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitHeight: 26
                    symbol: "close"
                    onClicked: { searchField.text = ""; root.search(""); }
                    StyledToolTip { text: Translation.tr("Back to %1").arg(root.game?.name ?? "") }
                }
            }
        }
        Repeater { // The styles
            model: root.styleOptions[root.tab] ?? []
            RippleButton {
                id: styleSeg
                required property var modelData
                required property int index
                readonly property bool on: root.style === modelData[0]
                readonly property bool last: index === (root.styleOptions[root.tab] ?? []).length - 1
                Layout.fillHeight: true
                implicitWidth: styleText.implicitWidth + 28
                padding: 0
                buttonRadiusLeft: root._join
                buttonRadiusRight: last ? height / 2 : root._join
                colBackground: on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.045)
                colBackgroundHover: on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.08)
                colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
                onClicked: if (!on) root.setStyle(modelData[0])
                contentItem: StyledText {
                    id: styleText
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: styleSeg.modelData[1]
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: styleSeg.on ? Font.DemiBold : Font.Normal
                    color: styleSeg.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
                }
            }
        }
    }

    Item {
        anchors { top: topRow.bottom; topMargin: 8; bottom: rightWell.bottom; bottomMargin: 6; left: rightWell.left; leftMargin: 6; right: rightWell.right; rightMargin: 2 }

        // Art: states first
        SheetEmptyState {
            anchors.centerIn: parent
            visible: root.isArt && !root.hasKey
            icon: "key"
            text: Translation.tr("Needs a SteamGridDB API key")
            hint: Translation.tr("It's free: make one on SteamGridDB, then paste it in Settings → Games")
        }
        Row {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.verticalCenter; topMargin: 70 }
            visible: root.isArt && !root.hasKey
            spacing: 8
            PillButton {
                implicitHeight: 36
                caption: Translation.tr("Get a free key")
                onClicked: Qt.openUrlExternally("https://www.steamgriddb.com/profile/preferences/api")
            }
            PillButton {
                implicitHeight: 36
                primary: true
                caption: Translation.tr("Open settings")
                onClicked: Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh"), "games"])
            }
        }
        SheetEmptyState {
            anchors.centerIn: parent
            visible: root.isArt && root.hasKey && root.gridModel.length === 0
            icon: root.loading ? "hourglass_empty" : "image_not_supported"
            text: root.loading ? Translation.tr("Fetching art…")
                : root.query !== "" && (root.entry?.matched ?? "") === "" ? Translation.tr("No game called “%1” on SteamGridDB").arg(root.query)
                : Translation.tr("Nothing on SteamGridDB")
            hint: root.loading ? "" : root.query !== "" ? Translation.tr("Try another name") : Translation.tr("Search another name, or choose a file")
        }

        GridView {
            id: artGrid
            anchors.fill: parent
            visible: root.isArt && root.hasKey && root.gridModel.length > 0
            readonly property int columns: root.tab === "grid" ? 7 : root.tab === "logo" ? 5 : 4
            cellWidth: Math.floor(width / columns)
            cellHeight: root.tab === "grid" ? Math.round(cellWidth * 1.5) : root.tab === "logo" ? Math.round(cellWidth * 0.56) : Math.round(cellWidth * 0.42)
            clip: true
            // Its edges fade into the well while there's more to scroll to (a fade in the panel's colour showed as a
            // band in the darker well). Only while it can scroll: a list that fits needs no layer
            layer.enabled: !(atYBeginning && atYEnd)
            layer.effect: ScrollFadeMask { topActive: !artGrid.atYBeginning; bottomActive: !artGrid.atYEnd }
            boundsBehavior: Flickable.StopAtBounds
            model: root.gridModel
            property real keepY: -1 // Where to stay once the longer list is in (Load more)
            onModelChanged: {
                if (keepY < 0) { contentY = 0; return; } // Another tab or search: from the top
                const y = keepY;
                keepY = -1;
                Qt.callLater(() => artGrid.contentY = y);
            }
            footer: Item { // Load more: the next page of this search; or, under the game's own, fetching or nothing found
                width: artGrid.width
                height: root.entry?.hasMore || root.results.length === 0 ? 64 : 8
                StyledText {
                    anchors.centerIn: parent
                    visible: root.results.length === 0
                    text: root.loading ? Translation.tr("Fetching art…")
                        : root.query !== "" && (root.entry?.matched ?? "") === "" ? Translation.tr("No game called “%1” on SteamGridDB").arg(root.query)
                        : root.style !== "" ? Translation.tr("Nothing in this style on SteamGridDB")
                        : Translation.tr("Nothing on SteamGridDB")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
                PillButton {
                    visible: root.entry?.hasMore ?? false
                    anchors.centerIn: parent
                    enabled: !root.loadingMore
                    symbol: root.loadingMore ? "progress_activity" : "expand_more"
                    spinning: root.loadingMore
                    caption: root.loadingMore ? Translation.tr("Loading…") : Translation.tr("Load more")
                    onClicked: root.loadMore()
                }
            }
            delegate: Item {
                id: cell
                required property var modelData
                width: artGrid.cellWidth
                height: artGrid.cellHeight
                readonly property bool own: modelData.own ?? false
                // The game's own: in use while nothing replaces it
                readonly property bool inUse: own ? !root.isCustom && root.appliedUrl[root.tab] === undefined
                                                  : root.appliedUrl[root.tab] === modelData.url
                readonly property bool applying: !own && root.applyingUrl === modelData.url
                ClippingRectangle {
                    id: tile
                    anchors { fill: parent; margins: 5 }
                    radius: 14
                    color: cellMa.containsMouse ? Appearance.colors.colLayer1Hover : Appearance.colors.colLayer1
                    scale: cellMa.pressed ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    Image {
                        id: thumb
                        anchors { fill: parent; margins: root.tab === "logo" ? 10 : 0 }
                        source: cell.modelData.thumb
                        fillMode: root.tab === "logo" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: root.thumbWidth
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: thumb.status === Image.Loading
                        text: "hourglass_empty"; iconSize: 20
                        color: Appearance.colors.colSubtext
                    }
                    Row { // In use (this opening), or downloading it: a solid check disc with a glow | its words, joined dark pieces
                        anchors { left: parent.left; top: parent.top; margins: 8 }
                        visible: cell.inUse || cell.applying
                        spacing: 2
                        Rectangle {
                            width: 30; height: 26
                            topLeftRadius: 13; bottomLeftRadius: 13; topRightRadius: 4; bottomRightRadius: 4
                            color: root._artPiece
                            Rectangle { // The glow
                                anchors.centerIn: parent
                                width: 22; height: 22; radius: 11
                                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 18; height: 18; radius: 9
                                color: Appearance.colors.colPrimary
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: cell.applying ? "progress_activity" : "check"
                                    iconSize: 13
                                    color: Appearance.colors.colOnPrimary
                                    RotationAnimation on rotation { running: cell.applying; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                                }
                            }
                        }
                        Rectangle {
                            width: useText.implicitWidth + 18; height: 26
                            topRightRadius: 13; bottomRightRadius: 13; topLeftRadius: 4; bottomLeftRadius: 4
                            color: root._artPiece
                            StyledText {
                                id: useText
                                anchors.centerIn: parent
                                text: cell.applying ? Translation.tr("Saving") : Translation.tr("In use")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: ColorUtils.mix(Appearance.colors.colPrimary, "white", 0.3)
                            }
                        }
                    }
                    Rectangle { // Pointed at: Use this (a click applies it), solid
                        anchors.centerIn: parent
                        visible: cellMa.containsMouse && !cell.inUse && !cell.applying
                        width: useThisRow.implicitWidth + 22; height: 26; radius: 13
                        color: Appearance.colors.colPrimary
                        Row {
                            id: useThisRow
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "touch_app"; iconSize: 14; fill: 1; color: Appearance.colors.colOnPrimary }
                            StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Use this"); font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold; color: Appearance.colors.colOnPrimary }
                        }
                    }
                    Rectangle { // The game's own: says so, a dark piece
                        anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
                        visible: cell.own
                        width: ownRow.implicitWidth + 18; height: 24; radius: 12
                        color: root._artPiece
                        Row {
                            id: ownRow
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "sports_esports"; iconSize: 14; color: "white" }
                            StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("The game's own"); font.pixelSize: Appearance.font.pixelSize.smallest; color: "white" }
                        }
                    }
                    Rectangle { // Small art (under what the page shows): its size, in the third colour, a dark piece
                        anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                        visible: (cell.modelData.width ?? 0) > 0 && cell.modelData.width < root.smallBelow
                        width: sizeRow.implicitWidth + 16; height: 24; radius: 12
                        color: root._artPiece
                        Row {
                            id: sizeRow
                            anchors.centerIn: parent
                            spacing: 3
                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "photo_size_select_small"; iconSize: 12; color: Appearance.colors.colTertiary }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: `${cell.modelData.width}×${cell.modelData.height}`
                                font.pixelSize: 10
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: ({}) // Not Roboto Flex's tuning
                                color: Appearance.colors.colTertiary
                            }
                        }
                    }
                }
                Rectangle { // The one in use: an accent ring; under the mouse: a light one
                    anchors { fill: tile; margins: -2 }
                    radius: tile.radius + 2
                    color: "transparent"
                    border.width: 2.5
                    border.color: cell.inUse ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.2)
                    opacity: cellMa.containsMouse || cell.inUse ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
                MouseArea {
                    id: cellMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: {
                        if (containsMouse) root.hoverArtOn(cell.modelData);
                        else if (root.hoverArt === cell.modelData.thumb) hoverLeave.restart();
                    }
                    onClicked: cell.own ? (root.isCustom ? root.reset() : undefined) : root.apply(cell.modelData)
                }
            }
        }
        // Effects
        Flickable {
            id: effectFlick
            anchors.fill: parent
            visible: !root.isArt
            contentHeight: effectGrid.implicitHeight
            clip: true
            layer.enabled: visible && !(atYBeginning && atYEnd)
            layer.effect: ScrollFadeMask { topActive: !effectFlick.atYBeginning; bottomActive: !effectFlick.atYEnd }
            boundsBehavior: Flickable.StopAtBounds
            GridLayout {
                id: effectGrid
                width: effectFlick.width
                columns: 4
                rowSpacing: 8
                columnSpacing: 8
                Repeater {
                    model: root.effects
                    PieceButton { // The one in use tinted
                        id: effectTile
                        required property var modelData
                        readonly property bool inUse: root.effectNow === modelData.key
                        on: inUse
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1 // Equal columns
                        implicitHeight: 48
                        onHoveredChanged: {
                            if (hovered) root.hoverEffectOn(modelData.key);
                            else if (root.hoverEffect === modelData.key) hoverLeave.restart();
                        }
                        onClicked: if (root.game) GameLauncherService.setParticleOverride(root.game.id, modelData.key)
                        contentItem: RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 12 }
                            spacing: 12
                            Rectangle { // Its icon in a disc: solid with a glow while it's in use
                                implicitWidth: 32; implicitHeight: 32; radius: 16
                                color: effectTile.inUse ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                                Rectangle {
                                    z: -1
                                    anchors.centerIn: parent
                                    visible: effectTile.inUse
                                    width: 38; height: 38; radius: 19
                                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
                                }
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: effectTile.modelData.icon; iconSize: 17; fill: 1
                                    color: effectTile.inUse ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                                }
                            }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: effectTile.modelData.label
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: effectTile.inUse ? Font.DemiBold : Font.Normal
                                color: effectTile.inUse ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
                            }
                        }
                    }
                }
            }
        }
    }

    // A labelled slider for the effect, with its value as a percentage
    component EffectSlider: RowLayout {
        id: effectSlider
        property string label
        property real value
        property real from
        property real to
        signal moved(real v)
        signal released()
        Layout.fillWidth: true
        spacing: 10
        StyledText {
            Layout.preferredWidth: 70
            text: effectSlider.label
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer0
        }
        StyledSlider {
            Layout.fillWidth: true
            from: effectSlider.from; to: effectSlider.to
            value: effectSlider.value
            stopIndicatorValues: [1]
            tooltipContent: `${Math.round(value * 100)}%`
            focusPolicy: Qt.NoFocus
            onMoved: effectSlider.moved(value)
            onPressedChanged: if (!pressed) effectSlider.released()
        }
        StyledText {
            Layout.preferredWidth: 40
            horizontalAlignment: Text.AlignRight
            text: `${Math.round(effectSlider.value * 100)}%`
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.features: { "tnum": 1 }
            color: Appearance.colors.colSubtext
        }
    }
}
