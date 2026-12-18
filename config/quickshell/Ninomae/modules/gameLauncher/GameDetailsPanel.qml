import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
Item {
    id: root
    required property var game
    signal backPressed()
    signal playPressed(var game, int option) // option: one of its Steam launch options (launchChoices), or -1
    focus: true
    property bool animationReady: false
    // Live install state (GameLauncherService.installState), and download progress 0–1 (-1 = unknown)
    readonly property string installState: {
        const _ = GameLauncherService.games; // Re-evaluate when the game list is re-detected
        return GameLauncherService.installState(game);
    }
    readonly property bool _downloading: installState === "installing" || installState === "updating"
    readonly property bool _paused: installState === "updatePaused" || installState === "installPaused" // Still shows how far it got
    readonly property bool _queued: installState === "installQueued" || installState === "updateQueued" // In Steam's queue, behind another
    // A first install under way, however it stands (downloading, paused, queued)
    readonly property bool _installing: ["installing", "installPaused", "installQueued"].includes(installState)
    // Workshop mods downloading for an installed game (GameLauncherService.workshopDownloading)
    readonly property bool _modsOnly: !_downloading && installState === "installed" && !!GameLauncherService.workshopDownloading[game?.id]
    // What's downloading, if anything: progress starts over when this changes (not on a pause)
    readonly property string _downloadPhase: _downloading || _paused || _queued ? "game" : _modsOnly ? "mods" : ""
    // The game's own download: the Downloads panel's feed has it (GameLauncherService.steamDownloads), measured
    // once for both. Its Workshop mods, which the feed doesn't follow: measured here (_modsProgress)
    readonly property var _feedItem: {
        const appid = (game?.id ?? "").startsWith("steam_") ? game.id.substring(6) : "";
        return appid ? (GameLauncherService.steamDownloads.items ?? []).find(i => i.appid === appid) ?? null : null;
    }
    readonly property real downloadProgress: _downloadPhase === "game" ? (_feedItem?.progress ?? -1)
        : _downloadPhase === "mods" ? _modsProgress : -1
    // Mods: Steam gives the total in the game's manifest (BytesToStage), and the live part is the data
    // written so far under steamapps/workshop/downloads/<id>
    property real _modsProgress: -1
    property real _bytesToStage: 0
    on_DownloadPhaseChanged: { _modsProgress = -1; _bytesToStage = 0; }
    FileView { // Read only while mods download
        id: manifestFile
        path: root._downloadPhase === "mods" ? (GameLauncherService.steamPaths(root.game)?.manifest ?? "") : ""
        printErrors: false
        onLoaded: {
            const t = text();
            const num = k => Number((t.match(new RegExp(`"${k}"\\s+"(\\d+)"`)) ?? [])[1] ?? 0);
            const toStage = num("BytesToStage") || num("BytesToDownload");
            if (toStage !== root._bytesToStage) root._modsProgress = -1; // A new job: the old progress doesn't apply
            root._bytesToStage = toStage;
        }
    }
    Process { // Allocated bytes, not apparent size: Steam writes the files sparsely
        id: stagedSizeProc
        command: ["du", "-sc", "--block-size=1", ...(GameLauncherService.steamPaths(root.game)?.downloads ?? [])]
        stdout: StdioCollector {
            onStreamFinished: { // Last line is the total (a folder that doesn't exist yet just adds nothing)
                const lines = text.trim().split("\n");
                const bytes = parseInt(lines[lines.length - 1]);
                // Never step back: Steam moves finished files out of the download folder while it commits
                if (!isNaN(bytes) && root._bytesToStage > 0)
                    root._modsProgress = Math.max(root._modsProgress, Math.min(1, bytes / root._bytesToStage));
            }
        }
    }
    Timer {
        interval: 1500
        running: root._downloadPhase === "mods" && root.visible && manifestFile.path !== ""
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            manifestFile.reload();
            if (!stagedSizeProc.running) stagedSizeProc.running = true;
        }
    }
    // Custom art overrides — reactively track changes
    readonly property var customArtData: {
        const _ = GameLauncherService.customArtRevision;
        return game ? GameLauncherService.getCustomArt(game.id) : {};
    }
    readonly property string customHeroArt: customArtData.heroArt || ""
    // Particle override — reactively track changes
    readonly property string particleOverride: {
        const _ = GameLauncherService.particleOverridesRevision;
        return game ? GameLauncherService.getParticleOverride(game.id) : "";
    }
    // The Customize panel trying something on this page (GameLauncherService.tryArt): a background or logo on layers
    // over the page's own (which are never touched: changing an Image's cache or retainWhileLoading reloads it, and
    // switching them back left both stuck loading), an effect in place of its own
    readonly property var _try: game && GameLauncherService.tryArt?.gameId === game.id ? GameLauncherService.tryArt : null
    readonly property string _effect: _try?.effect || particleOverride
    readonly property string _bannerSource: {
        if (customHeroArt.length > 0 && customHeroArt.startsWith("/")) return customHeroArt;
        if (game?.heroArt?.length > 0 && game.heroArt.startsWith("/")) return game.heroArt;
        if (game?.derivedHeroArt?.length > 0) return game.derivedHeroArt;
        return "";
    }
    readonly property string _logoSource: GameLauncherService.logoArt(game)
    // Cached sidebar buttons for keyboard nav (avoids re-scanning on every keypress)
    property var _cachedSidebarButtons: []
    function _refreshSidebarButtons() {
        const btns = [];
        for (let i = 0; i < sidebarRepeater.count; i++) {
            const item = sidebarRepeater.itemAt(i);
            if (item?.visible) btns.push(item);
        }
        _cachedSidebarButtons = btns;
    }
    function _sidebarButtons() { return _cachedSidebarButtons; }
    function _currentSidebarIndex() {
        const btns = _cachedSidebarButtons;
        for (let i = 0; i < btns.length; i++) {
            if (btns[i].activeFocus) return i;
        }
        return -1;
    }
    // The launcher builds a game's page ahead, hidden, while its tile is hovered (shown: false), so a click
    // shows it at once. Hidden, it loads its pictures and plays its entrance (banner, logo) out of sight, so
    // it comes in whole with the launcher's own fade; the keys and the fetches wait until it arrives
    property bool shown: true
    property bool _arrived: false
    signal arrived()
    function _arrive() {
        if (root._arrived || !root.shown) return;
        root._arrived = true;
        root.forceActiveFocus();
        _updateLastPlayedText();
        GameLauncherService.fetchPlayerCount(game);
        if (game?.id?.startsWith("steam_")) {
            GameLauncherService.fetchMetadata(game);
            GameLauncherService.loadNews(game); // For the News row: how many posts are new (cached an hour)
            GameLauncherService.loadAchievements(game); // For the Achievements row's count (cached a day)
        } else if (game?.id?.startsWith("lutris_")) {
            GameLauncherService.fetchLutrisMetadata(game);
            root._loadSteamRows(); // With a Steam id from a cached entry: at once (else when it arrives)
        }
        capturesPeek.running = true;
        root._measureSize();
        root.arrived();
    }
    Component.onCompleted: { animationResetTimer.start(); _arrive(); }
    onShownChanged: _arrive()
    onGameChanged: {
        factsOpen = false;
        if (_arrived) GameLauncherService.fetchPlayerCount(game);
    }
    // "3 days ago": for the Updated chip
    function _ago(ms) {
        const m = Math.floor((Date.now() - ms) / 60000);
        if (m < 60) return Translation.tr("just now");
        if (m < 1440) return Math.floor(m / 60) === 1 ? Translation.tr("an hour ago") : Translation.tr("%1 hours ago").arg(Math.floor(m / 60));
        const d = Math.floor(m / 1440);
        return d === 1 ? Translation.tr("yesterday") : Translation.tr("%1 days ago").arg(d);
    }
    // Memoized last-played text — refreshes every 60s instead of every frame
    property string _lastPlayedText: ""
    function _updateLastPlayedText() {
        if (!game?.lastPlayed || game.lastPlayed === 0) { _lastPlayedText = ""; return; }
        const now = Date.now();
        const lastMs = game.lastPlayed < 1e12 ? game.lastPlayed * 1000 : game.lastPlayed;
        const diff = now - lastMs;
        const minutes = Math.floor(diff / 60000);
        const hours = Math.floor(diff / 3600000);
        const days = Math.floor(diff / 86400000);
        if (minutes < 1) { _lastPlayedText = "Just now"; return; }
        if (minutes < 60) { _lastPlayedText = minutes + " min ago"; return; }
        if (hours < 24) { _lastPlayedText = hours + " hour" + (hours > 1 ? "s" : "") + " ago"; return; }
        if (days === 1) { _lastPlayedText = "Yesterday"; return; }
        if (days < 7) { _lastPlayedText = days + " days ago"; return; }
        if (days < 30) { const w = Math.floor(days / 7); _lastPlayedText = w + " week" + (w > 1 ? "s" : "") + " ago"; return; }
        const m = Math.floor(days / 30); _lastPlayedText = m + " month" + (m > 1 ? "s" : "") + " ago";
    }
    Timer { interval: 60000; running: root.visible && root.animationReady; repeat: true; onTriggered: _updateLastPlayedText() }
    Timer {
        id: animationResetTimer
        interval: 50
        repeat: false
        onTriggered: root.animationReady = true
    }
    Keys.onPressed: event => {
        if (root.openPanel !== "" && root.topPanelItem?.handleKey(event.key, event.modifiers)) {
            event.accepted = true;
            return;
        }
        const btns = root._sidebarButtons();
        const idx = root._currentSidebarIndex();
        if (event.key === Qt.Key_Escape) {
            if (moreMenu.open || tagMenuPopup.open || webMenu.open) {
                moreMenu.open = false;
                tagMenuPopup.open = false;
                webMenu.open = false;
            } else {
                root.backPressed();
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            if (playButton.activeFocus) {
                // From play → first sidebar button
                if (btns.length > 0) btns[0].forceActiveFocus();
            } else if (idx >= 0 && idx < btns.length - 1) {
                // Move down through sidebar buttons
                btns[idx + 1].forceActiveFocus();
            } else {
                // Nothing focused → focus play
                playButton.forceActiveFocus();
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            if (idx === 0) {
                // First sidebar button → play
                playButton.forceActiveFocus();
            } else if (idx > 0) {
                // Move up through sidebar buttons
                btns[idx - 1].forceActiveFocus();
            } else {
                playButton.forceActiveFocus();
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            root.backPressed();
            event.accepted = true;
        }
    }
    // Fixed rounded frame for the banner: only the picture inside zooms, so the frame edges and the
    // fade behind the menu stay put next to the sidebar instead of sliding in under it
    Item {
        id: bannerFrame
        anchors { fill: parent; margins: 16 }
        z: 0
        opacity: (bannerImage.status === Image.Ready && root.animationReady) ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        layer.enabled: true
        layer.effect: RoundedMask { maskWidth: bannerFrame.width; maskHeight: bannerFrame.height; radius: Appearance.rounding.normal }
        Image {
            id: bannerImage
            anchors.fill: parent
            source: root._bannerSource
            cache: false
            fillMode: Image.PreserveAspectCrop
            // Decoded near the frame's width, not at 3840×1240 (~19 MB). Width only, in 256 px steps: any new
            // sourceSize decodes it again (Loading: the frame fades out), and the frame's height eases a pixel
            // at a time as the page settles, which made the art flicker. A hero is wider than the frame's
            // shape, so cropped it still covers the frame at full sharpness
            sourceSize.width: Math.ceil(bannerFrame.width * Screen.devicePixelRatio / 256) * 256
            asynchronous: true
            // Slow settle from a slight zoom, no overshoot
            scale: (status === Image.Ready && root.animationReady) ? 1.0 : 1.04
            Behavior on scale { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
        }
        // Trying a background in Customize: its thumbnail at once (the last one kept while the next loads, so going
        // from one to the next doesn't flick back to the page's own), its full size over that once it has come
        Image {
            anchors.fill: parent
            visible: source.toString() !== "" && (status === Image.Ready || status === Image.Loading)
            source: root._try?.hero ?? ""
            fillMode: Image.PreserveAspectCrop
            retainWhileLoading: true
            asynchronous: true
        }
        Image {
            anchors.fill: parent
            visible: source.toString() !== "" && status === Image.Ready
            source: root._try?.heroFull ?? ""
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: bannerImage.sourceSize.width
            asynchronous: true
        }
        // The fades are in the panel's colour: dark shading in dark mode, but in light mode the same
        // amounts would wash the art out white, so there they stay light past the menu's edge
        readonly property bool _light: !Appearance.m3colors.darkmode
        Rectangle { // Fade into the panel behind the menu on the left, keep the art visible on the right
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.05) }
                GradientStop { position: 0.28; color: ColorUtils.transparentize(Appearance.colors.colLayer0, bannerFrame._light ? 0.8 : 0.25) }
                GradientStop { position: 0.6; color: ColorUtils.transparentize(Appearance.colors.colLayer0, bannerFrame._light ? 1 : 0.75) }
                GradientStop { position: 1.0; color: ColorUtils.transparentize(Appearance.colors.colLayer0, bannerFrame._light ? 1 : 0.6) }
            }
        }
        Rectangle { // Slight shading at the bottom
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * 0.4
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: ColorUtils.transparentize(Appearance.colors.colLayer0, bannerFrame._light ? 0.9 : 0.5) }
            }
        }
    }
    Item {
        id: particleContainer
        anchors { fill: parent; margins: 16 }
        z: 1
        layer.enabled: root.animationReady && root._arrived
        layer.effect: RoundedMask { maskWidth: particleContainer.width; maskHeight: particleContainer.height; radius: Appearance.rounding.normal }
        Loader {
            anchors.fill: parent
            // Every game gets an effect: auto-detected, or the preset picked with the ✦ button ("None" turns it off)
            active: root.animationReady && root._arrived && root._effect !== "none" // Not for a page built ahead
            asynchronous: true
            sourceComponent: GameParticles {
                anchors.fill: parent
                gameId: root.game ? (root.game.id || "") : ""
                // Its strength, from the Customize panel's Effect tab
                readonly property var tweak: { const _ = GameLauncherService.particleTweaksRevision; return GameLauncherService.getParticleTweak(gameId); }
                densityScale: root._try?.density ?? tweak.density // Its sliders while they move
                opacityScale: root._try?.opacity ?? tweak.opacity
                forcePreset: root._try?.effect ?? "" // One pointed at in Customize (Auto there comes resolved)
                gameName: root.game ? (root.game.name || "") : ""
                imageSource: {
                    if (bannerImage.source && bannerImage.source.toString() !== "") return bannerImage.source.toString();
                    const cover = GameLauncherService.localArt(root.game, "boxArt"); // Yours if set, as the grid's
                    if (cover) return cover;
                    if (root.game?.icon?.length > 0 && root.game.icon.startsWith("/")) return root.game.icon;
                    return "";
                }
                active: !GameLauncherService.videoPlaying // Resting while a News video plays
            }
        }
    }
    // The logo waits for the banner behind it: a logo is small and decodes almost at once, a Steam hero
    // (3840×1240) takes a moment, so on their own the logo popped in over an empty panel first. No banner,
    // or one that failed: the logo doesn't wait
    readonly property bool _bannerSettled: root._bannerSource === "" || bannerImage.status === Image.Ready || bannerImage.status === Image.Error
    Image {
        id: logoImage
        readonly property bool shown: status === Image.Ready && root.animationReady && root._bannerSettled
        anchors.centerIn: parent
        // Its shape by what shows (cropped to its visible part, GameLauncherService.logoClip), else the whole file's.
        // Not its implicit size: that follows the size it's given here, a binding loop
        readonly property var crop: GameLauncherService.logoClip(root._logoSource) // (Not "clip": that's Item's own)
        readonly property real aspectRatio: crop ? crop.width / crop.height : sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 1.0
        width: Math.min(parent.width * 0.5, 650)
        height: aspectRatio > 2.5 ? Math.min(parent.height * 0.35, 160)
             : aspectRatio > 1.5  ? Math.min(parent.height * 0.45, 200)
             :                      Math.min(parent.height * 0.5, 250)
        source: root._logoSource
        sourceClipRect: crop ?? Qt.rect(0, 0, 0, 0) // Centred by what shows, not its canvas (empty: the whole file)
        mipmap: true
        cache: false
        fillMode: Image.PreserveAspectFit; asynchronous: true
        visible: status === Image.Ready
        opacity: shown && !tryLogo.visible ? 1.0 : 0.0
        scale: shown ? 1.0 : 0.96
        z: 2
        transform: Translate {
            y: logoImage.shown ? 0 : 6
            Behavior on y { NumberAnimation { duration: 500; easing.type: Easing.OutQuint } }
        }
        Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 500; easing.type: Easing.OutQuint } }
    }
    Image { // Trying a logo in Customize: in the logo's place, the last one kept while the next loads
        id: tryLogo
        anchors.centerIn: parent
        readonly property real aspectRatio: sourceSize.height > 0 ? sourceSize.width / sourceSize.height : 1.0
        width: Math.min(parent.width * 0.5, 650)
        height: aspectRatio > 2.5 ? Math.min(parent.height * 0.35, 160)
             : aspectRatio > 1.5  ? Math.min(parent.height * 0.45, 200)
             :                      Math.min(parent.height * 0.5, 250)
        source: root._try?.logo ?? ""
        visible: source.toString() !== "" && (status === Image.Ready || status === Image.Loading) && root.animationReady
        fillMode: Image.PreserveAspectFit
        retainWhileLoading: true
        asynchronous: true
        mipmap: true
        z: 2
    }
    MaterialSymbol {
        anchors.centerIn: parent
        text: "videogame_asset"
        iconSize: 64
        color: Appearance.colors.colOnSurfaceVariant
        visible: (root._bannerSource === "" && root._logoSource === "")
              || (bannerImage.status === Image.Error && logoImage.status === Image.Error)
        z: 2
    }
    GlassEdge { // The art's edge, as the panels' pictures
        anchors.fill: bannerFrame
        radius: Appearance.rounding.normal
        z: 8
        opacity: bannerFrame.opacity
    }
    Rectangle {
        id: sidebarPanel
        anchors { left: parent.left; leftMargin: 16; top: parent.top; topMargin: 16; bottom: parent.bottom; bottomMargin: 16 }
        width: sidebarContent.width + 28
        color: "transparent"; z: 5
        // Base fill behind the Play button and menu, curving out into the art at the top and bottom of its right edge
        // (as the bar's drawers curve into the bar), so the art's corners round off where it meets the rail. Pushed 1px
        // past the art on the outer edges so its antialiased corner can't show through as a thin arc.
        // Glass panels off: drawn in the panel's colour. On: only the shape, the mask for the frost under it
        Shape {
            id: railShape
            readonly property real r: 28 // The curves out into the art (rounder than the corners: the rail's the big shape)
            readonly property real rl: Appearance.rounding.normal // The rail's own left corners
            readonly property real edge: width - r // The rail's right edge
            x: -1; y: -1
            width: parent.width + 1 + r; height: parent.height + 2
            visible: !Appearance.colors.glassOn
            layer.enabled: Appearance.colors.glassOn
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: Appearance.colors.glassOn ? "white" : Appearance.m3colors.m3background
                strokeWidth: -1
                startX: railShape.rl; startY: 0
                PathLine { x: railShape.width; y: 0 }
                PathArc { x: railShape.edge; y: railShape.r; radiusX: railShape.r; radiusY: railShape.r; direction: PathArc.Counterclockwise }
                PathLine { x: railShape.edge; y: railShape.height - railShape.r }
                PathArc { x: railShape.width; y: railShape.height; radiusX: railShape.r; radiusY: railShape.r; direction: PathArc.Counterclockwise }
                PathLine { x: railShape.rl; y: railShape.height }
                PathArc { x: 0; y: railShape.height - railShape.rl; radiusX: railShape.rl; radiusY: railShape.rl }
                PathLine { x: 0; y: railShape.rl }
                PathArc { x: railShape.rl; y: 0; radiusX: railShape.rl; radiusY: railShape.rl }
            }
        }
        // Glass: the game art under the rail, frosted, under the rail's tint at 80 % (the art is far brighter than
        // what's behind the rest of the panel). Hyprland can't blur what the shell draws itself, so the frost is the
        // art decoded small and scaled back up (no blur shader: a blur layer on the launcher hung the GPU before)
        Item {
            visible: Appearance.colors.glassOn
            x: railShape.x; y: railShape.y; width: railShape.width; height: railShape.height
            opacity: bannerFrame.opacity
            clip: true
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: railShape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0 // Keeps the edge antialiased
            }
            FrostArt { artX: 1; artY: 1 } // Lined up with the art's frame (the shape reaches a pixel past the rail)
        }
        Canvas { // A soft shadow cast onto the art beside the rail, so the rail reads as glass laid over the picture. It
            // follows the edge round both curves: a fade down the straight part, and in each curve one from the curve in
            // toward its centre, eased out and gone by three quarters of the way, so they meet seamlessly and end softly.
            // Painted once (again only when the rail changes size)
            readonly property real r: railShape.r
            x: parent.width; y: railShape.y
            width: r; height: railShape.height
            z: -1 // Under the rail's frost
            opacity: bannerFrame.opacity
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const c = getContext("2d");
                c.reset();
                const r = width, h = height;
                // Strength by how far out from the edge, as a fraction of r: eased, nothing from 0.75
                const stops = [[0, 0.5], [0.25, 0.2], [0.5, 0.05], [0.75, 0]];
                const lin = c.createLinearGradient(0, 0, r, 0);
                for (const [p, a] of stops) lin.addColorStop(p, `rgba(0,0,0,${a})`);
                c.fillStyle = lin;
                c.fillRect(0, r, r, h - 2 * r);
                for (const cy of [r, h - r]) { // The curves: a quarter circle each, its gradient from the curve inward
                    const rad = c.createRadialGradient(r, cy, 0, r, cy, r);
                    for (const [p, a] of stops) rad.addColorStop(1 - p, `rgba(0,0,0,${a})`);
                    c.fillStyle = rad;
                    c.beginPath();
                    c.moveTo(r, cy);
                    if (cy === r) c.arc(r, cy, r, Math.PI, 1.5 * Math.PI, false);
                    else c.arc(r, cy, r, 0.5 * Math.PI, Math.PI, false);
                    c.closePath();
                    c.fill();
                    // Toward the tip, where the curve thins to nothing along the art's edge, its shadow goes too: near
                    // the tip the curve runs close to the shadow's side, where it'd stop in a line. Taken out from 30 %
                    // of the way from the straight edge to the tip, all of it by 85 %
                    c.save();
                    c.clip();
                    c.globalCompositeOperation = "destination-out";
                    const tip = cy === r ? 0 : h;
                    const out = c.createLinearGradient(0, cy, 0, tip);
                    out.addColorStop(0.3, "rgba(0,0,0,0)");
                    out.addColorStop(0.85, "rgba(0,0,0,1)");
                    c.fillStyle = out;
                    c.fillRect(0, Math.min(cy, tip), r, r);
                    c.restore();
                }
            }
        }
        Shape { // A fine light down the rail's edge and round both curves. Where a side menu leaves the edge it parts, and
            // the menu's own light (SideDrawer's rim) carries it out round the menu and back
            id: railRim
            // The gap, in this shape's coordinates (it sits a pixel above the panel): the menu's joins, top and bottom
            readonly property Item menu: root._sideMenuShown
            readonly property real gapTop: menu ? menu._rim[0].y + 1 : height / 2
            readonly property real gapBottom: menu ? menu._rim[15].y + 1 : height / 2
            x: railShape.x; y: railShape.y; width: railShape.width; height: railShape.height
            opacity: bannerFrame.opacity
            preferredRendererType: Shape.CurveRenderer
            RimPath {
                startX: railShape.width; startY: 0.5
                PathArc { x: railShape.edge + 0.5; y: railShape.r; radiusX: railShape.r - 0.5; radiusY: railShape.r - 0.5; direction: PathArc.Counterclockwise }
                PathLine { x: railShape.edge + 0.5; y: Math.max(railShape.r, railRim.gapTop) }
            }
            RimPath {
                startX: railShape.edge + 0.5; startY: Math.min(railShape.height - railShape.r, railRim.gapBottom)
                PathLine { x: railShape.edge + 0.5; y: railShape.height - railShape.r }
                PathArc { x: railShape.width; y: railShape.height - 0.5; radiusX: railShape.r - 0.5; radiusY: railShape.r - 0.5; direction: PathArc.Counterclockwise }
            }
        }
    }
    readonly property color _rimColor: ColorUtils.transparentize("white", 0.84) // The rail's edge light, and its menus'
    // A stretch of that light: flat ends, so where the rail's meets a menu's they join exactly (square caps overlapped
    // as a brighter dot)
    component RimPath: ShapePath {
        fillColor: "transparent"
        strokeColor: root._rimColor
        strokeWidth: 1
        capStyle: ShapePath.FlatCap
        joinStyle: ShapePath.RoundJoin
    }
    // The side menu out of the rail, if any (its edge light takes over from the rail's where it joins)
    readonly property Item _sideMenuShown: [moreMenu, launchMenu, webMenu, libraryMenu, tagMenuPopup].find(d => d.visible && d._shown >= 1) ?? null
    readonly property var _rimNone: Array(16).fill(Qt.point(0, 0)) // A side menu's light points while it's tucked away
    readonly property real _railClear: railShape.r + 20 + 14 // How far the side menus keep from the rail's top and foot
    readonly property real _rowGap: 2 // Between the rail's rows: joined
    readonly property real _wellPad: 0 // Round the rows (straight in the rail's well, as Play and the strip)
    // The rows share out the room between the strip and the rail's foot (at least 44 px each), so the well reaches as far
    // down the rail as Play is from its top. Whole pixels at rest (crisp), but not while the launcher grows into the
    // page (400 → 420 px from the grid): rounded down, every row stepped a pixel at a time and the lower ones jumped
    readonly property real _railRowH: {
        const n = Math.max(1, sidebarRepeater.count);
        const foot = sidebarPanel.y + sidebarPanel.height - 18 - root._wellPad; // The well's foot, less its padding
        const room = foot - (sidebarContent.y + railWell.y + root._wellPad) - (n - 1) * root._rowGap;
        const share = room / n;
        return Math.max(44, Number.isInteger(root.height) ? Math.floor(share) : share); // Moving: a fraction of a pixel
    }
    // What a Lutris game runs with (a game added by hand: only that it's a Flatpak), for the facts and their About
    readonly property string _runnerLabel: {
        const id = game?.id ?? "";
        if (!id.startsWith("lutris_") && !id.startsWith("custom_")) return "";
        if (game.flatpakId) return "Flatpak";
        if (id.startsWith("custom_")) return "";
        const names = { "linux": "Native Linux", "wine": "Wine", "steam": "Steam", "dosbox": "DOSBox",
                        "libretro": "RetroArch", "scummvm": "ScummVM", "web": "Browser", "flatpak": "Flatpak" };
        const r = game.runner || "";
        return names[r] ?? (r ? r.charAt(0).toUpperCase() + r.slice(1) : "");
    }
    readonly property bool _runsNatively: game?.runner === "linux" || !!game?.flatpakId
    // A Lutris game's Steam app id, from its lutris.net entry: with one, its menu has Steam's News, Achievements
    // and ProtonDB rows (the lookups take the id, not the store)
    readonly property string _lutrisSteamId: {
        const _ = GameLauncherService.metadataCacheRevision;
        return (game?.id ?? "").startsWith("lutris_") ? GameLauncherService.steamAppId(game) : "";
    }
    on_LutrisSteamIdChanged: if (_arrived) _loadSteamRows()
    function _loadSteamRows() {
        if (root._lutrisSteamId === "") return;
        GameLauncherService.loadNews(game);
        GameLauncherService.loadAchievements(game);
    }
    // A Lutris game's files: a Flatpak's data folder (its game folder is often empty), else its game folder.
    // The Files row opens it
    readonly property string _filesDir: game?.flatpakId ? `${Quickshell.env("HOME")}/.var/app/${game.flatpakId}` : (game?.gameDir ?? "")
    // ─── Facts (top-right): capsules of what changes: how it runs (Lutris), an update since you last played,
    // ProtonDB, hours, players (the rating and the update lit in their colours). Not the install status: the Play
    // button says it. ⓘ (pointed at or clicked) opens the rest in a well under them at the same width: last played,
    // size, where it's from, then About: the score, who made it, when, what it runs on and what it is ───
    readonly property var _pillFacts: {
        if (!game) return [];
        const out = [];
        if (root._runnerLabel !== "")
            out.push({ icon: root._runsNatively ? "terminal" : "wine_bar", value: root._runnerLabel });
        if (root.installState === "installed" && GameClips.gameId !== game.id && !root._modsOnly
                && GameLauncherService.updatedSincePlayed(game)) // Patched since you last played: news, in the tertiary
            out.push({ icon: "new_releases", value: Translation.tr("Updated"), name: root._ago(game.lastUpdated * 1000), accent: Appearance.colors.colTertiary });
        const tier = game.protondbTier || "";
        if (tier !== "")
            out.push({ icon: "science", value: tier.charAt(0).toUpperCase() + tier.slice(1), accent: root._tierColor(tier), tier: true });
        if (game.playtime > 0) {
            const h = Math.floor(game.playtime / 60);
            out.push({ icon: "timer", value: h > 0 ? `${h} h` : `${game.playtime} min`, name: Translation.tr("played") });
        }
        // Players in it right now (Steam's count; not for games it doesn't count)
        const players = GameLauncherService.playerCount(game); // Re-read as the counts come in (the binding sees playerCounts)
        if (players > 0)
            out.push({ icon: "group", value: _thousands(players), name: Translation.tr("playing"), live: true }); // Live: a pulsing dot
        // Lutris: how many have it on lutris.net, in the same spot
        const lutrisUsers = game.id.startsWith("lutris_") ? (root._currentMetadata?.userCount ?? 0) : 0;
        if (lutrisUsers > 0)
            out.push({ icon: "group", value: _thousands(lutrisUsers), name: Translation.tr("on Lutris") });
        return out;
    }
    // The rail's glass tint (at 92 % over the art), shared with the menus that slide out of it: the panel's colour
    // leaning a touch to the accent, as the frame around picks up the wallpaper's hue through its glass
    readonly property color railTint: ColorUtils.mix(Appearance.m3colors.m3background, Appearance.colors.colPrimary, 0.96)
    // ProtonDB's tiers in their own colours, as protondb.com shows them (other ratings: the accent)
    function _tierColor(tier) {
        return ({ platinum: Appearance.readable("#c8d4e3"), gold: Appearance.readable("#f2c14e"), silver: Appearance.readable("#b8bec7"), bronze: Appearance.readable("#cd8b52"), borked: Appearance.colors.colError })[tier]
            ?? Appearance.colors.colPrimary;
    }
    function _thousands(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
    property bool factsOpen: false
    Timer { id: factsCloseTimer; interval: 250; onTriggered: root.factsOpen = factsHover.hovered }
    // ⓘ opens wide, not tall: Details and About in two wells side by side, the tab growing left from the
    // chips' width to theirs
    readonly property real _detailsWidth: Math.min(320, Math.max(240, _extrasNeed + 16)) // The rows and the well past them
    readonly property real _aboutWidth: 282
    readonly property real _openWidth: Math.max(_chipsNeed,
        (_hasDetails ? _detailsWidth : 0) + (_hasDetails && _hasBlurb ? 8 : 0) + (_hasBlurb ? _aboutWidth : 0))
    // Measured when a chip or row comes, goes or changes size (a binding over itemAt() missed rows made
    // again: with no chips, the tab stayed as narrow as the ⓘ). callLater runs it once for many
    property real _chipsNeed: 0 // The chips' own widths, the ⓘ and the gaps
    property real _extrasNeed: 0 // The widest detail row's own width (label, value), not the width it's given
    readonly property real _factsGap: 2 // Between the facts' pieces: joined
    // About the game (the store's or Lutris's details, what it runs on), under the extras behind ⓘ
    readonly property string _devs: _currentMetadata?.developers?.join(", ") ?? ""
    readonly property string _pubs: _currentMetadata?.publishers?.join(", ") ?? ""
    readonly property bool _isLutrisGame: game?.id?.startsWith("lutris_") ?? false
    readonly property var _genres: _currentMetadata?.genres ?? [] // The store's or Lutris's, as capsules at About's foot
    // "25 Mar, 2013" (Steam's) without the comma
    readonly property string _releaseDate: (_currentMetadata?.releaseDate ?? "").replace(/^(\d{1,2} \S+), (\d{4})$/, "$1 $2")
    // The Details well: what's yours (last played, size, where from), then who made it, when, what it runs on
    readonly property bool _hasDetails: _extraStats.length > 0 || _devs !== "" || _pubs !== "" || _runnerLabel !== ""
        || _releaseDate !== "" || (_isLutrisGame && (_currentMetadata?.platforms ?? []).length > 0)
    // The About well: the score, what it is, its genres
    readonly property bool _hasBlurb: _currentMetadata?.metacritic != null || (_currentMetadata?.description ?? "") !== "" || _genres.length > 0
    readonly property bool _hasMore: _hasDetails || _hasBlurb // ⓘ shows, and opens something
    on_HasMoreChanged: Qt.callLater(_measureFacts)
    function _measureFacts() {
        if (!chipsRepeater) return; // Called later: the page may be gone (a reload)
        let c = (root._hasMore ? 40 : -root._factsGap) + 7; // + the row's padding in its well
        for (let i = 0; i < chipsRepeater.count; i++) c += (chipsRepeater.itemAt(i)?.implicitWidth ?? 0) + root._factsGap;
        let e = 0;
        const detailsCol = extrasLoader.item?.details; // Made once ⓘ opens, measured then
        for (const row of detailsCol?.children ?? []) if (row.visible && row.needed !== undefined) e = Math.max(e, row.needed);
        root._chipsNeed = c;
        root._extrasNeed = e;
    }
    // The facts: a tab tucked into the art's top-right corner, curving out into the art's top edge on its left (frost,
    // edge light and shadow as the rail's), its foot running straight out to the art's right edge. The chips sit in a
    // well; ⓘ grows the tab left and down, Details and About opening in two more wells under them
    Item {
        id: factsPiece
        // The curves out into the art: 24, so with its free corner (24 too, closed) they fill its 48 px side as one S,
        // no straight bit between (the rail's 28 + 18 left a kink, and overlapped when it was slimmer)
        readonly property real r: 24
        readonly property real cr: Appearance.rounding.normal // Its corner in the art's corner, rounded as the art is
        // Its own free corner, round the well inside it 5 px in: the chips' (19) closed, Details' (22) open. Never more
        // than the side has room for under the curve
        readonly property real rb: Math.max(0, Math.min(27, height - r))
        // The chips in a well of their own (12-05), as the two that open under them: 5 px of glass round all three
        readonly property real padX: 5
        readonly property real padY: 5
        visible: infoCard.visible
        opacity: infoCard.opacity
        anchors { top: bannerFrame.top; right: bannerFrame.right }
        width: infoCard.width + padX * 2
        height: infoCard.height + padY * 2
        z: 9
        // Its outline, from r left of it: the curve, its corner in the art's, the foot, its free corner. Glass panels
        // off: drawn in the panel's colour. On: only the shape, the frost's mask
        Shape {
            id: factsShape
            readonly property real leftX: factsPiece.r // Its left edge, in here
            readonly property real rightX: factsPiece.r + factsPiece.width // Its right edge (the art's)
            readonly property real footY: factsPiece.height
            x: -factsPiece.r
            width: factsPiece.width + factsPiece.r; height: factsPiece.height
            visible: !Appearance.colors.glassOn
            layer.enabled: Appearance.colors.glassOn
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: Appearance.colors.glassOn ? "white" : Appearance.m3colors.m3background
                strokeWidth: -1
                startX: 0; startY: 0
                PathLine { x: factsShape.rightX - factsPiece.cr; y: 0 }
                PathArc { x: factsShape.rightX; y: factsPiece.cr; radiusX: factsPiece.cr; radiusY: factsPiece.cr }
                PathLine { x: factsShape.rightX; y: factsShape.footY }
                PathLine { x: factsShape.leftX + factsPiece.rb; y: factsShape.footY }
                PathArc { x: factsShape.leftX; y: factsShape.footY - factsPiece.rb; radiusX: factsPiece.rb; radiusY: factsPiece.rb }
                PathLine { x: factsShape.leftX; y: factsPiece.r }
                PathArc { x: 0; y: 0; radiusX: factsPiece.r; radiusY: factsPiece.r; direction: PathArc.Counterclockwise }
            }
        }
        Canvas { // Its shadow on the art, as the rail's: down its left side, round its free corner, along its foot, and
            // into the curve (fading out toward its tip). Painted again only as it changes size (ⓘ growing it)
            id: factsShadow
            readonly property real s: factsPiece.r // How far it reaches
            x: factsShape.x - s; y: 0
            width: factsShape.width + s; height: factsShape.height + s
            z: -1
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const c = getContext("2d");
                c.reset();
                const s = factsShadow.s, r = factsPiece.r, rb = factsPiece.rb;
                const L = s + factsShape.leftX, R = s + factsShape.rightX, H = factsShape.footY;
                const stops = [[0, 0.5], [0.25, 0.2], [0.5, 0.05], [0.75, 0]]; // As the rail's
                function fade(g, flip) { for (const [p, a] of stops) g.addColorStop(flip ? 1 - p : p, `rgba(0,0,0,${a})`); return g; }
                // Down its left side, and along its foot
                c.fillStyle = fade(c.createLinearGradient(L, 0, L - s, 0), false);
                c.fillRect(L - s, r, s, H - rb - r);
                c.fillStyle = fade(c.createLinearGradient(0, H, 0, H + s), false);
                c.fillRect(L + rb, H, R - L - rb, s);
                // Round its free corner
                c.fillStyle = fade(c.createRadialGradient(L + rb, H - rb, rb, L + rb, H - rb, rb + s), false);
                c.beginPath(); c.moveTo(L + rb, H - rb); c.arc(L + rb, H - rb, rb + s, 0.5 * Math.PI, Math.PI, false); c.closePath(); c.fill();
                // Into the curve: from the curve in toward its centre, gone toward the tip
                const cx = L - r, cy = r;
                c.fillStyle = fade(c.createRadialGradient(cx, cy, 0, cx, cy, r), true);
                c.beginPath(); c.moveTo(cx, cy);
                c.arc(cx, cy, r, 1.5 * Math.PI, 2 * Math.PI, false); // The quarter between the curve and its tip
                c.closePath(); c.fill();
                c.clip();
                c.globalCompositeOperation = "destination-out";
                const out = c.createLinearGradient(0, cy, 0, cy - r);
                out.addColorStop(0.3, "rgba(0,0,0,0)");
                out.addColorStop(0.85, "rgba(0,0,0,1)");
                c.fillStyle = out;
                c.fillRect(cx, cy - r, r, r);
            }
        }
        Item { // Glass: the frosted art in its shape, as the rail's
            id: factsFrost
            visible: Appearance.colors.glassOn
            x: factsShape.x; width: factsShape.width; height: factsShape.height
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: factsShape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0 // Keeps the edge antialiased
            }
            // Where it sits on the art, worked out again as it grows and the page moves
            readonly property point _origin: { void factsPiece.x; void factsPiece.height; void bannerFrame.width; return factsFrost.mapToItem(bannerFrame, 0, 0); }
            FrostArt { artX: -factsFrost._origin.x; artY: -factsFrost._origin.y }
        }
        Shape { // The rail's edge light along its free edges, from the curve's tip out to the art's right edge
            x: factsShape.x; width: factsShape.width; height: factsShape.height
            preferredRendererType: Shape.CurveRenderer
            RimPath {
                startX: 0; startY: 0.5
                PathArc { x: factsShape.leftX - 0.5; y: factsPiece.r; radiusX: factsPiece.r - 0.5; radiusY: factsPiece.r - 0.5 }
                PathLine { x: factsShape.leftX + 0.5; y: factsShape.footY - factsPiece.rb }
                PathArc { x: factsShape.leftX + factsPiece.rb; y: factsShape.footY - 0.5; radiusX: factsPiece.rb - 0.5; radiusY: factsPiece.rb - 0.5; direction: PathArc.Counterclockwise }
                PathLine { x: factsShape.rightX; y: factsShape.footY - 0.5 }
            }
        }
        GlassWell { // The chips' well: the row's own size (its padding is the 5 px round the capsules)
            anchors { right: parent.right; rightMargin: factsPiece.padX; top: parent.top; topMargin: factsPiece.padY }
            width: factsRow.width
            height: factsRow.height
            radius: height / 2
        }
    }
    Column {
        id: infoCard
        anchors { right: factsPiece.right; rightMargin: factsPiece.padX; top: factsPiece.top; topMargin: factsPiece.padY }
        spacing: 5
        visible: root._pillFacts.length > 0 || root._hasMore
        z: 10
        HoverHandler { // Open while the pointer is on the chips or the rows; a moment's grace on the way out
            id: factsHover
            onHoveredChanged: {
                if (hovered && root._hasMore) { factsCloseTimer.stop(); root.factsOpen = true; }
                else factsCloseTimer.restart();
            }
        }
        opacity: root.animationReady ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        Row {
            id: factsRow
            z: 1 // Over the columns, which slide out from under it
            x: parent.width - width // Pinned right: the tab grows left from them
            spacing: root._factsGap
            leftPadding: 5 // Inside the chips' well: 5 px round the capsules (the ⓘ's own 3 px make its 5 on the right)
            rightPadding: 2
            Repeater {
                id: chipsRepeater
                model: root._pillFacts
                onItemAdded: Qt.callLater(root._measureFacts)
                onItemRemoved: Qt.callLater(root._measureFacts)
                Item {
                    id: factItem
                    required property var modelData
                    required property int index
                    readonly property bool litChip: !!modelData.accent // The rating and an update: tinted in their colour
                    readonly property color tone: modelData.accent ?? Appearance.colors.colPrimary
                    // A disc at the left end (4 px in), the words after it, 14 px to the end
                    implicitWidth: factChip.implicitWidth + 18
                    onImplicitWidthChanged: Qt.callLater(root._measureFacts)
                    width: implicitWidth
                    height: 38
                    Rectangle { // A piece of one capsule: round only at its ends (the ⓘ is its right end when there)
                        readonly property real leftR: factItem.index === 0 ? height / 2 : 5
                        readonly property real rightR: factItem.index === chipsRepeater.count - 1 && !root._hasMore ? height / 2 : 5
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        height: 32
                        topLeftRadius: leftR; bottomLeftRadius: leftR; topRightRadius: rightR; bottomRightRadius: rightR
                        color: factItem.litChip ? ColorUtils.transparentize(factItem.tone, 0.8) : Appearance.ink(0.05)
                    }
                    Row {
                        id: factChip
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        FactDisc { // Solid in its colour with a glow when lit or live, else quiet
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: factItem.modelData.icon
                            tone: factItem.tone
                            live: !!factItem.modelData.live
                            quiet: !factItem.litChip && !factItem.modelData.live
                            glow: !quiet
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: factItem.modelData.value
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.family: Appearance.font.family.numbers
                            font.weight: Font.DemiBold
                            font.variableAxes: ({}) // Not Roboto Flex's tuning
                            color: factItem.litChip ? ColorUtils.mix(factItem.tone, Appearance.colors.colInk, 0.5) : Appearance.colors.colOnLayer3
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !!factItem.modelData.name
                            text: factItem.modelData.name ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
            Item { // ⓘ: the capsule's right end. Pointed at or clicked, the rest opens; tinted with a solid glowing disc (×) while it's out
                visible: root._hasMore
                width: 40; height: 38
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 32
                    topLeftRadius: chipsRepeater.count > 0 ? 5 : height / 2; bottomLeftRadius: topLeftRadius
                    topRightRadius: height / 2; bottomRightRadius: height / 2
                    color: root.factsOpen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(infoTap.pressed ? 0.12 : 0.05)
                }
                Rectangle { // The disc's glow while open
                    anchors { centerIn: parent; horizontalCenterOffset: -2 }
                    width: 31; height: 31; radius: width / 2
                    visible: root.factsOpen
                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                }
                Rectangle {
                    anchors { centerIn: parent; horizontalCenterOffset: -2 }
                    width: 24; height: 24; radius: 12
                    color: root.factsOpen ? Appearance.colors.colPrimary : Appearance.ink(0.09)
                }
                MaterialSymbol {
                    anchors { centerIn: parent; horizontalCenterOffset: -2 }
                    text: root.factsOpen ? "close" : "info"
                    iconSize: 16
                    fill: 1
                    color: root.factsOpen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurfaceVariant
                }
                TapHandler {
                    id: infoTap
                    onTapped: { factsCloseTimer.stop(); root.factsOpen = !root.factsOpen; }
                }
            }
        }
        Item { // ⓘ: Details and About in two wells side by side, sliding out from under the chips on the bar
            // drawers' curve (and their timing) as the tab widens to them. As tall as the art allows, then it scrolls
            id: extrasDrawer
            property real progress: root.factsOpen ? 1 : 0
            Behavior on progress {
                NumberAnimation {
                    duration: root.factsOpen ? Appearance.animationCurves.drawerOpenDuration : Appearance.animationCurves.drawerCloseDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.factsOpen ? Appearance.animationCurves.drawerOpen : Appearance.animationCurves.drawerClose
                }
            }
            readonly property real _p: Math.min(1, progress)
            readonly property real maxHeight: Math.max(120, bannerFrame.height - 38 - 5 - factsPiece.padY * 2 - 24)
            readonly property real fullHeight: Math.min(extrasLoader.item?.contentHeight ?? 0, maxHeight)
            width: root._chipsNeed + (root._openWidth - root._chipsNeed) * _p
            height: fullHeight * _p
            visible: progress > 0
            clip: true
            Loader { // Made the first time ⓘ opens (most pages never open it), then kept
                id: extrasLoader
                property bool made: false
                active: made || root.factsOpen
                onLoaded: root._measureFacts() // Measured before it draws: the tab widens to the rows
                Connections { target: root; function onFactsOpenChanged() { if (root.factsOpen) extrasLoader.made = true; } }
                sourceComponent: Flickable {
                    id: extrasFlick
                    readonly property Item details: detailsCol // For _measureFacts
                    x: extrasDrawer.width - width // Pinned right, as the chips
                    width: root._openWidth
                    height: extrasDrawer.fullHeight
                    y: extrasDrawer.fullHeight * (extrasDrawer._p - 1)
                    contentHeight: extrasRow.implicitHeight
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    // Its edges fade while there's more to scroll to (only then: no layer when it fits)
                    layer.enabled: !(atYBeginning && atYEnd)
                    layer.effect: ScrollFadeMask { topActive: !extrasFlick.atYBeginning; bottomActive: !extrasFlick.atYEnd }
                    Row {
                        id: extrasRow
                        x: parent.width - width
                        spacing: 8
                        // Both wells as tall as the taller one's contents
                        readonly property real wellHeight: Math.max(root._hasDetails ? detailsCol.implicitHeight : 0,
                            root._hasBlurb ? aboutCol.implicitHeight + (genreFlow.visible ? genreFlow.height + 10 : 0) : 0) + 16
                        GlassWell { // Details: what's yours (last played, size, where from), then what the store knows
                            visible: root._hasDetails
                            radius: 22
                            width: root._detailsWidth
                            height: extrasRow.wellHeight
                            Column {
                                id: detailsCol
                                x: 8; y: 8
                                width: parent.width - 16
                                spacing: 2 // One joined stack: FactRow rounds the first and last shown
                                Repeater {
                                    model: root._extraStats
                                    onItemAdded: Qt.callLater(root._measureFacts)
                                    onItemRemoved: Qt.callLater(root._measureFacts) // (Its count also decides the ⓘ)
                                    FactRow {
                                        required property var modelData
                                        iconName: modelData.icon
                                        label: modelData.label
                                        value: modelData.value
                                        progress: modelData.progress ?? -1
                                    }
                                }
                                // Who made it: one row when the developer is the publisher too
                                FactRow { iconName: "code"; label: root._devs === root._pubs ? Translation.tr("Made by") : Translation.tr("Developer"); value: root._devs }
                                FactRow { iconName: "storefront"; label: Translation.tr("Publisher"); value: root._pubs !== root._devs ? root._pubs : "" }
                                FactRow { iconName: "calendar_month"; label: Translation.tr("Released"); value: root._releaseDate }
                                // Lutris games: what the Lutris database knows (Steam games have the store's details above)
                                FactRow { iconName: "devices"; label: Translation.tr("Platforms"); value: root._isLutrisGame ? (root._currentMetadata?.platforms ?? []).join(", ") : "" }
                                FactRow { iconName: root._runsNatively ? "terminal" : "wine_bar"; label: Translation.tr("Runs on"); value: root._runnerLabel }
                            }
                        }
                        GlassWell { // About: the score, what it is, its genres at the foot
                            visible: root._hasBlurb
                            radius: 22
                            width: root._aboutWidth
                            height: extrasRow.wellHeight
                            Column {
                                id: aboutCol
                                x: 8; y: 8
                                width: parent.width - 16
                                spacing: 8
                                Item { // Metacritic: a capsule, the score in a solid accent disc, what it means beside it
                                    id: scorePiece
                                    readonly property int score: root._currentMetadata?.metacritic ?? 0
                                    visible: root._currentMetadata?.metacritic != null
                                    width: parent.width
                                    height: 44
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: height / 2
                                        color: Appearance.ink(0.05)
                                    }
                                    Rectangle {
                                        x: 4; anchors.verticalCenter: parent.verticalCenter
                                        width: 36; height: 36; radius: 18
                                        color: Appearance.colors.colPrimary
                                        StyledText {
                                            anchors.centerIn: parent
                                            text: scorePiece.score
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            font.family: Appearance.font.family.numbers
                                            font.variableAxes: ({}) // Not Roboto Flex's tuning
                                            font.weight: Font.Bold
                                            color: Appearance.colors.colOnPrimary
                                        }
                                    }
                                    Column {
                                        x: 50; anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1
                                        StyledText {
                                            text: scorePiece.score >= 75 ? Translation.tr("Favorable reviews")
                                                : scorePiece.score >= 50 ? Translation.tr("Mixed reviews") : Translation.tr("Unfavorable reviews")
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            font.weight: Font.Medium
                                            color: Appearance.colors.colOnLayer3
                                        }
                                        StyledText {
                                            text: "Metacritic"
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            color: Appearance.colors.colSubtext
                                        }
                                    }
                                }
                                StyledText { // What it is
                                    visible: text !== ""
                                    width: parent.width
                                    leftPadding: 6; rightPadding: 6
                                    text: GameLauncherService.decodeEntities(root._currentMetadata?.description ?? "")
                                    textFormat: Text.PlainText // Store text, never markup
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                    wrapMode: Text.Wrap
                                    lineHeight: 1.2
                                }
                            }
                            Flow { // Its genres at the well's foot, joined pieces (round only at the ends)
                                id: genreFlow
                                visible: root._genres.length > 0
                                x: 8; y: parent.height - height - 8
                                width: parent.width - 16
                                spacing: 2
                                Repeater {
                                    id: genreRepeater
                                    model: root._genres
                                    Rectangle {
                                        required property string modelData
                                        required property int index
                                        readonly property real leftR: index === 0 ? height / 2 : 5
                                        readonly property real rightR: index === genreRepeater.count - 1 ? height / 2 : 5
                                        width: genreText.implicitWidth + 20; height: 26
                                        topLeftRadius: leftR; bottomLeftRadius: leftR; topRightRadius: rightR; bottomRightRadius: rightR
                                        color: Appearance.ink(0.05)
                                        StyledText {
                                            id: genreText
                                            anchors.centerIn: parent
                                            text: parent.modelData
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            color: Appearance.colors.colOnLayer3
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    // A download's size as Steam counts it (1000s), in the rail's line and the Downloaded row
    function _dlSize(b) { return b >= 1e9 ? (b / 1e9).toFixed(1) + " GB" : b >= 1e6 ? Math.round(b / 1e6) + " MB" : Math.max(0, Math.round(b / 1e3)) + " KB"; }
    function _fmtBytes(b) {
        const u = ["B", "KB", "MB", "GB", "TB"]; let i = 0;
        while (b >= 1024 && i < u.length - 1) { b /= 1024; i++; }
        return (i >= 3 ? b.toFixed(1) : Math.round(b)) + " " + u[i];
    }
    property string _installSize: ""
    property string _installSizeFor: ""
    // Installed: measured on disk, with its Workshop mods. Not installed (Steam): what it would take,
    // from Steam's own app cache
    readonly property bool _sizeFromSteam: !(game?.gameDir) && (game?.id?.startsWith("steam_") ?? false)
    // Measured once the page arrives, and again once something changes what's on disk: an install, an update
    // or mods coming in
    readonly property string _sizeKey: game ? [game.id, game.gameDir || "", installState, root._modsOnly].join("|") : ""
    on_SizeKeyChanged: if (_arrived) _measureSize()
    function _measureSize() {
        const key = _sizeKey;
        if (!game || _installSizeFor === key) return;
        if (game.gameDir || game.flatpakId) { // (A Flatpak added by hand has no game folder, only its data)
            _installSizeFor = key; _installSize = "…";
            sizeProc.modsDir = GameLauncherService.steamPaths(game)?.mods ?? "";
            sizeProc.command = ["du", "-sb", ...(game.gameDir ? [game.gameDir] : []), ...(sizeProc.modsDir ? [sizeProc.modsDir] : []),
                                ...(game.flatpakId ? [root._filesDir] : [])]; // A Flatpak's data
            sizeProc.running = true;
        } else if (_sizeFromSteam) {
            _installSizeFor = key; _installSize = "…";
            steamSizeProc.command = ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/steam_install_size.py"), game.id.substring(6)];
            steamSizeProc.running = true;
        }
    }
    Process {
        id: sizeProc
        property string modsDir: ""
        stdout: StdioCollector {
            onStreamFinished: { // "<bytes>\t<path>" per folder; no mods folder just means no line for it
                let game = NaN, mods = 0;
                for (const line of text.trim().split("\n")) {
                    const tab = line.indexOf("\t");
                    const b = parseInt(line);
                    if (tab < 0 || isNaN(b)) continue;
                    if (sizeProc.modsDir !== "" && line.substring(tab + 1) === sizeProc.modsDir) mods = b;
                    else game = (isNaN(game) ? 0 : game) + b; // The game folder and a Flatpak's data
                }
                root._installSize = isNaN(game) ? ""
                    : root._fmtBytes(game + mods) + (mods > 0 ? "  ·  " + root._fmtBytes(mods) + " " + Translation.tr("mods") : "");
            }
        }
    }
    Process {
        id: steamSizeProc
        stdout: StdioCollector {
            onStreamFinished: {
                let r = {}; try { r = JSON.parse(text); } catch (e) {}
                root._installSize = r.size ? root._fmtBytes(r.size) + (r.download ? "  ·  " + root._fmtBytes(r.download) + " " + Translation.tr("download") : "") : "";
            }
        }
    }
    readonly property var _extraStats: {
        if (!game) return [];
        const rows = [];
        if (root._lastPlayedText !== "")
            rows.push({ icon: "history", label: Translation.tr("Last played"), value: root._lastPlayedText });
        const dl = root._downloadPhase === "game" ? root._feedItem : null;
        if (dl && dl.toDownload > 0)
            rows.push({ icon: "download", label: Translation.tr("Downloaded"),
                        value: dl.progress >= 0 ? Translation.tr("%1 of %2").arg(root._dlSize(dl.toDownload * dl.progress)).arg(root._dlSize(dl.toDownload))
                            : root._dlSize(dl.toDownload),
                        progress: dl.progress });
        else if (game.gameDir || game.flatpakId || root._sizeFromSteam)
            rows.push({ icon: "hard_drive", label: root._sizeFromSteam ? Translation.tr("Download size") : Translation.tr("Install size"),
                        value: root._installSize || "…" });
        const src = game.id.startsWith("steam_") ? "Steam" : game.id.startsWith("lutris_") ? "Lutris"
            : game.source === "Custom" ? Translation.tr("Added by you") : (game.source || "");
        if (src) rows.push({ icon: "storefront", label: Translation.tr("From"), value: src });
        return rows;
    }
    GlassWell { // Behind the rail's contents: Play, the strip and the rows, down to the rail's foot
        x: sidebarContent.x - 8
        y: sidebarContent.y + playRow.y - 8
        width: sidebarContent.width + 16
        height: sidebarPanel.y + sidebarPanel.height - 10 - y // 10 from the foot, as from the top
        radius: 24
        z: 5.5 // Over the rail's frost, under its contents
        opacity: bannerFrame.opacity
    }
    Row { // Game actions, laid out under the Play button (slot reserved in sidebarContent)
        id: topLeftButtons
        x: Math.round(sidebarContent.x + actionRowSlot.x)
        y: Math.round(sidebarContent.y + actionRowSlot.y)
        spacing: 2; z: 11
        opacity: bannerFrame.opacity
        RippleButton { // Back to the library: the strip's first piece, round on the left
            id: backBtn
            width: root._stripCell; height: actionRowSlot.height
            buttonRadius: Appearance.rounding.joined; padding: 0
            activeFocusOnTab: true
            colBackground: "transparent"
            colBackgroundHover: "transparent"
            rippleEnabled: false // The piece shows the press
            contentItem: StripCell {
                iconName: "arrow_back"
                back: true
                roundL: true
                hot: backBtn.hovered || backBtn.activeFocus
                pressed: backBtn.down
            }
            StyledToolTip { text: Translation.tr("Back to the library") }
            onClicked: { root.backPressed(); focus = false; }
        }
        ToggleIcon {
            iconName: "star"
            on: { const _ = GameLauncherService.favoritesRevision; return !!game && GameLauncherService.isFavorite(game.id); }
            tip: on ? Translation.tr("Remove from favorites") : Translation.tr("Add to favorites")
            onFlipped: GameLauncherService.toggleFavorite(game.id)
        }
        ToggleIcon {
            iconName: "check_circle"
            on: { const _ = GameLauncherService.completedGamesRevision; return !!game && GameLauncherService.isCompleted(game.id); }
            tip: on ? Translation.tr("Remove from completed") : Translation.tr("Mark as completed")
            onFlipped: GameLauncherService.toggleCompleted(game)
        }
        // --- Tag button with popup menu ---
        RippleButton {
            id: tagIconBtn
            width: root._stripCell; height: actionRowSlot.height
            buttonRadius: Appearance.rounding.joined; padding: 0
            colBackground: "transparent"
            colBackgroundHover: "transparent"
            rippleEnabled: false // The cell shows the press, in its own round shape
            property var gameTags: {
                const _ = GameLauncherService.tagsRevision;
                return game ? GameLauncherService.getGameTags(game.id) : [];
            }
            property bool hasTags: gameTags.length > 0
            contentItem: StripCell {
                iconName: "sell"
                on: tagIconBtn.hasTags || tagMenuPopup.open
                hot: tagIconBtn.hovered || tagIconBtn.activeFocus
                pressed: tagIconBtn.down
                count: tagIconBtn.gameTags.length
            }
            onClicked: { tagMenuPopup.open = !tagMenuPopup.open; if (!tagMenuPopup.open) focus = false; } // (Open, the menu takes the typing)
            StyledToolTip { text: Translation.tr("Tags"); visible: !tagMenuPopup.open && tagIconBtn.hovered }
        }
        ToggleIcon { // The crosshair overlay in this game (services/Crosshair.qml)
            readonly property var games: Config.options.crosshair?.games ?? []
            iconName: "my_location"
            on: !!game && games.indexOf(game.id) >= 0
            tip: on ? Translation.tr("Crosshair on in this game") : Translation.tr("Turn on the crosshair in this game")
            onFlipped: Config.options.crosshair.games = on ? games.filter(id => id !== game.id) : [...games, game.id]
        }
        // --- More: less-used actions in a small labelled menu ---
        RippleButton {
            id: moreBtn
            width: root._stripLastCell; height: actionRowSlot.height; padding: 0
            buttonRadius: Appearance.rounding.joined
            colBackground: "transparent"
            colBackgroundHover: "transparent"
            rippleEnabled: false // The cell shows the press, in its own round shape
            contentItem: StripCell {
                iconName: "more_horiz"
                roundR: true
                on: moreMenu.open
                hot: moreBtn.hovered
                pressed: moreBtn.down
            }
            onClicked: moreMenu.open = !moreMenu.open
            StyledToolTip { text: Translation.tr("More"); visible: !moreMenu.open && moreBtn.hovered }
        }
    }
    // ── Side menus (⋯ and tags): slide out of the left menu's right edge, level with their button ──
    // The ⋯, tags and install-where menus: one at a time
    function _sideMenuOpened(menu) {
        for (const m of [moreMenu, tagMenuPopup, libraryMenu, launchMenu, webMenu]) if (m && m !== menu) m.open = false; // (m: not made yet at start-up)
    }
    SideDrawer {
        id: moreMenu
        paneW: 260 // Same as the tags menu; room for Uninstall's confirm note
        anchorCenterY: topLeftButtons.y + moreBtn.y + moreBtn.height / 2
        opener: moreBtn; exclusive: true
        Item {
            implicitHeight: moreCol.implicitHeight + 36
            MenuWell { anchors { fill: moreCol; margins: -6 } }
            Column {
                id: moreCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 2
                MoreItem {
                    iconName: "folder_open"; label: Translation.tr("Open game folder")
                    // Not when the menu has a Files row (Lutris games without a Steam id, games added by hand)
                    visible: (game?.gameDir ?? "") !== "" && (game.id.startsWith("steam_") || root._lutrisSteamId !== "")
                    onTriggered: Quickshell.execDetached(["xdg-open", game.gameDir])
                }
                MoreItem {
                    iconName: "tune"; label: Translation.tr("Launch options")
                    visible: game?.id?.startsWith("steam_") ?? false
                    onTriggered: { moreMenu.open = false; root.openPanel = "launchOptions"; }
                }
                MoreItem { // The game's art and particle effect: a panel out of the launcher's top (CustomizePanel)
                    iconName: "palette"; label: Translation.tr("Customize")
                    onTriggered: { moreMenu.open = false; root.openPanel = "customize"; }
                }
                MoreItem {
                    // Asks here instead of in Steam: the first click arms it, a second one uninstalls. Steam games
                    // go without opening Steam: straight to it through the shell's Millennium plugin, else it
                    // restarts in the tray if it's open; Lutris still asks itself
                    id: uninstallItem
                    property bool armed: false
                    property bool steamOpen: false
                    readonly property bool isSteam: (game?.source ?? "").toLowerCase() === "steam"
                    // Mid-install it cancels it: the same uninstall stops the download and deletes what's been
                    // downloaded
                    readonly property bool cancels: root._installing
                    iconName: cancels ? "cancel" : "delete_forever"
                    label: armed ? Translation.tr("Click to confirm") : cancels ? Translation.tr("Cancel install") : Translation.tr("Uninstall")
                    value: armed || cancels ? "" : (root._installSize.split("  ·  ")[0].replace("…", "")) // What it frees
                    detail: !armed || !isSteam ? ""
                        : cancels ? Translation.tr("Stops the download · deletes it")
                        : steamOpen && !GameLauncherService.canControlDownloads ? Translation.tr("Restarts Steam · keeps saves")
                        : Translation.tr("Deletes files · keeps saves")
                    filled: armed
                    danger: true
                    closesMenu: armed
                    // Steam games mid-install or mid-update too (Lutris only uninstalls installed games)
                    visible: (["installed", "updateRequired", "updatePaused", "updateQueued"].includes(root.installState)
                              || (isSteam && (root._installing || root.installState === "updating")))
                        && !GameLauncherService.isCustomGame(game?.id)
                    onTriggered: {
                        if (!armed) {
                            armed = true;
                            disarmTimer.restart();
                            return;
                        }
                        armed = false;
                        GameLauncherService.uninstallGame(game);
                    }
                    Timer { id: disarmTimer; interval: 5000; onTriggered: uninstallItem.armed = false }
                    Connections { // Checked when the menu opens, so the note is right before it shows
                        target: moreMenu
                        function onOpenChanged() {
                            if (!moreMenu.open) uninstallItem.armed = false;
                            else if (uninstallItem.isSteam) steamCheck.running = true;
                        }
                    }
                    Component.onCompleted: if (moreMenu.open && isSteam) steamCheck.running = true // The first open: made after its signal
                    Process {
                        id: steamCheck
                        command: ["pgrep", "-x", "steam"]
                        onExited: (exitCode) => uninstallItem.steamOpen = exitCode === 0
                    }
                }
                MoreItem { // A game added by hand: out of the launcher (the app itself stays installed). Click twice, as Uninstall
                    id: removeItem
                    property bool armed: false
                    iconName: "playlist_remove"
                    label: armed ? Translation.tr("Click to confirm") : Translation.tr("Remove from launcher")
                    detail: armed ? Translation.tr("The app stays installed") : ""
                    filled: armed
                    danger: true
                    closesMenu: armed
                    visible: GameLauncherService.isCustomGame(game?.id)
                    onTriggered: {
                        if (!armed) { armed = true; removeDisarm.restart(); return; }
                        armed = false;
                        GameLauncherService.removeCustomGame(game.id);
                        root.backPressed(); // Its page is gone with it
                    }
                    Timer { id: removeDisarm; interval: 5000; onTriggered: removeItem.armed = false }
                    Connections { target: moreMenu; function onOpenChanged() { if (!moreMenu.open) removeItem.armed = false; } }
                }
            }
        }
    }
    MouseArea { // While the tag menu is out: a click anywhere else on the page puts it away (it's under the menu)
        anchors.fill: parent
        z: 29
        visible: tagMenuPopup.open
        onClicked: tagMenuPopup.open = false
    }
    // ── A Steam game's launch options, when it has more than one: Play asks which, here, so Steam doesn't
    // (scripts/game-launcher/steam_launch_options.py, read when the page opens) ──
    property var launchChoices: []
    // The way to start it that Play uses without asking ("Always start this way" in launchMenu), -1 to ask
    readonly property var _launchDefaults: Config.options.gameLauncher.launchDefaults ?? []
    readonly property int launchDefault: {
        const option = game?.id ? GameLauncherService.launchDefaultFor(game.id) : -1;
        return option >= 0 && option < launchChoices.length ? option : -1;
    }
    function setLaunchDefault(option) { // -1 to ask again
        if (!game?.id) return;
        const rest = _launchDefaults.filter(e => !e.startsWith(game.id + ":"));
        Config.options.gameLauncher.launchDefaults = option >= 0 ? [...rest, `${game.id}:${option}`] : rest;
    }
    Process {
        id: launchChoicesProc
        stdout: StdioCollector {
            onStreamFinished: { try { root.launchChoices = JSON.parse(text); } catch (e) { root.launchChoices = []; } }
        }
    }
    readonly property string _steamAppId: (game?.id ?? "").startsWith("steam_") ? game.id.substring(6) : ""
    function _loadLaunchChoices() {
        if (_steamAppId === "") return;
        launchChoicesProc.running = false;
        launchChoicesProc.command = ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/steam_launch_options.py"), _steamAppId];
        launchChoicesProc.running = true;
    }
    on_SteamAppIdChanged: {
        root.launchChoices = [];
        launchMenu.open = false;
        _loadLaunchChoices();
    }
    // Installed while its page was open: Steam has its launch options now
    onInstallStateChanged: if (installState === "installed") _loadLaunchChoices()
    SideDrawer { // Which way to start it: one row per launch option, as Steam's dialog but here
        id: launchMenu
        paneW: 280
        anchorCenterY: sidebarContent.y + playRow.y + playRow.height / 2
        opener: chooserButton.visible ? chooserButton : playButton; exclusive: true
        Item {
            implicitHeight: launchCol.implicitHeight + 36
            MenuWell { anchors { fill: launchCol; margins: -6 } }
            Column {
                id: launchCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 2
                Repeater {
                    model: root.launchChoices
                    MoreItem {
                        required property var modelData
                        // The first, unnamed one is the game itself; the others say what they are. The one Play
                        // always uses is filled (else the game itself)
                        iconName: modelData.index === 0 ? "play_arrow" : "tune"
                        filled: modelData.index === (root.launchDefault >= 0 ? root.launchDefault : 0)
                        label: modelData.label || (modelData.index === 0 ? Translation.tr("Play") : Translation.tr("Option %1").arg(modelData.index + 1))
                        value: modelData.index === root.launchDefault ? Translation.tr("Default") : ""
                        onTriggered: {
                            if (alwaysSwitch.checked) root.setLaunchDefault(modelData.index);
                            launchMenu.open = false;
                            root.playPressed(root.game, modelData.index);
                        }
                    }
                }
                Rectangle { // As Steam's default launch option: Play then starts the one picked without asking. A piece of the stack
                    id: alwaysRow
                    readonly property bool settingsRow: true
                    GroupCorners { id: alwaysCorners; item: alwaysRow; outer: 13; inner: 5 }
                    width: parent.width; height: 44
                    topLeftRadius: alwaysCorners.top; topRightRadius: alwaysCorners.top
                    bottomLeftRadius: alwaysCorners.bottom; bottomRightRadius: alwaysCorners.bottom
                    color: Appearance.ink(0.045)
                    Rectangle {
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28; radius: 14
                        color: Appearance.ink(0.07)
                        MaterialSymbol { anchors.centerIn: parent; text: "push_pin"; iconSize: 16; fill: 1; color: Appearance.colors.colOnLayer3 }
                    }
                    StyledText {
                        anchors { left: parent.left; leftMargin: 46; right: alwaysSwitch.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: Translation.tr("Always start this way")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnLayer3
                    }
                    StyledSwitch {
                        id: alwaysSwitch
                        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                        scale: 0.8
                        // Off: Play asks again. On: the next pick is remembered (until then, Play still asks)
                        onClicked: if (!checked) root.setLaunchDefault(-1)
                        // As this game has it each time the menu opens (a click ends a binding, and the page is reused)
                        function sync() { checked = root.launchDefault >= 0; }
                        Component.onCompleted: sync() // Made as the menu first opens, after that open's signal
                        Connections { target: launchMenu; function onOpenChanged() { if (launchMenu.open) alwaysSwitch.sync(); } }
                    }
                }
            }
        }
    }
    // ── Lutris's and added games' rows: what each does, and Web's menu of the game's pages ──
    readonly property var _webLinks: {
        const id = game?.id ?? "";
        const name = encodeURIComponent(game?.name || "");
        if (id.startsWith("custom_")) { // Added by you: a Flatpak's Flathub page, and the wiki
            const links = [];
            if (game.flatpakId) links.push({ icon: "storefront", label: "Flathub", url: "https://flathub.org/apps/" + game.flatpakId });
            links.push({ icon: "devices", label: "PCGamingWiki", url: "https://www.pcgamingwiki.com/w/index.php?search=" + name });
            return links;
        }
        if (!id.startsWith("lutris_")) return [];
        const steamId = root._lutrisSteamId;
        const links = [{ icon: "public", label: "Lutris.net", url: "https://lutris.net/games/" + game.id.substring(7) + "/" }];
        if (steamId !== "") links.push({ icon: "storefront", label: Translation.tr("Steam store"), url: "https://store.steampowered.com/app/" + steamId });
        links.push({ icon: "devices", label: "PCGamingWiki", url: "https://www.pcgamingwiki.com/w/index.php?search=" + name });
        // ProtonDB is about running Windows games, and with a Steam id it has its own row
        if (!root._runsNatively && steamId === "") links.push({ icon: "science", label: "ProtonDB", url: "https://www.protondb.com/search?q=" + name });
        return links;
    }
    property Item _webRow: null // The Web row, for its menu to open level with it
    property real _webRowCenter: 0
    function _menuAction(type, row) {
        switch (type) {
        case "files":
            Quickshell.execDetached(["xdg-open", root._filesDir]);
            break;
        case "lutris_app":
            Quickshell.execDetached(["lutris"]);
            break;
        case "protondb":
            Quickshell.execDetached(["xdg-open", "https://www.protondb.com/app/" + root._lutrisSteamId]);
            break;
        case "web":
            root._webRow = row;
            root._webRowCenter = row.mapToItem(root, 0, row.height / 2).y;
            webMenu.open = !webMenu.open;
            break;
        }
    }
    SideDrawer {
        id: webMenu
        paneW: 260
        anchorCenterY: root._webRowCenter
        opener: root._webRow; exclusive: true
        Item {
            implicitHeight: webCol.implicitHeight + 36
            MenuWell { anchors { fill: webCol; margins: -6 } }
            Column {
                id: webCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 2
                Repeater {
                    model: root._webLinks
                    MoreItem {
                        required property var modelData
                        iconName: modelData.icon
                        label: modelData.label
                        link: true
                        onTriggered: { webMenu.open = false; Quickshell.execDetached(["xdg-open", modelData.url]); }
                    }
                }
            }
        }
    }
    SideDrawer { // Install where? One row per Steam library, with its free space
        id: libraryMenu
        paneW: 260
        anchorCenterY: sidebarContent.y + playRow.y + playRow.height / 2
        opener: playButton; exclusive: true
        Item {
            implicitHeight: libraryCol.implicitHeight + 36
            MenuWell { anchors { fill: libraryCol; margins: -6 } }
            Column {
                id: libraryCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 2
                Repeater {
                    model: GameLauncherService.steamLibraries
                    MoreItem {
                        required property var modelData
                        required property int index
                        // Named by its folder (two on one drive said the same "Home folder"): Steam's own, else the folder,
                        // or the one holding it when it's a "SteamLibrary"/"Steam" folder
                        readonly property var parts: modelData.path.split("/").filter(p => p !== "")
                        iconName: index === 0 ? "hard_drive" : "folder"
                        label: index === 0 ? "Steam"
                             : (/^steam(library)?$/i.test(parts[parts.length - 1] ?? "") && parts.length > 1 ? parts[parts.length - 2] : parts[parts.length - 1] ?? "/")
                        value: Translation.tr("%1 GB free").arg(Math.floor(modelData.free / 1e9))
                        onTriggered: { libraryMenu.open = false; GameLauncherService.installGame(game, modelData.path); }
                    }
                }
            }
        }
    }
    SideDrawer { // Tags: a field lit while typing, the game's tags in a well under it, then your other tags as rows, the chosen one with Add
        id: tagMenuPopup
        paneW: 260
        anchorCenterY: topLeftButtons.y + tagIconBtn.y + tagIconBtn.height / 2
        exclusive: true // No opener: it has a text field, so it stays while the pointer is away (a click outside closes it)
        readonly property string typed: (bodyItem?.field.text ?? "").trim()
        // How many games in the library have each tag
        readonly property var counts: {
            const _ = GameLauncherService.tagsRevision;
            const counts = {}, data = GameLauncherService.tagsData ?? {};
            const byId = GameLauncherService.gamesById, anyGames = GameLauncherService.games.length > 0;
            for (const id of Object.keys(data)) {
                if (anyGames && !byId[id]) continue;
                if (Array.isArray(data[id])) for (const t of data[id]) counts[t] = (counts[t] ?? 0) + 1;
            }
            return counts;
        }
        readonly property var matches: {
            const q = typed.toLowerCase();
            return GameLauncherService.allTags.filter(t => tagIconBtn.gameTags.indexOf(t) < 0 && (q === "" || t.toLowerCase().indexOf(q) >= 0));
        }
        // What's typed, when it isn't a tag yet (in any case: addTag joins "FPS" to "fps")
        readonly property bool offerNew: typed !== "" && !GameLauncherService.allTags.some(t => GameLauncherService._tagOrder(t, typed) === 0)
        readonly property var rows: (offerNew ? [{ name: typed, isNew: true }] : []).concat(matches.map(t => ({ name: t, isNew: false })))
        property int chosen: -1 // The row Enter adds: the first match while typing, the hovered one, none otherwise
        // At rest (nothing pointed at): none while nothing's typed, else the first match, what Enter adds
        readonly property int restingChoice: typed === "" ? -1 : (offerNew && matches.length > 0 ? 1 : 0)
        onRowsChanged: chosen = restingChoice // (Also once the tags have loaded)
        onChosenChanged: { // Arrowed past the well's edge: bring it into view
            const top = chosen * 40, f = bodyItem?.flick;
            if (chosen < 0 || !f) return;
            if (top < f.contentY) f.contentY = top;
            else if (top + 38 > f.contentY + f.height) f.contentY = top + 38 - f.height;
        }
        function add(i) {
            const row = rows[i];
            if (!row || !root.game) return;
            const gameId = root.game.id, name = row.name; // Taken first: adding it takes its row out of the list
            bodyItem.field.text = "";
            GameLauncherService.addTag(gameId, name);
        }
        function marked(name) { // The typed letters lit in the accent
            const q = typed.toLowerCase(), at = q === "" ? -1 : name.toLowerCase().indexOf(q);
            if (at < 0) return StringUtils.escapeHtml(name);
            return StringUtils.escapeHtml(name.slice(0, at)) + "<font color='" + Appearance.colors.colPrimary + "'>"
                + StringUtils.escapeHtml(name.slice(at, at + q.length)) + "</font>" + StringUtils.escapeHtml(name.slice(at + q.length));
        }
        Item {
            implicitHeight: _tagMenuCol.implicitHeight + 24
            readonly property Item field: tagInputField
            readonly property Item flick: _tagRowsFlick
            // Typing goes straight in as it opens (the first time, it's made after the click that opened it)
            function focusField() { if (tagMenuPopup.open) tagInputField.forceActiveFocus(); }
            Component.onCompleted: focusField()
            Connections { target: tagMenuPopup; function onOpenChanged() { focusField(); } }
            MouseArea { anchors.fill: parent } // Keep clicks inside the card
            Column {
                id: _tagMenuCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 8
                Rectangle { // The field: lit while it has the keys (its disc solid, an accent rim), as the sidebar's in-use parts
                    readonly property bool lit: tagInputField.activeFocus
                    width: parent.width; height: 40; radius: 20
                    color: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.9) : Appearance.ink(0.045)
                    border { width: 1; color: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) : Appearance.ink(0.09) }
                    Behavior on color { ColorAnimation { duration: 150 } }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: tagInputField.forceActiveFocus() }
                    Rectangle {
                        id: _tagFieldDisc
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28; radius: 14
                        color: parent.lit ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                        Behavior on color { ColorAnimation { duration: 150 } }
                        MaterialSymbol { anchors.centerIn: parent; text: "sell"; iconSize: 15; fill: 1; color: parent.parent.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary }
                    }
                    TextInput {
                        id: tagInputField
                        anchors { left: _tagFieldDisc.right; leftMargin: 10; right: parent.right; rightMargin: 14; top: parent.top; bottom: parent.bottom }
                        verticalAlignment: TextInput.AlignVCenter
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.family: Appearance.font.family.main
                        color: Appearance.colors.colOnLayer1
                        clip: true; maximumLength: 30; selectByMouse: true
                        selectedTextColor: Appearance.colors.colOnPrimary
                        selectionColor: Appearance.colors.colPrimary
                        Keys.onPressed: event => {
                            const pop = tagMenuPopup;
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                if (pop.chosen >= 0 && pop.chosen < pop.rows.length) pop.add(pop.chosen);
                                else if (pop.typed !== "" && root.game) { GameLauncherService.addTag(root.game.id, pop.typed); text = ""; }
                            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                                pop.chosen = Math.min(pop.rows.length - 1, pop.chosen + 1);
                            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                                pop.chosen = Math.max(0, pop.chosen - 1);
                            } else if (event.key === Qt.Key_Backspace && text === "" && tagIconBtn.hasTags) { // Takes off the last tag
                                if (root.game) GameLauncherService.removeTag(root.game.id, tagIconBtn.gameTags[tagIconBtn.gameTags.length - 1]);
                            } else if (event.key === Qt.Key_Escape) {
                                pop.open = false;
                                text = "";
                                root.forceActiveFocus();
                            } else return;
                            event.accepted = true;
                        }
                        StyledText {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: tagInputField.text.length === 0
                            text: Translation.tr("Add a tag")
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                }
                Column { // The game's tags and the rest, two wells joined as one stack (round only at its ends)
                    width: parent.width
                    spacing: 2
                    MenuWell { // The game's tags: a joined run of tinted pieces, × to take one off (it turns red when pointed at)
                        id: _tagsWell
                        visible: tagIconBtn.hasTags
                        width: parent.width
                        bottomLeftRadius: _rowsWell.visible ? 5 : radius; bottomRightRadius: bottomLeftRadius
                        height: _tagFieldFlow.implicitHeight + 12
                        Flow {
                            id: _tagFieldFlow
                            x: 6; y: 6; width: parent.width - 12; spacing: 2
                            Repeater {
                                model: tagIconBtn.gameTags
                                Rectangle {
                                    id: _tagChip
                                    required property string modelData
                                    required property int index
                                    readonly property bool hot: _tagChipMa.containsMouse
                                    width: Math.min(_tagFieldFlow.width, _tagChipName.implicitWidth + 46); height: 30
                                    // Round only at the run's ends
                                    topLeftRadius: index === 0 ? 15 : 5; bottomLeftRadius: topLeftRadius
                                    topRightRadius: index === tagIconBtn.gameTags.length - 1 ? 15 : 5; bottomRightRadius: topRightRadius
                                    color: ColorUtils.transparentize(hot ? Appearance.colors.colError : Appearance.colors.colPrimary, hot ? 0.82 : 0.8)
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    StyledText {
                                        id: _tagChipName
                                        x: 12; anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(implicitWidth, _tagFieldFlow.width - 46); elide: Text.ElideRight
                                        text: _tagChip.modelData
                                        font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                                        color: _tagChip.hot ? Appearance.colors.colError : Appearance.colors.colOnLayer1
                                    }
                                    Rectangle {
                                        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                        width: 22; height: 22; radius: 11
                                        color: _tagChip.hot ? ColorUtils.transparentize(Appearance.colors.colError, 0.75) : Appearance.ink(0.1)
                                        MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 14; color: _tagChip.hot ? Appearance.colors.colError : Appearance.colors.colOnLayer1 }
                                    }
                                    MouseArea {
                                        id: _tagChipMa
                                        anchors.fill: parent; hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (root.game) GameLauncherService.removeTag(root.game.id, _tagChip.modelData)
                                    }
                                    StyledToolTip { text: Translation.tr("Take it off"); visible: _tagChip.hot }
                                }
                            }
                        }
                    }
                    MenuWell { // Your other tags, and a new one: one stack, only the chosen row in the accent (its disc and Add)
                        id: _rowsWell
                        visible: tagMenuPopup.rows.length > 0
                        width: parent.width
                        topLeftRadius: _tagsWell.visible ? 5 : radius; topRightRadius: topLeftRadius
                        height: Math.min(_tagRowsCol.implicitHeight, 6 * 40 - 2) + 12 // Six rows, then it scrolls
                        Flickable {
                            id: _tagRowsFlick
                            anchors { fill: parent; margins: 6 }
                            contentHeight: _tagRowsCol.implicitHeight
                            clip: true; boundsBehavior: Flickable.StopAtBounds
                            interactive: contentHeight > height
                            Column {
                                id: _tagRowsCol
                                width: parent.width; spacing: 2
                                Repeater {
                                    model: tagMenuPopup.rows
                                    Rectangle {
                                        id: _tagRow
                                        required property var modelData
                                        required property int index
                                        readonly property bool chosen: index === tagMenuPopup.chosen
                                        readonly property int count: tagMenuPopup.counts[modelData.name] ?? 0
                                        width: parent.width; height: 38
                                        topLeftRadius: index === 0 && !_tagsWell.visible ? 13 : 5; topRightRadius: topLeftRadius // Under the tags' well: square, as the well's top
                                        bottomLeftRadius: index === tagMenuPopup.rows.length - 1 ? 13 : 5; bottomRightRadius: bottomLeftRadius
                                        color: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.045)
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        Rectangle { // The chosen one's disc: solid, in a soft ring of the accent
                                            visible: _tagRow.chosen
                                            anchors.centerIn: _tagRowDisc
                                            width: 34; height: 34; radius: 17
                                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
                                        }
                                        Rectangle {
                                            id: _tagRowDisc
                                            visible: _tagRow.chosen
                                            x: 5; anchors.verticalCenter: parent.verticalCenter
                                            width: 28; height: 28; radius: 14
                                            color: Appearance.colors.colPrimary
                                            MaterialSymbol { anchors.centerIn: parent; text: _tagRow.modelData.isNew ? "new_label" : "add"; iconSize: 16; fill: 1; color: Appearance.colors.colOnPrimary }
                                        }
                                        StyledText {
                                            anchors { left: parent.left; leftMargin: _tagRow.chosen ? 42 : 14; right: _tagRowEnd.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                            textFormat: Text.StyledText; elide: Text.ElideRight
                                            text: _tagRow.modelData.isNew ? Translation.tr("New tag “%1”").arg("<b>" + StringUtils.escapeHtml(_tagRow.modelData.name) + "</b>")
                                                : tagMenuPopup.marked(_tagRow.modelData.name)
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            font.weight: _tagRow.chosen ? Font.DemiBold : Font.Normal
                                            color: Appearance.colors.colOnLayer1
                                        }
                                        Item {
                                            id: _tagRowEnd
                                            anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                                            width: _tagRow.chosen ? _tagAdd.width : _tagCount.implicitWidth + 9; height: 28
                                            StyledText {
                                                id: _tagCount
                                                anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
                                                visible: !_tagRow.chosen && !_tagRow.modelData.isNew
                                                text: _tagRow.count === 1 ? Translation.tr("1 game") : Translation.tr("%1 games").arg(_tagRow.count)
                                                font.pixelSize: Appearance.font.pixelSize.smallest
                                                color: Appearance.colors.colSubtextGlass
                                            }
                                            Rectangle { // Add: what Enter does
                                                id: _tagAdd
                                                visible: _tagRow.chosen
                                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                                width: _tagAddRow.implicitWidth + 18; height: 28; radius: 14
                                                color: Appearance.colors.colPrimary
                                                Row {
                                                    id: _tagAddRow
                                                    anchors.centerIn: parent; spacing: 3
                                                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "keyboard_return"; iconSize: 13; color: Appearance.colors.colOnPrimary }
                                                    StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Add"); font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.DemiBold; color: Appearance.colors.colOnPrimary }
                                                }
                                            }
                                        }
                                        MouseArea {
                                            anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: tagMenuPopup.chosen = _tagRow.index
                                            onExited: if (tagMenuPopup.chosen === _tagRow.index) tagMenuPopup.chosen = tagMenuPopup.restingChoice
                                            onClicked: tagMenuPopup.add(_tagRow.index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    ColumnLayout {
        id: sidebarContent
        anchors { left: parent.left; leftMargin: 30; top: sidebarPanel.top; topMargin: 18 } // Play 8 inside the well, the well 10 under the rail's top
        width: 270; z: 10
        spacing: 0
        RowLayout { // Play, and with a way it always starts, the menu of ways joined on: tinted pieces, Play's disc solid with a glow
            id: playRow
            Layout.fillWidth: true
            spacing: 2
            RippleButton {
                id: playButton
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                buttonRadius: height / 2
                buttonRadiusTopRight: chooserButton.visible ? 5 : height / 2
                buttonRadiusBottomRight: chooserButton.visible ? 5 : height / 2
                padding: 0
                activeFocusOnTab: true
                colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, activeFocus ? 0.72 : 0.8)
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
                colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
                horizontalPadding: 0
                enabled: root.installState !== "uninstalling"
                opacity: enabled ? 1 : 0.6
                // Running now (GameClips' watcher): the button says so and goes back to it, instead of starting it again
                readonly property bool playing: !!game && GameClips.gameId === game.id
                function activate() {
                    if (playing) {
                        const matchers = GameLauncherService.processMatchers(game);
                        if (matchers.length > 0)
                            Quickshell.execDetached(["python3", "-I", Quickshell.shellPath("scripts/game-launcher/focus_game.py"), ...matchers]);
                        GlobalStates.gameLauncherOpen = false;
                    }
                    // While a download runs, the button shows the launcher's Downloads panel instead of starting it
                    // again. A paused one resumes (or opens Steam's downloads, without pause and resume on)
                    else if (root._paused) GameLauncherService.controlDownload("resume", game.id.substring(6));
                    // Queued: it's set to download already, so the panel (with its Download now) as while it downloads
                    else if (root._downloading || root._queued) root.openPanel = root.openPanel === "downloads" ? "" : "downloads";
                    // More than one Steam library: ask which here, instead of Steam's install dialog
                    else if (root.installState === "notInstalled" && (game?.id ?? "").startsWith("steam_")
                             && GameLauncherService.steamLibraries.length > 1) libraryMenu.open = !libraryMenu.open;
                    // More than one way to start it (Project Zomboid: Play or Compatibility Mode): the one it always
                    // starts with, else ask here, not in Steam
                    else if (root.installState === "installed" && root.launchChoices.length > 1) {
                        if (root.launchDefault >= 0) root.playPressed(game, root.launchDefault);
                        else launchMenu.open = !launchMenu.open;
                    }
                    else root.playPressed(game, -1);
                }
                onClicked: activate()
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { activate(); event.accepted = true; }
                }
                readonly property var _look: playing ? { icon: "", text: Translation.tr("Playing") } : ({
                    "notInstalled":   { icon: "download",    text: Translation.tr("Install") },
                    "installing":     { icon: "downloading", text: Translation.tr("Installing") },
                    "installPaused":  { icon: "play_arrow",  text: Translation.tr("Resume install") }, // What a click does
                    "installQueued":  { icon: "schedule",    text: Translation.tr("Queued") },
                    "updateQueued":   { icon: "schedule",    text: Translation.tr("Update queued") },
                    "updating":       { icon: "downloading", text: Translation.tr("Updating") },
                    "updateRequired": { icon: "update",      text: Translation.tr("Update & play") },
                    "updatePaused":   { icon: "play_arrow",  text: Translation.tr("Resume update") },
                    "uninstalling":   { icon: "delete",      text: Translation.tr("Uninstalling…") },
                    "installed":      { icon: "play_arrow",  text: Translation.tr("Play") }
                })[root.installState] ?? { icon: "play_arrow", text: Translation.tr("Play") }
                // Playing: when it started (GameClips), its minutes kept up while the page shows
                property real now: Date.now()
                Timer { running: playButton.playing && root.visible; repeat: true; interval: 30000; triggeredOnStart: true; onTriggered: playButton.now = Date.now() }
                // While it downloads: how long is left (the Downloads feed), for the circle at the right end: { n, unit },
                // or null when not known
                readonly property var timeLeft: {
                    const eta = root._downloading && root._downloadPhase === "game" ? root._feedItem?.eta ?? -1 : -1;
                    if (eta < 0) return null;
                    const mins = Math.max(1, Math.round(eta / 60));
                    return mins < 60 ? { n: String(mins), unit: Translation.tr("min") } : { n: String(Math.round(mins / 6) / 10), unit: Translation.tr("h") };
                }
                // Under the name: how far a download has got, how long it has been running, else when you last played it
                readonly property string subline: {
                    if (playing) {
                        if (GameClips.gameStarted <= 0) return "";
                        const mins = Math.max(0, Math.floor((now - GameClips.gameStarted) / 60000));
                        const so = mins < 60 ? Translation.tr("%1 min so far").arg(mins) : Translation.tr("%1 h %2 min so far").arg(Math.floor(mins / 60)).arg(mins % 60);
                        return so + " · " + Translation.tr("back to it");
                    }
                    if (root._downloadPhase === "game" && root._feedItem) {
                        const it = root._feedItem;
                        const size = root._dlSize;
                        const amount = it.toDownload > 0 ? (it.progress >= 0 ? Translation.tr("%1 of %2").arg(size(it.toDownload * it.progress)).arg(size(it.toDownload)) : size(it.toDownload)) : "";
                        return amount; // Paused: the title and the circle say so
                    }
                    if (root._modsOnly) return Translation.tr("Workshop mods");
                    if (root.installState !== "installed" || root._lastPlayedText === "") return "";
                    const t = root._lastPlayedText;
                    return Translation.tr("Last played %1").arg(t === "Yesterday" || t === "Just now" ? t.toLowerCase() : t);
                }
                contentItem: Item {
                    implicitHeight: playButton.Layout.preferredHeight
                    // Download progress (the game's, or its mods'): a slim line under the words, up to the chip, a trail
                    // of the accent with a lit head; paused, it rests in grey
                    readonly property bool showProgress: root._downloadPhase !== "" && root.downloadProgress >= 0
                    Item {
                        id: progressLine
                        visible: parent.showProgress
                        x: 60
                        width: progressChip.x - 8 - x
                        y: parent.height - 10
                        height: 3
                        Rectangle { anchors.fill: parent; radius: 1.5; color: Appearance.ink(0.14) }
                        Rectangle {
                            id: progressDone
                            width: Math.max(height, parent.width * Math.min(1, Math.max(0, root.downloadProgress)))
                            height: parent.height
                            radius: 1.5
                            color: Appearance.ink(0.45) // Paused
                            gradient: root._paused ? null : progressTrail
                            Behavior on width { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
                            Rectangle { // Its glow
                                visible: !root._paused
                                anchors { fill: parent; margins: -2 }
                                radius: 3.5
                                z: -1
                                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
                            }
                        }
                        Gradient {
                            id: progressTrail
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) }
                            GradientStop { position: 1; color: Appearance.colors.colPrimary }
                        }
                        Rectangle { // The head
                            visible: !root._paused
                            x: progressDone.width - width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7; height: 7; radius: 3.5
                            color: ColorUtils.mix(Appearance.colors.colPrimary, "white", 0.55)
                            Rectangle {
                                anchors { fill: parent; margins: -3 }
                                radius: width / 2
                                z: -1
                                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55)
                            }
                        }
                    }
                    Rectangle { // Its icon on a solid round disc, a soft ring of glow round it
                        id: playIcon
                        anchors { left: parent.left; leftMargin: 7; verticalCenter: parent.verticalCenter }
                        width: 42; height: 42; radius: 21
                        color: Appearance.colors.colPrimary
                        scale: playButton.pressed ? 0.92 : playButton.hovered || playButton.activeFocus ? 1.06 : 1 // Grows a touch pointed at
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        Rectangle { // The halo, brighter pointed at
                            anchors { fill: parent; margins: -4 }
                            radius: width / 2
                            z: -1
                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, playButton.hovered || playButton.activeFocus ? 0.62 : 0.8)
                            Behavior on color { ColorAnimation { duration: 150 } }
                        }
                        PlayingDot { // Playing: where the icon goes (as the grid's badge)
                            anchors.centerIn: parent
                            visible: playButton.playing && root.visible
                            size: 9
                            color: Appearance.colors.colOnPrimary
                        }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: !playButton.playing
                            text: playButton._look.icon
                            iconSize: 24
                            fill: 1
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                    Column { // What it does, and the line under it (your time in it is in the facts)
                        anchors { left: playIcon.right; leftMargin: 11; right: progressChip.visible ? progressChip.left : parent.right; rightMargin: progressChip.visible ? 8 : 18; verticalCenter: parent.verticalCenter
                                  verticalCenterOffset: progressLine.visible ? -4 : 0 } // Up a little for the line
                        spacing: -1
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: playButton._look.text
                            color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.4)
                            font.pixelSize: Appearance.font.pixelSize.large
                            font.weight: Font.Bold
                        }
                        StyledText {
                            width: parent.width
                            visible: playButton.subline !== ""
                            elide: Text.ElideRight
                            text: playButton.subline
                            color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.55)
                            font.pixelSize: Appearance.font.pixelSize.smallest
                        }
                    }
                    Rectangle { // At the right end, a circle mirroring Play's disc: how long is left while it runs,
                        // how far it got paused, the figure bold and what it counts under it
                        id: progressChip
                        visible: parent.showProgress
                        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                        width: 42; height: 42; radius: 21
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
                        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) }
                        readonly property bool hasLeft: playButton.timeLeft !== null
                        Column {
                            anchors.centerIn: parent
                            spacing: -3
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                StyledText {
                                    id: chipNumber
                                    text: progressChip.hasLeft ? playButton.timeLeft.n : Math.floor(root.downloadProgress * 100)
                                    color: Appearance.colors.colInk
                                    font.pixelSize: 14
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: ({})
                                    font.weight: Font.Bold
                                }
                                StyledText { // %, beside the number
                                    visible: !progressChip.hasLeft
                                    anchors.baseline: chipNumber.baseline
                                    text: "%"
                                    color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.45)
                                    font.pixelSize: 10
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: ({})
                                    font.weight: Font.DemiBold
                                }
                            }
                            StyledText { // "min left", "h left", or "paused"
                                visible: text !== ""
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: progressChip.hasLeft ? Translation.tr("%1 left").arg(playButton.timeLeft.unit)
                                    : root._paused ? Translation.tr("paused") : ""
                                font.pixelSize: 9
                                color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.55)
                            }
                        }
                    }
                }
            }
            RippleButton { // The other ways to start it, once Play starts one without asking (launchDefault)
                id: chooserButton
                visible: root.installState === "installed" && !playButton.playing && root.launchDefault >= 0
                Layout.preferredWidth: 48
                Layout.preferredHeight: playButton.Layout.preferredHeight
                buttonRadius: height / 2
                buttonRadiusTopLeft: 5
                buttonRadiusBottomLeft: 5
                padding: 0; horizontalPadding: 0
                colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72)
                colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
                onClicked: launchMenu.open = !launchMenu.open
                contentItem: Item {
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "expand_more"
                        iconSize: 22
                        color: Appearance.colors.colInk
                        rotation: launchMenu.open ? 180 : 0 // Flips while the menu's out
                        Behavior on rotation { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                    }
                }
                StyledToolTip { text: Translation.tr("Other ways to start it") }
            }
        }
        Item { // Where the action strip goes, under Play (topLeftButtons is positioned on it): six joined pieces
            id: actionRowSlot
            Layout.fillWidth: true
            Layout.topMargin: 14; Layout.bottomMargin: 12 // Play's width
            Layout.preferredHeight: 36
        }
        readonly property bool _isSteam: game?.id?.startsWith("steam_") ?? false
        readonly property bool _isLutris: game?.id?.startsWith("lutris_") ?? false
        readonly property bool _isCustom: game?.id?.startsWith("custom_") ?? false
        // Added by you: as a Lutris game without a Steam id, less Lutris (Files counts a Flatpak's data)
        readonly property var _customActions: {
            const actions = [{ icon: "perm_media", label: qsTr("Captures"), type: "screenshots" }];
            if (root._filesDir !== "") actions.push({ icon: "folder_open", label: qsTr("Files"), type: "files" });
            actions.push({ icon: "public", label: qsTr("Web"), type: "web" });
            return actions;
        }
        readonly property var _steamActions: [ // The panels, then the browser link
                { icon: "newspaper",            label: qsTr("News"),         type: "news" },
                { icon: "perm_media",           label: qsTr("Captures"),     type: "screenshots" },
                { icon: "emoji_events",         label: qsTr("Achievements"), type: "achievements" },
                { icon: "science",              label: qsTr("ProtonDB"),     url: "https://www.protondb.com/app/" }
        ]
        // Lutris: with a Steam id, Steam's rows (News, Captures, Achievements once it has any, ProtonDB for Wine);
        // without, Captures, its files and Lutris. Both end in Web: the game's pages, in a side menu
        readonly property var _lutrisActions: {
            const steamId = root._lutrisSteamId;
            const actions = [];
            if (steamId !== "") {
                actions.push({ icon: "newspaper", label: qsTr("News"), type: "news" });
                actions.push({ icon: "perm_media", label: qsTr("Captures"), type: "screenshots" });
                if (GameLauncherService.achievementsFor === (game?.id ?? "") && (GameLauncherService.achievements?.total ?? 0) > 0)
                    actions.push({ icon: "emoji_events", label: qsTr("Achievements"), type: "achievements" });
                if (!root._runsNatively) actions.push({ icon: "science", label: qsTr("ProtonDB"), type: "protondb" });
            } else {
                actions.push({ icon: "perm_media", label: qsTr("Captures"), type: "screenshots" });
                if (root._filesDir !== "") actions.push({ icon: "folder_open", label: qsTr("Files"), type: "files" });
                actions.push({ icon: "sports_esports", label: qsTr("Lutris"), type: "lutris_app" });
            }
            actions.push({ icon: "public", label: qsTr("Web"), type: "web" });
            return actions;
        }
        Item { // The menu: the rows as one joined stack (round only at its top and foot), each with its value in a disc at its right end
            id: railWell
            Layout.fillWidth: true
            implicitHeight: railRows.implicitHeight + 2 * root._wellPad
            ColumnLayout {
                id: railRows
                x: root._wellPad; y: root._wellPad
                width: parent.width - 2 * root._wellPad
                spacing: root._rowGap
                Repeater {
                    id: sidebarRepeater
                    model: sidebarContent._isSteam ? sidebarContent._steamActions
                         : sidebarContent._isLutris ? sidebarContent._lutrisActions
                         : sidebarContent._isCustom ? sidebarContent._customActions
                         : []
                    onCountChanged: Qt.callLater(root._refreshSidebarButtons)
                    RippleButton {
                        id: actionBtn
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: root._railRowH
                        readonly property real outer: Math.min(22, height / 2)
                        buttonRadius: 5
                        buttonRadiusTop: index === 0 ? outer : 5
                        buttonRadiusBottom: index === sidebarRepeater.count - 1 ? outer : 5
                        padding: 0
                        activeFocusOnTab: true
                        colBackground: "transparent"
                        colBackgroundHover: "transparent"
                        buttonColor: "transparent" // The pieces draw it
                        colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.88)
                        readonly property bool panelOpen: root.openPanel !== "" && root.openPanel === modelData.type
                            || modelData.type === "web" && webMenu.open
                        readonly property bool lit: hovered || activeFocus
                        readonly property bool isLink: !root.panelTypes.includes(modelData.type) && modelData.type !== "web"
                        // News: how many posts are new since its panel was last opened
                        readonly property bool newsLoaded: modelData.type === "news" && GameLauncherService.newsFor === (game?.id ?? "")
                        readonly property int unread: newsLoaded ? GameLauncherService.unreadNews : 0
                        // Achievements: how many of how many, or that the game has none (read, not private or offline:
                        // the panel would say the same)
                        readonly property bool achievementsRead: modelData.type === "achievements" && GameLauncherService.achievementsFor === (game?.id ?? "")
                            && !GameLauncherService.achievementsLoading && GameLauncherService.achievements !== null
                        readonly property var achieved: achievementsRead && (GameLauncherService.achievements.total ?? 0) > 0 ? GameLauncherService.achievements : null
                        readonly property real achievedFraction: achieved ? achieved.unlocked / achieved.total : 0
                        readonly property bool isProtonDb: modelData.label === "ProtonDB"
                        readonly property string tier: isProtonDb ? (game?.protondbTier ?? "") : ""
                        readonly property color tierColor: root._tierColor(tier)
                        // Its value, in a disc inside the row's right end (mirroring the icon's at its left): { fig, fresh, ring,
                        // tier }, or null when there's nothing to say (nothing new and no posts read, no captures, no
                        // achievements, no tier; Web, Lutris): then the row has no disc
                        readonly property var spec: {
                            const t = modelData.type;
                            if (t === "news") { // How many are new; caught up, how long since the last post
                                if (unread > 0) return { fig: unread > 9 ? "9+" : String(unread), fresh: true };
                                return newsLoaded && root._newsAge !== "" ? { fig: root._newsAge } : null;
                            }
                            if (t === "screenshots") { // Shots and clips
                                const total = root._peekShots + root._peekClips;
                                return total > 0 ? { fig: total > 999 ? "999+" : String(total) } : null;
                            }
                            if (t === "achievements") // How far, round a ring
                                return achieved ? { fig: `${Math.floor(achievedFraction * 100)}%`, ring: true } : null;
                            if (isProtonDb) // Its tier, ringed in its colour
                                return tier !== "" ? { fig: tier.charAt(0).toUpperCase() + tier.slice(1), tier: true } : null;
                            if (t === "files" && root._installSize !== "…" && root._installSize !== "")
                                return { fig: root._installSize };
                            return null;
                        }
                        contentItem: Item {
                            id: rowBody
                            implicitHeight: actionBtn.Layout.preferredHeight
                            // On, as the sidebar's toggles: its panel open, or something new in it, the row tinted
                            readonly property bool tinted: actionBtn.panelOpen || actionBtn.unread > 0
                            Rectangle { // The row: a piece of the stack
                                id: namePiece
                                anchors.fill: parent
                                topLeftRadius: actionBtn.index === 0 ? actionBtn.outer : 5; topRightRadius: topLeftRadius
                                bottomLeftRadius: actionBtn.index === sidebarRepeater.count - 1 ? actionBtn.outer : 5; bottomRightRadius: bottomLeftRadius
                                color: rowBody.tinted ? ColorUtils.transparentize(Appearance.colors.colPrimary, actionBtn.lit ? 0.74 : 0.8)
                                    : Appearance.ink(actionBtn.lit ? 0.09 : 0.05)
                                Behavior on color { ColorAnimation { duration: 150 } }
                            }
                            Item { // Its circle, which says what's inside: the newest capture, ProtonDB's tier colour; solid
                                // with a glow while its panel is open (in use)
                                id: actionIcon
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 34; height: 34
                                readonly property bool picture: actionBtn.modelData.type === "screenshots" && root._newestShot !== ""
                                Rectangle { // The glow
                                    anchors.centerIn: parent
                                    width: parent.width + 5; height: width
                                    radius: width / 2
                                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                                    opacity: actionBtn.panelOpen && !actionIcon.picture ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 150 } }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: width / 2
                                    color: actionBtn.panelOpen ? Appearance.colors.colPrimary
                                        : actionBtn.tier !== "" ? ColorUtils.transparentize(actionBtn.tierColor, 0.8)
                                        : actionBtn.unread > 0 || actionBtn.achieved ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                                        : Appearance.ink(0.08)
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                                ClippingRectangle { // Captures: the newest screenshot
                                    anchors.fill: parent
                                    visible: actionIcon.picture
                                    radius: width / 2
                                    color: "transparent"
                                    Image {
                                        anchors.fill: parent
                                        source: actionIcon.picture ? "file://" + root._newestShot : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        sourceSize.width: 96 // Fixed: a screenshot is up to 4K
                                    }
                                }
                                Rectangle { // Its rim
                                    anchors.fill: parent
                                    visible: actionIcon.picture
                                    radius: width / 2
                                    color: "transparent"
                                    border { width: 1; color: actionBtn.panelOpen ? Appearance.colors.colPrimary : ColorUtils.transparentize("white", 0.7) }
                                }
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    visible: !actionIcon.picture
                                    text: actionBtn.modelData.icon
                                    iconSize: 18
                                    fill: 1
                                    color: actionBtn.panelOpen ? Appearance.colors.colOnPrimary
                                        : actionBtn.tier !== "" ? actionBtn.tierColor
                                        : actionBtn.isLink ? Appearance.colors.colOnLayer3 : Appearance.colors.colPrimary
                                }
                            }
                            Row { // The name, and ↗ for a link out
                                anchors { left: actionIcon.right; leftMargin: 11; verticalCenter: parent.verticalCenter }
                                spacing: 5
                                StyledText {
                                    width: Math.min(implicitWidth, namePiece.width - 64 - (actionBtn.isLink ? 18 : 0) - (valueDisc.visible ? valueDisc.width + 8 : 0))
                                    elide: Text.ElideRight
                                    text: actionBtn.modelData.label
                                    color: rowBody.tinted ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    font.weight: rowBody.tinted ? Font.DemiBold : Font.Medium
                                }
                                MaterialSymbol {
                                    visible: actionBtn.isLink
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "open_in_new"
                                    iconSize: 13
                                    color: Appearance.colors.colSubtextGlass
                                }
                            }
                            Item { // The value's disc, as far in from the round end as the icon's: its figure sized to fill it,
                                // round a ring for how far (achievements) or ringed in the tier's colour (ProtonDB); something
                                // new solid with a glow (in use). Longer than a disc holds (a Files size): a pill
                                id: valueDisc
                                readonly property bool solid: actionBtn.spec?.fresh ?? false
                                readonly property bool tierRing: actionBtn.spec?.tier ?? false
                                readonly property string fig: actionBtn.spec?.fig ?? ""
                                visible: actionBtn.spec !== null
                                anchors { right: parent.right; rightMargin: (parent.height - height) / 2; verticalCenter: parent.verticalCenter }
                                height: 38
                                width: fig.length > 4 ? figText.implicitWidth + 18 : height
                                Rectangle { // The glow
                                    anchors.centerIn: parent
                                    width: parent.width + 5; height: parent.height + 5
                                    radius: height / 2
                                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                                    opacity: valueDisc.solid ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 150 } }
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: height / 2
                                    color: valueDisc.solid ? Appearance.colors.colPrimary
                                        : valueDisc.tierRing ? ColorUtils.transparentize(actionBtn.tierColor, 0.85) : Appearance.ink(0.07)
                                    border { width: valueDisc.tierRing ? 2 : 0; color: actionBtn.tierColor }
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }
                                UsageRing { // Achievements: how far, on a faint track
                                    anchors.centerIn: parent
                                    visible: actionBtn.spec?.ring ?? false
                                    size: 38
                                    stroke: 2.5
                                    fraction: actionBtn.achievedFraction
                                    trackColour: Appearance.ink(0.12)
                                    Component.onCompleted: shownFraction = Math.min(1, fraction) // Already read: no glide from 0
                                }
                                StyledText {
                                    id: figText
                                    anchors.centerIn: parent
                                    text: valueDisc.fig
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: ({}) // Not Roboto Flex's tuning
                                    font.pixelSize: valueDisc.fig.length <= 2 ? 14 : valueDisc.fig.length === 3 ? 12 : 11
                                    font.weight: Font.Bold
                                    color: valueDisc.solid ? Appearance.colors.colOnPrimary
                                        : valueDisc.tierRing ? actionBtn.tierColor : Appearance.colors.colOnLayer3
                                }
                            }
                        }
                        onClicked: {
                            if (!game || !game.id) return;
                            // The page takes focus back (it passes keys on to the panels, and links open outside),
                            // so this button doesn't stay highlighted as focused
                            root.forceActiveFocus();
                            if (root.panelTypes.includes(modelData.type)) {
                                // Its own panel's button closes it again; another one's switches to that
                                root.openPanel = root.openPanel === modelData.type ? "" : modelData.type;
                                return;
                            }
                            if (sidebarContent._isSteam) {
                                const appid = game.id.substring(6);
                                Quickshell.execDetached(["xdg-open", modelData.url + appid]);
                            } else {
                                root._menuAction(modelData.type, actionBtn); // Lutris and added games
                            }
                        }
                        Keys.onPressed: event => { if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { clicked(); event.accepted = true; } }
                    }
                }
            }
        }
    }
    // Back and the five, each a whole number of pixels, 2 px apart (a fractional width put the icons between pixels, a
    // touch off centre). The last (More) takes the pixels left over, so the strip still ends level with Play (split
    // between the ends instead, an odd width put those two icons half a pixel off)
    readonly property int _stripCell: Math.floor((actionRowSlot.width - 10) / 6)
    readonly property int _stripLastCell: Math.round(actionRowSlot.width) - 10 - 5 * _stripCell
    // For the Captures row: how many screenshots (find_screenshots.py, newest first, its folder on the first line)
    // and clips (a last "clips" line) the game has, for its pill: the total over a shots | clips bar
    property var _localShots: [] // Their file names
    // Those, and the ones only in the game's Immich album (as Captures last found it). A name in both is one shot
    readonly property int _peekShots: {
        const onDisk = new Set(_localShots);
        const album = GameLauncherService.immichReady ? GameLauncherService.immichShots[game?.id ?? ""] ?? [] : [];
        return _localShots.length + album.filter(name => !onDisk.has(name)).length;
    }
    property int _peekClips: 0
    property string _newestShot: "" // Its path, for the Captures row's circle
    // How long since the game's newest post, for the News row once you're caught up: "5h", "6d", "3w", "4mo", "2y"
    readonly property string _newsAge: {
        if (GameLauncherService.newsFor !== (game?.id ?? "") || GameLauncherService.news.length === 0) return "";
        const secs = Date.now() / 1000 - Math.max(...GameLauncherService.news.map(p => p.date));
        const h = secs / 3600, d = h / 24;
        return h < 1 ? Translation.tr("now") : h < 24 ? `${Math.floor(h)}h` : d < 14 ? `${Math.floor(d)}d`
            : d < 60 ? `${Math.floor(d / 7)}w` : d < 365 ? `${Math.floor(d / 30)}mo` : `${Math.floor(d / 365)}y`;
    }
    Process {
        id: capturesPeek
        command: ["bash", "-c", 'python3 -I "$1" "$2" "$3" "$4" "$5"; printf "clips\t%s\n" "$(find "$6" -maxdepth 1 -type f \\( -iname "*.mp4" -o -iname "*.mkv" -o -iname "*.webm" -o -iname "*.mov" \\) 2>/dev/null | wc -l)"',
                  "_", Quickshell.shellPath("scripts/game-launcher/find_screenshots.py"), (root.game?.id ?? "").startsWith("steam_") ? root.game.id.substring(6) : "",
                  root.game?.gameDir ?? "", root.game?.flatpakId ?? "", root.game?.name ?? "", GameClips.folderFor(root.game?.name ?? "")]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l && !l.startsWith("folder\t"));
                const clipsLine = lines.find(l => l.startsWith("clips\t"));
                const shots = lines.filter(l => !l.startsWith("clips\t")).map(l => l.split("\t").slice(3).join("\t"));
                root._localShots = shots.map(path => path.replace(/^.*\//, ""));
                root._newestShot = shots[0] ?? ""; // Newest first
                root._peekClips = parseInt(clipsLine?.split("\t")[1] ?? "0") || 0;
            }
        }
    }
    // The store's (or Lutris's) details about the game: About, behind the facts' ⓘ
    readonly property var _currentMetadata: {
        const _ = GameLauncherService.metadataCacheRevision;
        return game ? GameLauncherService.getMetadata(game.id) : null;
    }
    // ─── Screenshots / Achievements / News / Customize / Launch options: panels out of the launcher's top edge ───
    // One at a time. GameLauncher.qml shows the one named here, and sets topPanelItem, which gets the
    // keys while it's open. The buttons and the launcher's show… IPC calls set it
    readonly property var panelTypes: ["screenshots", "achievements", "news", "customize", "launchOptions"]
    property string openPanel: ""     // One of panelTypes, "" when none
    // The panel likely next, for the launcher to make ahead: Launch options while the ⋯ menu that opens it is out
    readonly property string soonPanel: moreMenu.open && (game?.id?.startsWith("steam_") ?? false) ? "launchOptions" : ""
    property Item topPanelItem: null
    // ─── Inline Components ────────────────────────────────────
    // A menu that grows out of the rail's right edge on the bar drawers' blob + curves (⋯, tags, install where,
    // start how, web), centred on the button that opened it and kept inside the panel
    component SideDrawer: Item {
        id: sd
        property bool open: false
        property real anchorCenterY: 0 // In panel coordinates
        property real paneW: 230
        // What's in it, made the first time it opens (most pages never open their menus), then kept. As tall as it asks
        default property Component body
        readonly property Item bodyItem: bodyLoader.item
        property real paneH: bodyItem?.implicitHeight ?? 0
        property bool _made: false // Opened once: its frost and contents are made, and stay
        property Item opener: null // The button that opens it (see the pane's HoverHandler)
        property bool exclusive: false // One of the side menus: opening it closes the others
        property real offset: (open && root.animationReady) ? 0 : 1 // 0 = out, 1 = tucked in
        Behavior on offset {
            NumberAnimation {
                duration: sd.open ? Appearance.animationCurves.drawerOpenDuration : Appearance.animationCurves.drawerCloseDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: sd.open ? Appearance.animationCurves.drawerOpen : Appearance.animationCurves.drawerClose
            }
        }
        readonly property real _top: -(paneW + 60) * offset
        readonly property real _y: Math.min(0, _top)
        readonly property real _len: paneW + Math.max(0, _top) // Overshoot stretches
        readonly property real _shown: Math.max(0, _y + _len)
        // Clear of the rail's curves top and bottom: their 28 px, the menu's own 20 px join, and 14 px of straight edge
        // between them, so the art between reads as a notch, not pinched into a hook. Less only when the menu's too tall
        readonly property real _clear: Math.max(16, Math.min(root._railClear, (height - paneH) / 2))
        readonly property real menuTop: Math.max(_clear, Math.min(anchorCenterY - sidebarPanel.y - paneH / 2, height - paneH - _clear))
        // The joins where it leaves the rail: they shrink as the menu slides in, as the blob's do (full size once it's 40 px out)
        readonly property real joinR: Math.max(0, Math.min(20, _shown / 2))
        anchors { left: sidebarPanel.right; top: sidebarPanel.top; bottom: sidebarPanel.bottom }
        width: paneW + 40
        z: 30; clip: true
        visible: offset < 1
        Loader { // The frost and its blob, made on the first open as the contents are
            id: stageLoader
            active: sd._made || sd.open
            sourceComponent: stageComponent
        }
        readonly property Item _upright: stageLoader.item?.upright ?? null
        readonly property var _deform: stageLoader.item?.deform
        Component {
            id: stageComponent
            Item { // The blob, rotated -90° so its "bar" edge is the menu's right edge
                id: stage
                readonly property Item upright: upright
                readonly property var deform: blobLoader.item?.deformMatrix
                readonly property real along: sd.height
                readonly property real out: sd.width
                width: along; height: out
                x: (out - along) / 2; y: (along - out) / 2
                rotation: -90
                clip: true
                Loader {
                    id: blobLoader
                    anchors.fill: parent
                    active: sd.visible
                    source: Qt.resolvedUrl("../overview/BlobDrawerBackground.qml")
                    onLoaded: {
                        item.barBottom = 0;
                        item.barHeight = 40;
                        item.barRadius = 0;
                        // Glass: not drawn at all, the frost (below) is the menu's whole shape: its outline only approximates the
                        // blob's gooey curve, and the blob peeked out along it as a thin dark edge. It still drives the wobble
                        item.fillColor = Appearance.m3colors.m3background;
                        item.fillOpacity = Qt.binding(() => Appearance.colors.glassOn ? 0 : 1.0);
                        // Rotated: the stage's x runs up the screen
                        item.drawerX = Qt.binding(() => stage.along - sd.menuTop - sd.paneH);
                        item.drawerY = Qt.binding(() => sd._y);
                        item.drawerWidth = Qt.binding(() => sd.paneH);
                        item.drawerHeight = Qt.binding(() => sd._len);
                        item.drawerRadius = Qt.binding(() => Math.min(Appearance.rounding.large, sd._shown / 2));
                    }
                }
                Item { // The frost wobbles with the blob: its squash and stretch, in the blob's own (rotated) frame
                    anchors.fill: parent
                    transform: Matrix4x4 { matrix: blobLoader.item?.deformMatrix ?? Qt.matrix4x4() }
                    Item { // Turned back upright, laid over the menu as the stage is
                        id: upright
                        x: (stage.width - sd.width) / 2; y: (stage.height - sd.height) / 2
                        width: sd.width; height: sd.height
                        rotation: 90
                        Item { // Glass: the rail's frosted art under its tint, as the rail, cut to the menu's outline (frostShape)
                            id: frost
                            visible: Appearance.colors.glassOn
                            x: -frostShape.bleed; width: sd.width + frostShape.bleed; height: sd.height // Reaching under the rail, see bleed
                            opacity: bannerFrame.opacity
                            layer.enabled: visible
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: frostShape
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1.0 // Keeps the edge antialiased
                            }
                            // Where it sits on the art, worked out again as the panel moves (mapToItem alone isn't re-run)
                            readonly property point _origin: { void sd.x; void sd.y; void bannerFrame.width; return frost.mapToItem(bannerFrame, 0, 0); }
                            FrostArt { artX: -frost._origin.x; artY: -frost._origin.y }
                        }
                        Shape { // The menu's outline, as the blob draws it: square along the rail, curving in where it leaves it
                            // (the blob's smoothing, 20 px), rounded at its far end
                            id: frostShape
                            visible: false
                            layer.enabled: true
                            x: -frostShape.bleed; width: sd.width + frostShape.bleed; height: sd.height // Reaching under the rail, see bleed
                            preferredRendererType: Shape.CurveRenderer
                            readonly property real r: sd.joinR
                            // Past the rail's edge (clipped there): the cut's soft edge lands under the rail, not as a line on the join,
                            // and the wobble's stretch (about its middle) can't pull it off the rail mid-slide
                            readonly property real bleed: 40
                            readonly property real rr: Math.min(Appearance.rounding.large, sd._shown / 2)
                            readonly property real yTop: sd.menuTop
                            readonly property real yBottom: sd.menuTop + sd.paneH
                            readonly property real len: Math.max(0, sd._shown)
                            ShapePath {
                                fillColor: "white"
                                strokeWidth: -1
                                startX: 0; startY: frostShape.yTop - frostShape.r
                                PathLine { x: frostShape.bleed; y: frostShape.yTop - frostShape.r }
                                PathArc { x: frostShape.bleed + frostShape.r; y: frostShape.yTop; radiusX: frostShape.r; radiusY: frostShape.r; direction: PathArc.Counterclockwise }
                                PathLine { x: frostShape.bleed + frostShape.len - frostShape.rr; y: frostShape.yTop }
                                PathArc { x: frostShape.bleed + frostShape.len; y: frostShape.yTop + frostShape.rr; radiusX: frostShape.rr; radiusY: frostShape.rr }
                                PathLine { x: frostShape.bleed + frostShape.len; y: frostShape.yBottom - frostShape.rr }
                                PathArc { x: frostShape.bleed + frostShape.len - frostShape.rr; y: frostShape.yBottom; radiusX: frostShape.rr; radiusY: frostShape.rr }
                                PathLine { x: frostShape.bleed + frostShape.r; y: frostShape.yBottom }
                                PathArc { x: frostShape.bleed; y: frostShape.yBottom + frostShape.r; radiusX: frostShape.r; radiusY: frostShape.r; direction: PathArc.Counterclockwise }
                                PathLine { x: 0; y: frostShape.yBottom + frostShape.r }
                                PathLine { x: 0; y: frostShape.yTop - frostShape.r }
                            }
                        }
                    }
                }
            }
        }
        // The rail's edge light, carried out round the menu from one join to the other (railRim parts for it). Drawn here,
        // outside the wobble, from the outline's points each put through it, so it follows the menu's squash and stretch
        // exactly, but its two ends stay on the rail's edge, where the rail's light meets them (inside the wobble they slid off)
        readonly property var _rim: {
            if (_shown < 1 || !_upright) return root._rimNone; // Tucked away (most of the time): nothing drawn, nothing worked out
            void _deform; void menuTop; void paneH; void width; void height;
            const k = 0.5523; // A quarter circle as a cubic
            const x0 = 0.5, r = Math.max(0, joinR - 0.5), rr = Math.max(0, Math.min(Appearance.rounding.large, _shown / 2) - 0.5);
            const t = menuTop + 0.5, bt = menuTop + paneH - 0.5, e = Math.max(0.5, _shown - 0.5); // Never past the rail's edge (tucking away, it lies on it)
            const y0 = menuTop - joinR, y1 = menuTop + paneH + joinR;
            const raw = [
                [x0, y0],                                           // 0 start, on the rail
                [x0, y0 + k * r], [x0 + r - k * r, t], [x0 + r, t], // 1-3 the top join
                [e - rr, t],                                        // 4
                [e - rr + k * rr, t], [e, t + rr - k * rr], [e, t + rr], // 5-7 the far top corner
                [e, bt - rr],                                       // 8
                [e, bt - rr + k * rr], [e - rr + k * rr, bt], [e - rr, bt], // 9-11 the far bottom corner
                [x0 + r, bt],                                       // 12
                [x0 + r - k * r, bt], [x0, y1 - k * r], [x0, y1]    // 13-15 the bottom join, back on the rail
            ];
            const pts = raw.map(q => sd._upright.mapToItem(sd, q[0], q[1]));
            for (const n of [0, 1, 14, 15]) pts[n] = Qt.point(0.5, pts[n].y); // The ends pinned to the edge, leaving it square
            return pts;
        }
        Shape {
            anchors.fill: parent
            visible: sd._shown >= 1 // Less, and the rail's own light runs straight past (railRim)
            opacity: bannerFrame.opacity
            preferredRendererType: Shape.CurveRenderer
            RimPath {
                startX: sd._rim[0].x; startY: sd._rim[0].y
                PathCubic { control1X: sd._rim[1].x; control1Y: sd._rim[1].y; control2X: sd._rim[2].x; control2Y: sd._rim[2].y; x: sd._rim[3].x; y: sd._rim[3].y }
                PathLine { x: sd._rim[4].x; y: sd._rim[4].y }
                PathCubic { control1X: sd._rim[5].x; control1Y: sd._rim[5].y; control2X: sd._rim[6].x; control2Y: sd._rim[6].y; x: sd._rim[7].x; y: sd._rim[7].y }
                PathLine { x: sd._rim[8].x; y: sd._rim[8].y }
                PathCubic { control1X: sd._rim[9].x; control1Y: sd._rim[9].y; control2X: sd._rim[10].x; control2Y: sd._rim[10].y; x: sd._rim[11].x; y: sd._rim[11].y }
                PathLine { x: sd._rim[12].x; y: sd._rim[12].y }
                PathCubic { control1X: sd._rim[13].x; control1Y: sd._rim[13].y; control2X: sd._rim[14].x; control2Y: sd._rim[14].y; x: sd._rim[15].x; y: sd._rim[15].y }
            }
        }
        Item {
            id: pane
            x: sd._shown - width // Slides with the drawer
            y: sd.menuTop
            width: sd.paneW
            height: sd.paneH
            opacity: 1 - sd.offset
            Loader {
                id: bodyLoader
                anchors.fill: parent
                active: sd._made || sd.open
                sourceComponent: sd.body
            }
            // With an opener, the menu closes shortly after the pointer leaves both it and its button
            HoverHandler { id: sdHover; enabled: sd.opener !== null; onHoveredChanged: if (!hovered) sdCloseTimer.restart(); else sdCloseTimer.stop() }
        }
        Timer { id: sdCloseTimer; interval: 600; onTriggered: if (!sdHover.hovered && !(sd.opener?.hovered ?? false)) sd.open = false }
        onOpenChanged: {
            if (open) _made = true;
            if (open && exclusive) root._sideMenuOpened(sd);
        }
    }
    // A switch of the strip under Play (favourite, completed, crosshair): a StripCell, lit while it's on, a bounce
    // when clicked; its name in its tooltip
    component ToggleIcon: RippleButton {
        id: ti
        property string iconName
        property bool on: false
        property string tip
        signal flipped() // (not toggled(): buttons have that already)
        width: root._stripCell; height: actionRowSlot.height
        buttonRadius: Appearance.rounding.joined; padding: 0
        colBackground: "transparent" // The piece draws it (StripCell)
        colBackgroundHover: "transparent"
        rippleEnabled: false // The cell shows the press, in its own round shape (a square ripple stuck out of it)
        contentItem: StripCell {
            id: tiCell
            iconName: ti.iconName
            on: ti.on
            hot: ti.hovered || ti.activeFocus
            pressed: ti.down
        }
        onClicked: { if (!game) return; ti.flipped(); tiCell.bounce(); focus = false; }
        StyledToolTip { text: ti.tip }
    }
    // A piece of the action strip under Play: glass like the rail's rows, 2 px from the next, round at the strip's
    // ends. On, as the sidebar's toggles: the piece tinted in the accent (no rim), the icon in it and filled. A count
    // (Tags) beside its icon
    component StripCell: Item {
        id: cell
        property string iconName
        property bool on: false
        property bool hot: false
        property bool pressed: false // Held down
        property bool back: false // Back: its arrow quieter
        property bool roundL: false
        property bool roundR: false
        property int count: 0
        function bounce() { cellBounce.start(); }
        implicitHeight: 36
        Rectangle {
            id: piece
            anchors.fill: parent
            topLeftRadius: cell.roundL ? height / 2 : 5; bottomLeftRadius: topLeftRadius
            topRightRadius: cell.roundR ? height / 2 : 5; bottomRightRadius: topRightRadius
            color: cell.on ? ColorUtils.transparentize(Appearance.colors.colPrimary, cell.pressed ? 0.68 : cell.hot ? 0.74 : 0.8)
                : Appearance.ink(cell.pressed ? 0.12 : cell.hot ? 0.08 : 0.045)
            border { width: cell.on ? 0 : 1; color: Appearance.ink(cell.hot ? 0.14 : 0.09) }
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        Row {
            anchors.centerIn: parent
            spacing: 3
            MaterialSymbol {
                id: cellIcon
                anchors.verticalCenter: parent.verticalCenter
                text: cell.iconName; iconSize: 18
                font.hintingPreference: Font.PreferNoHinting // Full hinting snapped the outlines to the pixel grid: they looked squashed
                fill: cell.on ? 1 : 0
                color: cell.on ? Appearance.colors.colPrimary : cell.back && !cell.hot ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer3
                Behavior on fill { NumberAnimation { duration: 200 } }
                Behavior on color { ColorAnimation { duration: 200 } }
                SequentialAnimation {
                    id: cellBounce
                    NumberAnimation { target: cellIcon; property: "scale"; to: 1.4; duration: 120; easing.type: Easing.OutQuad }
                    NumberAnimation { target: cellIcon; property: "scale"; to: 1.0; duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.0 }
                }
            }
            StyledText { // How many (Tags)
                visible: cell.count > 0
                anchors.verticalCenter: parent.verticalCenter
                text: cell.count > 9 ? "9+" : cell.count
                font.pixelSize: 12
                font.weight: Font.Bold
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colPrimary
            }
        }
    }
    // The game page's glass (the rail and the menus out of it): the art decoded small and scaled back up, so it comes
    // out frosted (no blur shader: a blur layer on the launcher hung the GPU before), under the rail's tint at 80 %.
    // artX/artY: where the art's frame sits from here, so the frost lines up with the picture
    component FrostArt: Item {
        property real artX: 0
        property real artY: 0
        anchors.fill: parent
        Image {
            x: parent.artX; y: parent.artY
            width: bannerFrame.width
            height: bannerFrame.height
            source: root._bannerSource
            sourceSize.width: 110 // Fixed: small (frosted, but the art's shapes still show), and never decoded again as the page settles
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: true
        }
        Rectangle { anchors.fill: parent; color: ColorUtils.transparentize(root.railTint, 0.2) } // Glass you can see the art through, not a slab
    }
    // A detail behind the facts' ⓘ: a glass capsule like the chips, a solid disc at its left end, the name,
    // the value at the right. A download shows how far it's got along its foot. Hidden without a value. `needed` is
    // its own width, for the Details well to fit the widest
    component FactRow: Item {
        id: fr
        property string iconName
        property string label
        property string value
        property real progress: -1
        readonly property real needed: 33 + frLabel.implicitWidth + 12 + frValue.implicitWidth + 13
        onNeededChanged: Qt.callLater(root._measureFacts)
        onVisibleChanged: Qt.callLater(root._measureFacts)
        readonly property bool isFactRow: true
        visible: value !== ""
        width: parent?.width ?? 0
        height: 30
        // The first and last shown in its column (others there may be hidden): round at the stack's ends
        function _edge(list) {
            for (const c of list) { if (c === fr) return true; if (c.isFactRow && c.visible) return false; }
            return true;
        }
        readonly property bool first: parent ? _edge(parent.children) : true
        readonly property bool last: parent ? _edge(Array.from(parent.children).reverse()) : true
        Rectangle {
            anchors.fill: parent
            topLeftRadius: fr.first ? 14 : 5; topRightRadius: topLeftRadius
            bottomLeftRadius: fr.last ? 14 : 5; bottomRightRadius: bottomLeftRadius
            color: Appearance.ink(0.05)
        }
        FactDisc { x: 4; anchors.verticalCenter: parent.verticalCenter; iconName: fr.iconName; quiet: true }
        StyledText {
            id: frLabel
            x: 33; anchors.verticalCenter: parent.verticalCenter
            text: fr.label
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
        StyledText {
            id: frValue
            anchors { left: frLabel.right; leftMargin: 12; right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter }
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: fr.value
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer3
        }
        Rectangle { // How far a download has got: a hairline along the foot, inside the round ends
            visible: fr.progress >= 0
            x: 33; y: parent.height - 5
            width: parent.width - 33 - 13; height: 2; radius: 1
            color: Appearance.ink(0.1)
            Rectangle { width: parent.width * Math.min(1, Math.max(0, fr.progress)); height: 2; radius: 1; color: Appearance.colors.colPrimary }
        }
    }
    // A fact's disc: solid, in its colour (the accent, the ProtonDB tier's, an update's), the icon cut into it.
    // Live (players right now): a dot pulsing out of it instead of the icon
    component FactDisc: Rectangle {
        id: fd
        property string iconName
        property color tone: Appearance.colors.colPrimary
        property bool live: false
        property bool quiet: false // A plain fact: an ink disc, the icon dim
        property bool glow: false // Lit: a soft ring of its colour round it
        width: 22; height: 22; radius: 11
        color: quiet ? Appearance.ink(0.09) : tone
        Rectangle {
            visible: fd.glow
            anchors.centerIn: parent
            width: parent.width + 6; height: width; radius: width / 2
            z: -1
            color: ColorUtils.transparentize(fd.tone, 0.8)
        }
        MaterialSymbol {
            visible: !fd.live
            anchors.centerIn: parent
            text: fd.iconName; iconSize: 14; fill: 1
            // On the accent its own "on" colour; on another (the tier's gold) a deep shade of that colour
            color: fd.quiet ? Appearance.colors.colSubtext
                : Qt.colorEqual(fd.tone, Appearance.colors.colPrimary) ? Appearance.colors.colOnPrimary
                : Appearance.m3colors.darkmode ? Qt.darker(fd.tone, 3.2) : "white"
        }
        Rectangle {
            id: livePulse
            visible: fd.live
            anchors.centerIn: parent
            width: 8; height: 8; radius: width / 2 // Even, as the disc is: an odd size sat half a pixel off its middle
            color: Appearance.colors.colOnPrimary
            SequentialAnimation on scale { // Slow and gentle: it's the only thing moving on the page
                running: livePulse.visible && root.visible
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 2.2; duration: 1600; easing.type: Easing.OutCubic }
                PauseAnimation { duration: 600 }
            }
            opacity: 1.4 - scale * 0.6 // Fades as it grows
        }
        Rectangle {
            visible: fd.live
            anchors.centerIn: parent
            width: 8; height: 8; radius: 4
            color: Appearance.colors.colOnPrimary
        }
    }
    // A row of a side menu (⋯, install where, start how): a piece joined to the rows beside it,
    // the icon in an accent square (red for a destructive one; solid while it's armed)
    component MoreItem: RippleButton {
        id: mi
        property string iconName
        property string label
        property string detail: "" // A second, smaller line, only for something passing (Uninstall's confirm note)
        property string value: "" // What it is, at the end in a disc (Default, a size, the space free), as the rail's rows
        property bool filled: false // On or in use (armed, the default): the piece tinted, its disc solid with a glow
        property bool link: false // Opens the browser: a grey disc and ↗, as the rail's link rows
        property bool closesMenu: true
        property bool danger: false
        signal triggered()
        readonly property color accent: danger ? Appearance.colors.colError : Appearance.colors.colPrimary
        width: parent ? parent.width : 200
        height: visible ? 44 : 0 // Never changes: a taller item would resize and move the open menu
        // One stack with the rows beside it in the menu's well, 2 px apart, round only at its ends
        readonly property bool settingsRow: true
        GroupCorners { id: miCorners; item: mi; outer: 13; inner: 5 }
        padding: 0
        buttonRadiusTop: miCorners.top
        buttonRadiusBottom: miCorners.bottom
        colBackground: filled ? ColorUtils.transparentize(accent, 0.8)
            : danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.9) : Appearance.ink(0.045)
        colBackgroundHover: filled ? ColorUtils.transparentize(accent, 0.74)
            : danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.84) : Appearance.ink(0.08)
        colRipple: ColorUtils.transparentize(accent, 0.8)
        onClicked: { const close = closesMenu; if (game) mi.triggered(); if (close) moreMenu.open = false; }
        contentItem: Item {
            Rectangle { // In use: a soft ring of the accent round the solid disc
                visible: mi.filled
                anchors.centerIn: miIcon
                width: 34; height: 34; radius: 17
                color: ColorUtils.transparentize(mi.accent, 0.75)
            }
            Rectangle {
                id: miIcon
                x: 8; anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28; radius: 14
                color: mi.filled ? mi.accent : mi.link ? Appearance.ink(0.07) : ColorUtils.transparentize(mi.accent, mi.danger ? 0.75 : 0.78)
                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                MaterialSymbol {
                    anchors.centerIn: parent; text: mi.iconName; iconSize: 16; fill: 1
                    color: mi.filled ? (mi.danger ? Appearance.m3colors.m3onError : Appearance.colors.colOnPrimary)
                        : mi.link ? Appearance.colors.colOnLayer3 : mi.accent
                }
            }
            Column {
                anchors { left: miIcon.right; leftMargin: 10; right: miEnd.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                StyledText {
                    width: parent.width; elide: Text.ElideRight; text: mi.label
                    font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: mi.filled ? Font.DemiBold : Font.Normal
                    color: mi.danger ? Appearance.colors.colError : Appearance.colors.colOnLayer3
                }
                StyledText { width: parent.width; elide: Text.ElideRight; visible: mi.detail !== ""; text: mi.detail; font.pixelSize: Appearance.font.pixelSize.smallest; color: Appearance.colors.colSubtext }
            }
            Item {
                id: miEnd
                anchors { right: parent.right; rightMargin: mi.link ? 12 : 8; verticalCenter: parent.verticalCenter }
                width: mi.link ? miLink.width : mi.value !== "" ? miValue.width : 0
                height: 28
                Rectangle { // The value in a disc: solid on the row that's in use
                    id: miValue
                    visible: mi.value !== ""
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: miValueText.implicitWidth + 20; height: 28; radius: 14
                    color: mi.filled ? mi.accent : mi.danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.8) : Appearance.ink(0.07)
                    StyledText {
                        id: miValueText
                        anchors.centerIn: parent
                        text: mi.value
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.family: Appearance.font.family.numbers
                        font.variableAxes: ({}) // Not Roboto Flex's tuning
                        font.weight: Font.Bold
                        color: mi.filled ? (mi.danger ? Appearance.m3colors.m3onError : Appearance.colors.colOnPrimary)
                            : mi.danger ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                    }
                }
                MaterialSymbol {
                    id: miLink
                    visible: mi.link
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: "open_in_new"; iconSize: 15
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
    // The well a side menu's rows sit in, as the rail's (and the panels' lists)
    component MenuWell: GlassWell {
        radius: 18
        opacity: bannerFrame.opacity
    }
}
