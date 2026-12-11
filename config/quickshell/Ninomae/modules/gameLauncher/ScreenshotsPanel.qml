import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

/**
 * The game page's Captures: a game's screenshots in a panel growing up out of the launcher (LauncherTopPanel): what the shell's
 * F12 and the overlay saved and the game's own screenshot folders (scripts/game-launcher/find_screenshots.py), newest
 * first. It opens on the newest, large (X1a): as tall as the panel, when it was taken, its size and where it is as chips
 * at its foot, its actions as round glass buttons in its corner (copy, open, its folder, upload, Trash), and the
 * others as a list in a well on its right (D3: a thumb, when it was taken and its size, the one shown lit). There's no
 * grid any more. Keys come from the details page while it's open (handleKey): ←/→ (Home/End) step through, Ctrl+C
 * copies, Delete, pressed twice, moves it to the Trash; Esc closes.
 * What it found is kept per game for the session (GameLauncherService.screenshotsCache), so it opens
 * filled in and looks again behind that.
 *
 * With an Immich server set (Settings → Game Launcher), they upload there (all of them from the banner, the
 * one open from the viewer's banner button) into the game's album, and that album's photos show here too, by
 * date among the rest: all but the ones uploaded from here (same file name as one on disk), so each shows
 * once. Those are "immich:<asset id>" in paths, shown from copies scripts/game-launcher/immich_media.py
 * fetches; they can't be trashed from here.
 *
 * A strip of the game's art stays across the top throughout, everything on it in glass capsules (each button names
 * itself on hover): close, the game's logo, the pages in one lit capsule, Screenshots and Clips (ClipsPage.qml:
 * gameplay clips saved with the clip key; Tab flips between them) with their counts; on the right where the shots are
 * (with some of both) and the page's own actions (its folder, the Immich album, upload or back up all of them; one
 * shot's or clip's own are on it).
 */
LauncherTopPanel {
    id: root
    required property var game
    panelWidth: 1200

    property var paths: [] // File paths and "immich:<asset id>", newest first (after the filter)
    property var _info: ({}) // Entry -> { time, width, height, remote }
    // "Looking for screenshots…" until both the folders and the Immich album have answered
    readonly property bool loading: paths.length === 0 && (finder.running || _albumLoading)
    property int viewerIndex: -1 // -1: the grid
    // Only on the Screenshots page (page itself, not onShots: a handler on page can run before that binding has)
    readonly property bool viewing: page === "shots" && viewerIndex >= 0 && viewerIndex < paths.length
    readonly property string currentEntry: viewing ? paths[viewerIndex] : ""
    readonly property string appid: game?.id?.startsWith("steam_") ? game.id.substring(6) : ""
    property string page: GameLauncherService.screenshotsPage // "shots" or "clips"; opens on the last one used
    readonly property bool onShots: page === "shots"
    onPageChanged: { _resetView(); GameLauncherService.screenshotsPage = page; trashArmed = false; }

    onShownChanged: {
        if (!shown) return;
        _resetView();
        refresh();
    }
    onGameChanged: _loadGame()
    Component.onCompleted: _loadGame() // Made with its game set: no change signal for that
    function _loadGame() {
        // What was found for it last time (see GameLauncherService.screenshotsCache), else nothing yet
        const c = GameLauncherService.screenshotsCache[game?.id ?? ""];
        paths = []; _local = c?.local ?? []; _remote = c?.remote ?? []; immichAlbumId = c?.albumId ?? ""; _fetched = c?.fetched ?? {};
        filter = "all"; _resetView();
        if (c) _merge();
        if (shown) refresh();
    }
    // Kept for the next time it opens (the panel is made anew each time)
    function _remember() {
        if (!game?.id) return;
        GameLauncherService.screenshotsCache[game.id] = { local: _local, remote: _remote, albumId: immichAlbumId, fetched: _fetched };
    }
    function _resetView() { viewerIndex = page === "shots" && paths.length > 0 ? 0 : -1; } // On the newest (page, not onShots: see viewing)
    function refresh() {
        if (!game) return;
        finder.running = false;
        finder.running = true;
        fetchImmichAlbum();
        clipsPage.refresh(); // For the Clips tab's count, before its page is opened
    }

    // ── Sources ──
    property var _local: []  // [{ key: path, time, width, height, name }] from find_screenshots.py
    property string screenshotFolder: "" // Where the game's screenshots go (find_screenshots.py), with none yet too
    property var _remote: [] // The same from the game's Immich album
    property int localCount: 0  // After leaving out the uploaded copies of local ones
    property int remoteCount: 0
    property string filter: "all" // "all", "local", "immich": only offered with some of both
    onFilterChanged: { viewerIndex = -1; _merge(); }
    // Both lists by date; an album photo with a local file's name is that file uploaded: shown once, from disk
    function _merge() {
        const onDisk = new Set(_local.map(e => e.name));
        const remote = _remote.filter(e => !onDisk.has(e.name));
        localCount = _local.length;
        remoteCount = remote.length;
        if (localCount === 0 || remoteCount === 0) filter = "all"; // Nothing left to filter between
        const info = {};
        for (const e of _local) info[e.key] = { time: e.time, width: e.width, height: e.height, remote: false };
        for (const e of remote) info[e.key] = { time: e.time, width: e.width, height: e.height, remote: true };
        const merged = (filter === "immich" ? [] : _local).concat(filter === "local" ? [] : remote)
            .sort((a, b) => b.time - a.time).map(e => e.key);
        // Only when something changed: the grid's layout reads it, so a new object rebuilds every tile
        // (and replays their fade-in) each time the album is checked again
        if (JSON.stringify(info) !== JSON.stringify(_info)) _info = info;
        _remember();
        if (merged.join("\n") === paths.join("\n")) return; // Unchanged: the grid isn't rebuilt
        const current = currentEntry;
        paths = merged;
        if (current !== "") viewerIndex = Math.max(0, merged.indexOf(current)); // Stay on the one being viewed
        else if (page === "shots" && paths.length > 0) viewerIndex = 0; // Opening: the newest
    }
    Process {
        id: finder
        command: [Quickshell.shellPath("scripts/game-launcher/find_screenshots.py"), root.appid, root.game?.gameDir || "", root.game?.flatpakId || "",
                  root.game?.name || ""] // The name: where the shell saves them (game_screenshot.sh)
        stdout: StdioCollector {
            onStreamFinished: {
                const folderLine = text.split("\n").find(l => l.startsWith("folder\t"));
                root.screenshotFolder = folderLine ? folderLine.substring(7) : "";
                root._local = text.split("\n").map(l => l.split("\t")).filter(f => f.length >= 4).map(f => {
                    const path = f.slice(3).join("\t");
                    return { key: path, time: parseFloat(f[0]), width: parseInt(f[1]), height: parseInt(f[2]), name: path.replace(/^.*\//, "") };
                });
                root._merge();
            }
        }
    }

    // ── Immich: the album named after the game (as GameLauncherService.uploadToImmich makes them) ──
    property string immichAlbumId: ""
    property bool _albumLoading: false
    function isRemote(entry) { return entry.startsWith("immich:"); }
    readonly property var localPaths: paths.filter(p => !isRemote(p))
    readonly property bool currentIsRemote: viewing && isRemote(currentEntry)
    // An image to show: the file, or the server's copy once fetched ("" until then: the tile waits).
    // Fetched with the key in a header, into a private cache: an Image can't send headers, and a key in
    // the URL would land in proxies' access logs
    property var _fetched: ({}) // asset id -> path
    function sourceFor(entry) {
        if (!isRemote(entry)) return "file://" + entry;
        const path = _fetched[entry.substring(7)];
        return path ? "file://" + path : "";
    }
    // Copies arrive one by one: handed to the tiles in batches, so the tiles aren't all re-bound per copy
    property var _fetchedPending: ({})
    Timer {
        id: fetchedFlush
        interval: 120
        onTriggered: { root._fetched = Object.assign({}, root._fetched, root._fetchedPending); root._fetchedPending = {}; root._remember(); }
    }
    Process {
        id: mediaFetcher
        environment: ({ IMMICH_API_KEY: GameLauncherService.immichApiKey }) // Not an argument: any process can read those (ps)
        stdout: SplitParser {
            onRead: line => {
                const [id, path] = line.split("\t");
                if (!path) return;
                root._fetchedPending[id] = path;
                if (!fetchedFlush.running) fetchedFlush.start();
            }
        }
    }
    // An upload from here may have made the album or added to it
    Connections {
        target: GameLauncherService
        function onImmichUploadFinished(album) { if (root.shown && album === root.game?.name) root.fetchImmichAlbum(); }
    }
    function fetchImmichAlbum() {
        if (!GameLauncherService.immichReady || !game?.name) { _remote = []; immichAlbumId = ""; _albumLoading = false; return; }
        const name = game.name;
        _albumLoading = true;
        const failed = () => { if (game?.name === name) _albumLoading = false; };
        _immichRequest("GET", `/albums?name=${encodeURIComponent(name)}&isOwned=true`, null, failed, albums => {
            if (game?.name !== name) return; // Moved on to another game meanwhile
            const album = albums.find(a => a.albumName === name);
            immichAlbumId = album?.id ?? "";
            if (!album) { _remote = []; GameLauncherService.rememberImmichShots(game.id, []); _merge(); _albumLoading = false; return; }
            _immichRequest("POST", "/search/metadata", { albumIds: [album.id], type: "IMAGE", order: "desc", size: 1000 }, failed, result => {
                if (game?.name !== name) return;
                const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i; // They go in URLs and file names
                _remote = (result.assets?.items ?? []).filter(a => uuid.test(a.id)).map(a => ({
                    key: "immich:" + a.id, time: (Date.parse(a.fileCreatedAt) || 0) / 1000,
                    width: a.width ?? 0, height: a.height ?? 0, name: a.originalFileName
                }));
                GameLauncherService.rememberImmichShots(game.id, _remote.map(e => e.name));
                _merge();
                _albumLoading = false;
                mediaFetcher.running = false;
                mediaFetcher.command = [Quickshell.shellPath("scripts/game-launcher/immich_media.py"), GameLauncherService.immichUrl,
                                        GameLauncherService.cacheDir, ..._remote.map(e => e.key.substring(7))];
                if (_remote.length > 0) mediaFetcher.running = true;
            });
        });
    }
    // The panel is made anew each time it opens: a request still out when it closes is dropped, or its answer
    // would come back to a panel that's gone
    property var _requests: []
    Component.onDestruction: { for (const r of _requests) { r.dropped = true; r.xhr.abort(); } }
    function _immichRequest(method, path, body, failed, done) {
        const xhr = new XMLHttpRequest();
        const req = { xhr, dropped: false };
        _requests.push(req);
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || req.dropped) return;
            _requests = _requests.filter(r => r !== req);
            if (xhr.status >= 200 && xhr.status < 300) {
                try { done(JSON.parse(xhr.responseText)); return; } catch (e) { console.warn("[Screenshots] Immich:", e); }
            } else {
                console.warn("[Screenshots] Immich", method, path.replace(/\?.*/, ""), "→", xhr.status); // Not the query: no names in logs
            }
            failed();
        };
        xhr.open(method, GameLauncherService.immichUrl + "/api" + path);
        xhr.setRequestHeader("x-api-key", GameLauncherService.immichApiKey);
        xhr.setRequestHeader("Accept", "application/json");
        if (body) xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(body ? JSON.stringify(body) : null);
    }

    // ── Actions ──
    // Outside: a file in the image viewer; an Immich photo on its page in Immich
    function openExternally(entry) {
        Quickshell.execDetached(["xdg-open", isRemote(entry) ? `${GameLauncherService.immichUrl}/photos/${entry.substring(7)}` : entry]);
    }
    // The shot just copied: the viewer's copy button shows a tick, a grid tile a "Copied" badge
    property string copiedEntry: ""
    readonly property bool copied: copiedEntry !== "" && copiedEntry === currentEntry
    Timer { id: copiedTimer; interval: 1500; onTriggered: root.copiedEntry = "" }
    function copyCurrent() { copyEntry(currentEntry); }
    // Always copied as PNG: Chromium/Electron apps (Vesktop, browsers) only paste image/png,
    // and a game's own folder may hold JPEGs. The tick/badge only shows once it's really copied
    function copyEntry(entry) {
        if (!entry) return;
        copier.running = false;
        copier.entry = entry;
        copier.command = isRemote(entry)
            ? ["bash", "-o", "pipefail", "-c", 'curl -sf -H "x-api-key: $IMMICH_API_KEY" "$0" | magick - png:- | wl-copy --type image/png',
               `${GameLauncherService.immichUrl}/api/assets/${entry.substring(7)}/original`]
            : ["bash", "-o", "pipefail", "-c", 'case "${0,,}" in *.png) wl-copy --type image/png < "$0" ;; *) magick "$0" png:- | wl-copy --type image/png ;; esac', entry];
        copier.running = true;
    }
    Process { // Remote ones: the full-size original, from the server
        id: copier
        property string entry
        environment: ({ IMMICH_API_KEY: GameLauncherService.immichApiKey }) // Not an argument: any process can read those (ps)
        onExited: exitCode => { if (exitCode === 0) { root.copiedEntry = copier.entry; copiedTimer.restart(); } }
    }
    // Trash asks twice: the first click (or Delete) arms it, red, and a second one within 4 s moves the shot or clip
    // to the Trash. Moving to another one, or waiting, puts it back
    property bool trashArmed: false
    function requestTrash() {
        if (!trashArmed) { trashArmed = true; trashDisarm.restart(); return; }
        trashArmed = false;
        if (onShots) trashCurrent(); else clipsPage.trashCurrent();
    }
    Timer { id: trashDisarm; interval: 4000; onTriggered: root.trashArmed = false }
    Connections { target: clipsPage; function onPlayerIndexChanged() { root.trashArmed = false; } }
    // To the Trash (so it can be got back)
    function trashCurrent() {
        const i = viewerIndex, path = currentEntry;
        if (isRemote(path)) return;
        Quickshell.execDetached(["gio", "trash", "--", path]);
        // Merged again (and remembered, or it'd show again for a moment next time): the counts and the filter
        // follow, so trashing the last one on disk under "This PC" lands on all of them, not an empty page.
        // An uploaded copy of it in the album shows again in its place
        _local = _local.filter(e => e.key !== path);
        _merge();
        // On to the next one (the one before, if it was the last); none left: the empty page
        viewerIndex = paths.length === 0 ? -1 : Math.min(i, paths.length - 1);
    }
    onViewerIndexChanged: trashArmed = false

    // Keys, from the details page's handler while this is open. Returns whether it used the key
    function handleKey(key, modifiers) {
        if (key === Qt.Key_Tab && !clipsPage.trimming) { page = onShots ? "clips" : "shots"; return true; }
        if (key === Qt.Key_Delete && (onShots ? viewing && !currentIsRemote : clipsPage.viewing)) { requestTrash(); return true; }
        if (!onShots) {
            if (clipsPage.handleKey(key, modifiers)) return true;
            if (key === Qt.Key_Escape) { closeRequested(); return true; }
            return false;
        }
        if (key === Qt.Key_C && (modifiers & Qt.ControlModifier)) { if (viewing) copyCurrent(); return true; }
        if (key === Qt.Key_Escape) { closeRequested(); return true; }
        if (viewing && (key === Qt.Key_Left || key === Qt.Key_Right)) {
            viewerIndex = Math.max(0, Math.min(paths.length - 1, viewerIndex + (key === Qt.Key_Left ? -1 : 1)));
            return true;
        }
        if (viewing && (key === Qt.Key_Home || key === Qt.Key_End)) { viewerIndex = key === Qt.Key_Home ? 0 : paths.length - 1; return true; }
        // Not on to the details page: Enter there plays the game, the arrows would move the page under it
        return key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Up || key === Qt.Key_Down;
    }

    // ── Dates and shapes ──
    function _day(t) { const d = new Date(t * 1000); return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime(); }
    // "Today", "Yesterday", a weekday this week, else the date (with the year when it isn't this one)
    function dayLabel(t) {
        if (!(t > 0)) return Translation.tr("Undated");
        const days = Math.round((_day(Date.now() / 1000) - _day(t)) / 86400000);
        const d = new Date(t * 1000);
        if (days === 0) return Translation.tr("Today");
        if (days === 1) return Translation.tr("Yesterday");
        if (days > 1 && days < 7) return d.toLocaleDateString(Qt.locale(), "dddd");
        return d.toLocaleDateString(Qt.locale(), d.getFullYear() === new Date().getFullYear() ? "MMMM d" : "MMMM d, yyyy");
    }
    function timeLabel(t) { return t > 0 ? new Date(t * 1000).toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : ""; }
    function aspectOf(entry) { // Width / height, kept sane for odd sizes; 16:9 when unknown
        const i = _info[entry];
        return i && i.width > 0 && i.height > 0 ? Math.max(0.5, Math.min(3, i.width / i.height)) : 16 / 9;
    }

    // ── Banner: the game's art across the top, carrying everything in glass capsules (each button says what it is
    //    on hover): close (on Clips, back to all of them while one plays), the game's logo, the pages with their
    //    counts, then on the right where the shots are, the actions for what's showing, and a clip's Trash ──
    Item {
        id: banner
        anchors { top: parent.top; topMargin: 14; left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20 }
        height: 64
        readonly property int shotCount: root.localCount + root.remoteCount
        function counted(name, n) { return n > 0 ? `${name} (${n})` : name; }

        ArtBanner {
            id: bannerArt
            anchors.fill: parent
            game: root.game
            showCover: false
            shadeStart: 0.75; shadeMid: 0.45; shadeEnd: 0.8 // The art shows (its pieces are glass), darker under the buttons
        }
        GlassEdge { anchors.fill: parent; radius: bannerArt.radius }
        SheetIconButton { // Close
            id: closeButton
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            grouped: false
            buttonRadius: height / 2
            colBackground: root.glassOverArt
            colBackgroundHover: root.glassOverArtHover
            iconName: "close"
            tip: Translation.tr("Close")
            onClicked: root.closeRequested()
        }
        Image { // The game's logo, else its name
            id: bannerLogo
            anchors { left: closeButton.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
            readonly property string art: GameLauncherService.logoArt(root.game)
            source: art ? "file://" + art : ""
            height: 40
            width: status === Image.Ready ? Math.min(130, Math.round(height * implicitWidth / Math.max(1, implicitHeight))) : 0
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            sourceSize.height: 80
        }
        StyledText {
            id: bannerName
            visible: bannerLogo.width === 0
            anchors { left: closeButton.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
            width: Math.min(implicitWidth, 200) // (Only placed after while it shows: the pages go after the logo otherwise)
            elide: Text.ElideRight
            text: root.game?.name ?? ""
            font.pixelSize: Appearance.font.pixelSize.large; font.weight: Font.DemiBold
            color: Appearance.colors.colOnArt
        }
        GlassPiece { // The pages, one lit capsule
            spacing: 2
            lit: true
            anchors { left: bannerLogo.width > 0 ? bannerLogo.right : bannerName.right; leftMargin: 16; verticalCenter: parent.verticalCenter }
            GlassSegment {
                lit: true
                iconName: "photo_library"; label: Translation.tr("Screenshots"); count: banner.shotCount > 0 ? banner.shotCount : -1
                on: root.onShots
                onClicked: root.page = "shots"
            }
            GlassSegment {
                lit: true
                iconName: "movie"; label: Translation.tr("Clips"); count: clipsPage.clips.length > 0 ? clipsPage.clips.length : -1
                on: !root.onShots
                onClicked: root.page = "clips"
            }
        }
        Row {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 10
            GlassPiece { // Where the shots are: only with some of both
                spacing: 2
                lit: true
                visible: root.onShots && root.localCount > 0 && root.remoteCount > 0
                GroupButton {
                    iconName: "apps"; active: root.filter === "all"
                    tip: banner.counted(Translation.tr("Everywhere"), banner.shotCount)
                    onClicked: root.filter = "all"
                }
                GroupButton {
                    iconName: "computer"; active: root.filter === "local"
                    tip: banner.counted(Translation.tr("On this PC"), root.localCount)
                    onClicked: root.filter = "local"
                }
                GroupButton {
                    iconName: "cloud"; active: root.filter === "immich"
                    tip: banner.counted(Translation.tr("In Immich"), root.remoteCount)
                    onClicked: root.filter = "immich"
                }
            }
            GlassPiece { // The page's own: its folder, the Immich album, all of them up (one's own are on it)
                spacing: 2
                lit: true
                GroupButton { // Screenshots: the folder the newest one on disk is in, else where they go (made if missing)
                    visible: root.onShots ? root.localPaths.length > 0 || root.screenshotFolder !== "" : true
                    iconName: "folder_open"
                    tip: root.onShots ? Translation.tr("Open screenshots folder") : Translation.tr("Open clips folder")
                    onClicked: {
                        if (!root.onShots) { clipsPage.openFolder(); return; }
                        Quickshell.execDetached(["sh", "-c", 'mkdir -p -- "$1" && xdg-open "$1"', "open-folder",
                            root.localPaths.length > 0 ? root.localPaths[0].replace(/\/[^/]*$/, "") : root.screenshotFolder]);
                    }
                }
                GroupButton {
                    visible: root.onShots && root.immichAlbumId !== "" && GameLauncherService.immichReady
                    iconName: "photo_album"; tip: Translation.tr("Open album in Immich")
                    onClicked: Quickshell.execDetached(["xdg-open", `${GameLauncherService.immichUrl}/albums/${root.immichAlbumId}`])
                }
                // ── Immich: all of them (not the album's own photos: they're there already). Clips are "backed up" ──
                GroupButton {
                    readonly property var files: root.onShots ? root.localPaths : clipsPage.clips.map(c => c.path)
                    readonly property string uploadState: GameLauncherService.immichUploadState
                    visible: GameLauncherService.immichReady && files.length > 0
                    enabled: uploadState !== "uploading"
                    iconName: ({ uploading: "hourglass_top", done: "check", failed: "error" })[uploadState] ?? "cloud_upload"
                    tip: uploadState === "uploading" ? Translation.tr("Uploading to Immich…")
                        : uploadState === "failed" ? Translation.tr("Upload failed")
                        : (root.onShots ? Translation.tr("Upload all %1 to Immich") : Translation.tr("Back up all %1 to Immich")).arg(files.length)
                    onClicked: GameLauncherService.uploadToImmich(files, root.game?.name ?? "")
                }
            }
        }
    }
    // A button in a glass capsule: round, a soft circle on hover, the accent one while it's on (red: Trash armed)
    component GroupButton: SheetIconButton {
        joined: true; across: true // For its icon's colours
        width: 28; height: 28
        buttonRadiusLeft: -1; buttonRadiusRight: -1
        buttonRadius: height / 2
        colBackground: active ? (danger ? Appearance.colors.colError : Appearance.colors.colLayer3Accent) : ColorUtils.transparentize(Appearance.colors.colInk, 1)
        colBackgroundHover: active ? (danger ? Appearance.colors.colError : Appearance.colors.colLayer3AccentHover)
            : danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.85) : Appearance.ink(0.08)
    }

    CaptureEmptyState { // None yet: the page as it will be, waiting
        anchors.fill: stage
        visible: root.onShots && root.paths.length === 0
        game: root.game
        loading: root.loading
        icon: "add_a_photo"
        title: root.loading ? Translation.tr("Looking for screenshots…") : Translation.tr("Your first screenshot goes here")
        before: Translation.tr("Press")
        key: "F12" // Steam's, in any game
        after: Translation.tr("while playing. Steam saves it, and it shows up here")
    }

    // ── Clips page ──
    ClipsPage {
        id: clipsPage
        trashArmed: root.trashArmed // Its Trash button, asked twice as a shot's
        onTrashRequested: root.requestTrash()
        anchors { top: banner.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        visible: !root.onShots
        game: root.game
        active: root.shown && !root.onShots
    }

    // ── Viewer: the shot large under the banner, as tall as the room, what it is and its actions on it, the others
    //    two across in a well on its right, the two centred together. The viewer keeps all the room the well leaves
    //    (every shot's size is worked out from that), moved so the picture centred in it sits beside the well ──
    Item {
        id: stage
        anchors { top: banner.bottom; topMargin: 12; bottom: parent.bottom; bottomMargin: 16; left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20 }
    }
    readonly property real stripGap: 16
    readonly property real stripSpace: stripWell.visible ? stripWell.width + stripGap : 0
    Item {
        id: viewer
        readonly property real targetWidth: shownWidth(root.currentEntry) // Not the easing one
        readonly property real contentWidth: targetWidth
        readonly property real groupLeft: stage.x + (stage.width - contentWidth - root.stripSpace) / 2
        anchors { top: stage.top; bottom: stage.bottom }
        x: groupLeft + contentWidth / 2 - width / 2
        width: stage.width - root.stripSpace
        Behavior on x { enabled: root.viewing; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } } // As the picture's size
        visible: root.viewing
        readonly property string source: root.currentEntry !== "" ? root.sourceFor(root.currentEntry) : ""
        readonly property real aspect: root.aspectOf(root.currentEntry)
        // The size a shot is shown at in this frame, and decoded at: from the target size, never the animating one,
        // so the picture's size easing between shapes doesn't decode it again on the way (in steps, a little sharper
        // than shown, without decoding a 4K shot in full)
        function shownWidth(entry) { return Math.round(Math.min(width, height * root.aspectOf(entry))); }
        function decodeWidth(entry) { return Math.ceil(shownWidth(entry) * 1.5 / 256) * 256; }
        // Stepping to another shot: the one before stays on top while the new one decodes, then the new one slides
        // in from the side it's on as the old one slides out the other way and fades
        property string _last: ""
        property string _lastEntry: ""
        property string _ghostEntry: "" // The one the ghost shows, for its decode size (so it's the cached copy)
        property int _lastIndex: -1
        property int _dir: 1 // +1: moved on (it comes in from the right), -1: back
        property bool _revealed: false // Once per shot: a second start would jump it back mid-slide
        readonly property real slide: 48
        onSourceChanged: {
            enter.stop(); ghostFade.stop();
            _revealed = false;
            // From viewerIndex itself: it's already the new one here (a binding on it might not be yet)
            _dir = root.viewerIndex >= _lastIndex ? 1 : -1;
            _lastIndex = root.viewerIndex;
            _ghostEntry = _lastEntry;
            ghost.source = fullImage.loadedOnce ? _last : "";
            ghost.opacity = 1; ghost.shift = 0;
            _last = source;
            _lastEntry = root.currentEntry;
            // One shown before (or preloaded) is in the cache: Ready at once, with no status change to start on
            Qt.callLater(() => { if (fullImage.status === Image.Ready) viewer.reveal(); });
        }
        function reveal() {
            if (_revealed) return;
            _revealed = true;
            if (ghost.source == "") return; // The first one: it just fades in
            fullImage.shift = _dir * slide;
            enter.restart(); ghostFade.restart();
        }
        onVisibleChanged: if (!visible) { fullImage.loadedOnce = false; ghost.source = ""; _last = ""; _lastEntry = ""; _lastIndex = -1; }

        // The shots either side, decoded ahead at the size they'll be shown at, so stepping to them is instant
        Preload { offset: -1 }
        Preload { offset: 1 }
        component Preload: Image {
            property int offset
            readonly property int at: root.viewerIndex + offset
            readonly property string entry: root.viewing && at >= 0 && at < root.paths.length ? root.paths[at] : ""
            visible: false
            asynchronous: true
            source: entry !== "" ? root.sourceFor(entry) : ""
            sourceSize.width: entry !== "" ? viewer.decodeWidth(entry) : 0
        }

        ClippingRectangle { // The picture's own rect, fitted from its known shape, so the rounding is on its corners
            id: picture
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
            // Eased between shots of different shapes instead of snapping
            width: viewer.shownWidth(root.currentEntry)
            height: Math.round(viewer.shownWidth(root.currentEntry) / viewer.aspect)
            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            radius: 20
            color: Appearance.colors.colLayer1
            Image { // A small copy first (quick to decode), shown while the full size loads
                anchors.fill: parent
                source: viewer.source
                sourceSize.width: 480
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: fullImage.status !== Image.Ready
            }
            Image {
                id: fullImage
                anchors.fill: parent
                source: viewer.source
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                retainWhileLoading: true // The last one stays up (under the ghost) instead of flashing the small copy
                sourceSize.width: viewer.decodeWidth(root.currentEntry)
                property bool loadedOnce: false
                property real shift: 0
                transform: Translate { x: fullImage.shift }
                onStatusChanged: if (status === Image.Ready) { loadedOnce = true; viewer.reveal(); }
                opacity: loadedOnce ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                NumberAnimation on shift { id: enter; running: false; to: 0; duration: 280; easing.type: Easing.OutCubic }
            }
            Image {
                id: ghost
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: viewer.decodeWidth(viewer._ghostEntry) // Same size as it was shown: still in the cache
                visible: source != "" && opacity > 0
                property real shift: 0
                transform: Translate { x: ghost.shift }
                ParallelAnimation {
                    id: ghostFade
                    NumberAnimation { target: ghost; property: "opacity"; to: 0; duration: 220; easing.type: Easing.OutCubic }
                    NumberAnimation { target: ghost; property: "shift"; to: -viewer._dir * viewer.slide; duration: 280; easing.type: Easing.OutCubic }
                }
            }
            MouseArea { // Click the picture to open it outside (image viewer, or its page in Immich)
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openExternally(root.currentEntry)
            }
            MaterialSymbol { // Not fetched from Immich yet, or unreadable
                anchors.centerIn: parent
                visible: viewer.source === "" || fullImage.status === Image.Error
                text: fullImage.status === Image.Error ? "broken_image" : "hourglass_empty"
                iconSize: 28
                color: Appearance.colors.colSubtext
            }
            Rectangle { // A shade along its foot, for what's on it
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 96
                gradient: Gradient {
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 1; color: ColorUtils.transparentize("black", 0.4) }
                }
            }
        }
        Rectangle { // A fine rim round it
            anchors.fill: picture
            radius: picture.radius
            color: "transparent"
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.12) }
        }
        Row { // When it was taken, its size, where it is: glass chips at its foot
            id: details
            anchors { left: picture.left; leftMargin: 14; bottom: picture.bottom; bottomMargin: 14; right: shotActions.left; rightMargin: 10 }
            spacing: 6
            clip: true
            readonly property var info: root._info[root.currentEntry] ?? ({})
            InfoChip {
                icon: "schedule"
                text: {
                    const t = details.info.time ?? 0;
                    if (!(t > 0)) return "";
                    const d = new Date(t * 1000);
                    const date = d.toLocaleDateString(Qt.locale(), d.getFullYear() === new Date().getFullYear() ? "ddd, MMM d" : "MMM d, yyyy");
                    return `${date} · ${root.timeLabel(t)}`;
                }
            }
            InfoChip { icon: "aspect_ratio"; text: (details.info.width ?? 0) > 0 ? `${details.info.width} × ${details.info.height}` : "" }
            InfoChip { icon: details.info.remote ? "cloud" : "computer"; text: details.info.remote ? Translation.tr("Immich") : Translation.tr("This PC") }
        }
        Row { // What it can do: round glass buttons in its corner
            id: shotActions
            anchors { right: picture.right; rightMargin: 14; bottom: picture.bottom; bottomMargin: 12 }
            spacing: 6
            ShotButton {
                iconName: root.copied ? "check" : "content_copy"
                tip: root.copied ? Translation.tr("Copied") : Translation.tr("Copy image (Ctrl+C)")
                onClicked: root.copyCurrent()
            }
            ShotButton {
                iconName: "open_in_new"
                tip: root.currentIsRemote ? Translation.tr("Open in Immich") : Translation.tr("Open in image viewer")
                onClicked: root.openExternally(root.currentEntry)
            }
            ShotButton {
                visible: !root.currentIsRemote
                iconName: "folder_open"; tip: Translation.tr("Show in its folder")
                onClicked: Quickshell.execDetached(["xdg-open", root.currentEntry.replace(/\/[^/]*$/, "")])
            }
            ShotButton {
                readonly property string uploadState: GameLauncherService.immichUploadState
                visible: GameLauncherService.immichReady && !root.currentIsRemote
                enabled: uploadState !== "uploading"
                iconName: ({ uploading: "hourglass_top", done: "check", failed: "error" })[uploadState] ?? "cloud_upload"
                tip: uploadState === "uploading" ? Translation.tr("Uploading to Immich…")
                    : uploadState === "failed" ? Translation.tr("Upload failed") : Translation.tr("Upload to Immich")
                onClicked: GameLauncherService.uploadToImmich([root.currentEntry], root.game?.name ?? "")
            }
            ShotButton { // Asked twice
                visible: !root.currentIsRemote
                danger: true
                armed: root.trashArmed
                iconName: root.trashArmed ? "delete_forever" : "delete"
                tip: root.trashArmed ? Translation.tr("Click again to move to Trash") : Translation.tr("Move to Trash (Delete)")
                onClicked: root.requestTrash()
            }
        }
        SheetNavButton { anchors { left: picture.left; leftMargin: 10; verticalCenter: picture.verticalCenter } iconName: "chevron_left"; enabled: root.viewerIndex > 0; onClicked: root.viewerIndex-- }
        SheetNavButton { anchors { right: picture.right; rightMargin: 10; verticalCenter: picture.verticalCenter } iconName: "chevron_right"; enabled: root.viewerIndex < root.paths.length - 1; onClicked: root.viewerIndex++ }
    }
    // A detail on the picture: a glass chip (hidden without text)
    component InfoChip: Rectangle {
        id: chip
        property string icon
        property string text
        visible: text !== ""
        width: chipRow.implicitWidth + 20
        height: 26
        radius: height / 2
        color: ColorUtils.transparentize("black", 0.45)
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 5
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: chip.icon; iconSize: 14; color: Appearance.colors.colArtAccent }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.text
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: "white"
            }
        }
    }
    // An action on the picture: a round glass button, red for Trash (solid once it's armed)
    component ShotButton: RippleButton {
        id: sbtn
        property string iconName
        property string tip
        property bool danger: false
        property bool armed: false
        width: 36; height: 36
        padding: 0
        buttonRadius: height / 2
        colBackground: armed ? Appearance.colors.colError : ColorUtils.transparentize("black", 0.45)
        colBackgroundHover: armed ? Appearance.colors.colError : danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.6) : ColorUtils.transparentize("black", 0.25)
        colRipple: Qt.rgba(1, 1, 1, 0.2)
        focusPolicy: Qt.NoFocus // The page keeps the keys
        contentItem: Item {
            Rectangle { anchors.fill: parent; radius: height / 2; color: "transparent"; border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) } }
            MaterialSymbol {
                anchors.centerIn: parent
                text: sbtn.iconName
                iconSize: 17
                color: sbtn.armed ? Appearance.colors.colOnError : sbtn.danger ? Appearance.colors.colArtError : "white"
            }
        }
        StyledToolTip { text: sbtn.tip }
    }
    // The others as a list in a well beside it, as tall as the room: each a thumb, when and how big; the one shown lit,
    // kept in sight
    GlassWell {
        id: stripWell
        visible: root.viewing && root.paths.length > 1 // One shot: nothing to pick between
        x: viewer.groupLeft + viewer.contentWidth + root.stripGap
        y: stage.y
        Behavior on x { enabled: root.viewing; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        width: 344
        height: stage.height // The full height, however many there are
        radius: 22
        ListView {
            id: filmstrip
            anchors { fill: parent; margins: 8 }
            spacing: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.paths
            currentIndex: root.viewerIndex
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            layer.enabled: !(atYBeginning && atYEnd)
            layer.effect: ScrollFadeMask { topActive: !filmstrip.atYBeginning; bottomActive: !filmstrip.atYEnd }
            delegate: ListRow {
                id: shotRow
                required property string modelData
                required property int index
                readonly property var info: root._info[modelData] ?? ({})
                width: filmstrip.width
                selected: index === root.viewerIndex
                title: (info.time ?? 0) > 0 ? `${root.dayLabel(info.time)} · ${root.timeLabel(info.time)}` : Translation.tr("Undated")
                detail: [(info.width ?? 0) > 0 ? `${info.width} × ${info.height}` : "", info.remote ? Translation.tr("Immich") : ""]
                    .filter(t => t).join(" · ")
                onClicked: root.viewerIndex = index
                Tile {
                    anchors.fill: parent
                    entry: shotRow.modelData
                    current: shotRow.selected || shotRow.hovered
                    onClicked: root.viewerIndex = shotRow.index
                }
            }
        }
    }

    // A row of the list beside the large one: a capsule with its thumb, when and how big; the one shown lit
    component ListRow: Item {
        id: lrow
        property bool selected: false
        property string title
        property string detail
        default property alias thumb: thumbSlot.data
        signal clicked()
        height: 64
        readonly property bool hovered: rowHover.hovered
        LitCapsule {
            anchors.fill: parent
            radius: 18
            visible: lrow.selected
            strength: 1.4
        }
        Rectangle {
            anchors.fill: parent
            radius: 18
            visible: !lrow.selected
            color: Appearance.ink(rowHover.hovered ? 0.07 : 0.035)
            border { width: 1; color: Appearance.ink(0.08) }
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Item { id: thumbSlot; x: 6; y: 6; width: 92; height: 52 }
        Column {
            anchors { left: thumbSlot.right; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 3
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: lrow.title
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: lrow.selected ? Font.DemiBold : Font.Normal
                color: lrow.selected ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5) : Appearance.colors.colOnLayer3
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                visible: text !== ""
                text: lrow.detail
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtext
            }
        }
        HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: lrow.clicked() }
    }

    // A shot's thumb in the list: rounded, decoded about at its own size, dimmed unless it's the one shown or pointed at
    // (then an accent ring); a cloud mark when it's from Immich
    component Tile: Item {
        id: tile
        property string entry
        property bool current: false
        property real tl: 12
        property real tr: 12
        property real bl: 12
        property real br: 12
        signal clicked()
        readonly property bool hovered: tileMa.containsMouse
        ClippingRectangle { // Rounded without an offscreen layer per tile
            id: frame
            anchors.fill: parent
            topLeftRadius: tile.tl; topRightRadius: tile.tr; bottomLeftRadius: tile.bl; bottomRightRadius: tile.br
            color: Appearance.colors.colLayer1
            Image {
                id: thumb
                anchors.fill: parent
                source: root.sourceFor(tile.entry)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(Math.ceil(frame.width / 64) * 64, Math.ceil(frame.height / 64) * 64) // Cropped to cover the tile
                opacity: status !== Image.Ready ? 0 : tile.current || tile.hovered ? 1 : 0.5
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
            Rectangle { // A faint edge, so dark shots don't melt into the panel
                anchors.fill: parent
                topLeftRadius: tile.tl; topRightRadius: tile.tr; bottomLeftRadius: tile.bl; bottomRightRadius: tile.br
                color: "transparent"
                border.width: 1
                border.color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.88)
                visible: thumb.status === Image.Ready
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: thumb.status !== Image.Ready
                text: thumb.status === Image.Error ? "broken_image" : "hourglass_empty"
                iconSize: 16
                color: Appearance.colors.colSubtext
            }
            Rectangle { // From the Immich album, not on disk
                anchors { right: parent.right; bottom: parent.bottom; margins: 4 }
                visible: root.isRemote(tile.entry) && thumb.status === Image.Ready
                width: 18; height: width
                radius: width / 2
                color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.25)
                MaterialSymbol { anchors.centerIn: parent; text: "cloud"; iconSize: 12; color: Appearance.colors.colOnLayer0 }
            }
        }
        Rectangle { // The ring
            anchors.fill: parent
            topLeftRadius: tile.tl; topRightRadius: tile.tr; bottomLeftRadius: tile.bl; bottomRightRadius: tile.br
            color: "transparent"
            border.width: 2
            border.color: Appearance.colors.colPrimary
            opacity: tile.current || tile.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
        MouseArea {
            id: tileMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }


}
