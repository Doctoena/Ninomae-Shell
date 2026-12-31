import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Library statistics. A header: ← Library joined to the page itself, tinted (Stats and the hours played), then three
// facts as one capsule of joined pieces (games played, the last two weeks tinted, ProtonDB; the median and the tiers
// in their tooltips). Under it, two wells: Recently played (what you've played most lately on its art with its time
// big, joined to the latest as a stack of rows with when and a bar of their last two weeks, the one played last
// tinted) and Most played (seven, ranked in discs with the top one lit, then the rest as one, in two stacked columns:
// each with its share of all your time and when it was last played, dimmed after a year). Across the foot one slim
// well: the drive as a bar of joined slices in one fading accent, a joined piece under each as wide as it (its cover,
// name and size), what's downloading tinted with its slice filling up, free at the end, what uninstalled games left
// on its title's line; the newest captures at its right end, the folders joined on after them. Every game opens its
// details.
Item {
    id: root
    signal backPressed()
    signal gameSelected(var game)
    signal capturesSelected(var game, string page) // A capture's game, on its Captures (page: shots or clips)
    property bool animationReady: false
    // Built ahead by the launcher (hidden): the scripts read again each time it's shown, so it's never stale, and
    // a result the same as last time changes nothing
    property bool shown: true
    onShownChanged: if (shown) refresh()
    function refresh() { _readDiskSizes(); leftoversProc.running = true; capturesProc.running = true; librariesProc.running = true; }
    Component.onCompleted: { _animTimer.start(); refresh(); _recompute(); _syncDownloads(); }
    Timer { id: _animTimer; interval: 50; onTriggered: root.animationReady = true }

    // ─── Helpers ──────────────────────────────────────────────
    function _thousands(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
    function _formatTime(minutes) {
        minutes = Math.round(minutes);
        if (minutes < 60) return minutes + "m";
        const h = Math.floor(minutes / 60);
        if (h >= 100) return _thousands(h) + "h";
        const m = minutes % 60;
        return m > 0 ? h + "h " + m + "m" : h + "h";
    }
    function _formatBytes(b) {
        const u = ["B", "KB", "MB", "GB", "TB"]; let i = 0;
        while (b >= 1024 && i < u.length - 1) { b /= 1024; i++; }
        return (i >= 3 ? b.toFixed(1) : Math.round(b)) + " " + u[i];
    }
    readonly property var _tierColors: ({
        "platinum": "#b4c7dc", "gold": "#cfb53b",
        "silver": "#a6a6a6", "bronze": "#cd7f32", "borked": "#ff4444"
    })

    // ─── Data ─────────────────────────────────────────────────
    // Install sizes: Steam's straight from its manifests (no scanning), other installed games' from their folders
    // (a Flatpak game's app and data); re-read when the library changes
    property var _diskSizes: ({})
    property string _diskText: ""
    Process {
        id: diskProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root._diskText) return;
                root._diskText = text;
                try { root._diskSizes = JSON.parse(text); } catch (e) {}
                _statsDebounce.restart();
            }
        }
    }
    function _readDiskSizes() {
        const others = GameLauncherService.games
            .filter(g => !g.id.startsWith("steam_") && (g.stateFlags || 0) !== 0)
            .map(g => ({ id: g.id, gameDir: g.gameDir || "", flatpakId: g.flatpakId || "" }));
        diskProc.running = false;
        diskProc.command = ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/steam_disk_usage.py"), JSON.stringify(others)];
        diskProc.running = true;
    }
    // Leftovers of uninstalled games: the Proton prefixes uninstalling keeps (saves without Steam Cloud live
    // there) and shader caches, with sizes. Listed and deleted by launch_options.py, re-read after a delete
    readonly property string _helper: Quickshell.shellPath("scripts/game-launcher/launch_options.py")
    property var _leftovers: []
    property string _leftoversText: ""
    readonly property real _leftoverTotal: _leftovers.reduce((t, e) => t + e.size, 0)
    property bool _showLeftovers: false
    Process {
        id: leftoversProc
        command: ["python3", "-I", root._helper, "leftovers"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root._leftoversText) return;
                root._leftoversText = text;
                try { root._leftovers = JSON.parse(text); } catch (e) {}
                if (root._leftovers.length === 0) root._showLeftovers = false; // All deleted: back to storage
            }
        }
    }
    Process {
        id: removeLeftoversProc
        stdout: StdioCollector { id: removeOut }
        onExited: {
            let r = null; try { r = JSON.parse(removeOut.text); } catch (e) {}
            if (r?.freed > 0)
                Quickshell.execDetached(["notify-send", "-a", "Game Launcher", "Game Launcher", Translation.tr("Freed %1").arg(root._formatBytes(r.freed))]);
            if (!r?.ok) console.warn("[GameLauncher] remove-leftovers", removeOut.text.trim());
            leftoversProc.running = true;
        }
    }
    function _removeLeftovers(appids) {
        if (removeLeftoversProc.running || appids.length === 0) return;
        removeLeftoversProc.command = ["python3", "-I", root._helper, "remove-leftovers", ...appids];
        removeLeftoversProc.running = true;
    }
    // The library's own entry for a leftover (cover, details page), or just its name
    function _leftoverGame(e) {
        return GameLauncherService.gamesById["steam_" + e.appid] ?? { name: e.name, _placeholder: true };
    }

    // The library's screenshots and clips (scripts/game-launcher/library_captures.py): counts, room, the newest
    property var _captures: null
    property string _capturesText: ""
    Process {
        id: capturesProc
        command: ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/library_captures.py"),
                  GameClips.clipsDir, `${GameLauncherService.cacheDir}/clip-thumbs`]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root._capturesText) return;
                root._capturesText = text;
                try { root._captures = JSON.parse(text); } catch (e) {}
            }
        }
    }
    // A capture's game, by its folder (the game's name made safe): the library by folder name, made once
    readonly property var _gamesByFolder: {
        const m = {};
        for (const g of GameLauncherService.games) {
            const k = GameClips.safeName(g.name);
            if (!(k in m)) m[k] = g;
        }
        return m;
    }
    function _captureGame(c) { return _gamesByFolder[c.game] ?? null; }
    // Free room on the drives Steam's libraries are on (launch_options.py libraries), each drive once
    property real _freeBytes: -1
    property real _driveBytes: -1 // Those drives' whole size
    Process {
        id: librariesProc
        command: ["python3", "-I", root._helper, "libraries"]
        stdout: StdioCollector {
            onStreamFinished: {
                let libs = []; try { libs = JSON.parse(text); } catch (e) {}
                const drives = {};
                for (const l of libs) drives[`${l.free}:${l.size}`] = l; // Same numbers: the same drive
                const list = Object.values(drives);
                root._freeBytes = list.length > 0 ? list.reduce((t, l) => t + l.free, 0) : -1;
                root._driveBytes = list.length > 0 ? list.reduce((t, l) => t + l.size, 0) : -1;
            }
        }
    }
    // What Steam is downloading for the library's games (the Downloads panel's feed), for Storage's top: which
    // ones, replaced only when that changes (the feed sends new numbers every second while one downloads, and
    // a new list would rebuild every row and reload its cover). Each row reads its live numbers (_downloadItem)
    property var _downloads: [] // [{ appid, game }]
    Connections {
        target: GameLauncherService
        function onActiveDownloadsChanged() { root._syncDownloads(); }
    }
    function _syncDownloads() {
        const next = GameLauncherService.activeDownloads.map(d => ({ appid: d.appid, game: GameLauncherService.gamesById["steam_" + d.appid] ?? null }))
            .filter(d => d.game);
        if (next.map(d => d.appid).join() !== _downloads.map(d => d.appid).join()) _downloads = next;
    }
    function _downloadItem(appid) { return GameLauncherService.activeDownloads.find(d => d.appid === appid) ?? null; }
    function _downloadText(d) {
        const pct = d.progress >= 0 ? ` · ${Math.floor(d.progress * 100)}%` : "";
        const what = d.state === "downloading" ? (d.installing ? Translation.tr("Installing") : Translation.tr("Updating"))
            : ["queued", "scheduled"].includes(d.state) ? Translation.tr("Queued") : Translation.tr("Paused");
        return what + pct;
    }

    // Recently played's covers: changed only when their list is a new one (see _recompute's keep)
    property var _recentRows: []
    // Recently played's hero: the most played in the last two weeks, else the latest. Its covers are the rest
    readonly property var _recentHero: _stats?.lately ?? _stats?.recent?.[0] ?? null
    on_StatsChanged: {
        // Without the hero's game: a new array only when its rows change
        const same = (a, b, key) => a.length === b.length && a.every((r, i) => key(r) === key(b[i]));
        // The hero worked out again here: its binding can still hold the last stats' when this runs
        const heroId = (_stats?.lately ?? _stats?.recent?.[0] ?? null)?.game.id;
        const recent = (_stats?.recent ?? []).filter(r => r.game.id !== heroId);
        if (!same(recent, _recentRows, r => `${r.game.id}:${r.last}:${r.recentMin}:${r.sessionMin}`)) _recentRows = recent;
    }
    // The drive bar's slices: the four biggest installs (named), then the rest as one
    readonly property var _driveSlices: {
        const b = _stats?.biggest ?? [];
        const s = b.slice(0, 4).map((r, i) => ({ slice: i, size: r.size, name: r.game.name, game: r.game }));
        const rest = b.slice(4);
        const restSize = rest.reduce((t, r) => t + r.size, 0);
        return restSize > 0 ? s.concat([{ slice: 4, size: restSize, name: rest.length === 1 ? rest[0].game.name : Translation.tr("%1 more").arg(rest.length), game: null }]) : s;
    }
    function _sliceColor(i) { // One accent, fading slice by slice into the well (the layers are see-through: no mix)
        return ColorUtils.transparentize(Appearance.colors.colPrimary, [0, 0.25, 0.45, 0.6, 0.72][Math.min(i, 4)]);
    }

    // Everything below comes from one pass over the library, redone (debounced) when anything it reads changes
    property var _stats: null
    Timer { id: _statsDebounce; interval: 80; onTriggered: root._recompute() }
    Connections {
        target: GameLauncherService
        function onGamesChanged() { root._readDiskSizes(); _statsDebounce.restart() } // Installs change sizes too
        function onSessionDataChanged() { _statsDebounce.restart() }
    }
    readonly property real _twoWeeks: 14 * 24 * 3600 * 1000
    function _median(list) {
        if (list.length === 0) return 0;
        const sorted = list.slice().sort((a, b) => a - b), mid = Math.floor(sorted.length / 2);
        return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
    }
    function _top(list, key, n) { return list.slice().sort((a, b) => b[key] - a[key]).slice(0, n); }
    function _recompute() {
        const games = GameLauncherService.games;
        const sessions = GameLauncherService.sessionData;
        const now = Date.now();
        let totalMin = 0, installed = 0, played = 0, diskTotal = 0, tierGames = 0, recentTotalMin = 0;
        const rows = [], tiers = {}, playedMinutes = [];
        for (let i = 0; i < games.length; i++) {
            const g = games[i];
            // Steam's playtime already includes sessions started from here; other launchers only have ours
            const sd = sessions[g.id];
            const minutes = g.id.startsWith("steam_") ? (g.playtime || 0) : Math.round((sd?.totalTime || 0) / 60000);
            const last = Math.max(g.lastPlayed > 0 && g.lastPlayed <= now ? g.lastPlayed : 0, sd?.lastPlayed || 0);
            const isInstalled = (g.stateFlags || 0) !== 0;
            const size = _diskSizes[g.id] || 0;
            // The launcher's own record of the latest session, when it saw one (games started from here)
            const lastSession = (sd?.sessions ?? []).reduce((a, b) => (!a || b.start > a.start) ? b : a, null);
            // Time played in the last two weeks: Steam's own count (it includes sessions started from here),
            // else the launcher's sessions. Steam's number is from the last scan, so it counts only while the
            // game was played within the two weeks
            const ownRecentMin = Math.round((sd?.sessions ?? []).filter(s => s.start >= now - root._twoWeeks)
                .reduce((t, s) => t + (s.duration || 0), 0) / 60000);
            const steamRecentMin = last >= now - root._twoWeeks ? (g.playtime2Weeks || 0) : 0;
            const recentMin = Math.max(steamRecentMin, ownRecentMin);
            totalMin += minutes;
            recentTotalMin += recentMin;
            if (isInstalled) { installed++; diskTotal += size; }
            if (minutes > 0) { played++; playedMinutes.push(minutes); }
            // ProtonDB for the whole library: rated tiers only ("pending" and unrated games aren't counted)
            if (root._tierColors[g.protondbTier]) { tiers[g.protondbTier] = (tiers[g.protondbTier] || 0) + 1; tierGames++; }
            rows.push({ game: g, minutes: minutes, recentMin: recentMin, last: last, size: size,
                        sessionMin: lastSession ? Math.round(lastSession.duration / 60000) : -1 });
        }
        // The lists: the same arrays as last time while their rows are the same (a new one rebuilds every row and
        // reloads its cover, and this runs a few times as the page opens: sizes, sessions, the library)
        const prev = root._stats;
        const keep = (old, next, key) => old && old.length === next.length && old.every((r, i) => key(r) === key(next[i])) ? old : next;
        const mostPlayed = keep(prev?.mostPlayed, _top(rows.filter(r => r.minutes > 0), "minutes", 10), r => `${r.game.id}:${r.minutes}`);
        const recent = keep(prev?.recent, _top(rows.filter(r => r.last > 0), "last", 10), r => `${r.game.id}:${r.last}:${r.recentMin}:${r.sessionMin}`);
        const biggest = keep(prev?.biggest, _top(rows.filter(r => r.size > 0), "size", Infinity), r => `${r.game.id}:${r.size}`); // Every install: the bar's "N more" counts them
        root._stats = {
            totalMin, total: games.length, installed, played, diskTotal, tierGames, recentTotalMin,
            averageMin: played > 0 ? totalMin / played : 0,
            // The middle of the games played: the average is pulled far up by one or two played for thousands of
            // hours (and down by the many tried for minutes), so it said little about a typical game
            medianMin: root._median(playedMinutes),
            mostPlayed,
            // The banner's game: the most played lately, else the most played of all
            lately: _top(rows.filter(r => r.recentMin > 0), "recentMin", 1)[0] ?? null,
            recent, biggest,
            // Best to worst, the order _tierColors lists them in
            tiers: Object.keys(root._tierColors).filter(k => tiers[k]).map(k => ({ tier: k, count: tiers[k] }))
        };
    }

    // ─── Layout ───────────────────────────────────────────────
    // As the home: the header straight on the launcher, then a block (its edge lit). In the block, Recently played
    // and Most played side by side, the drive and the captures in one slim well across the foot
    readonly property color _wellColor: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
    ColumnLayout {
        id: page
        anchors { fill: parent; margins: 16; topMargin: 13 } // As the home: its toolbar 13 from the top and 13 over the well
        spacing: 13
        opacity: root.animationReady ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

        // ── Header: back, the hours, three facts, straight on the launcher (no strip, as the home's toolbar) ──
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 38 // As tall as what's on it: no dead space round it
            Row { // Back as a worded piece (where it goes), joined to the page itself tinted, as the toolbar's Stats that
                // opened it: its chart disc solid with a glow, its name and the hours
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                spacing: 2
                RippleButton {
                    implicitWidth: backRow.implicitWidth + 30; implicitHeight: 38; padding: 0; horizontalPadding: 0
                    buttonRadius: height / 2
                    buttonRadiusRight: 5
                    colBackground: Appearance.ink(0.05)
                    colBackgroundHover: Appearance.ink(0.1)
                    colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.85)
                    onClicked: root.backPressed()
                    contentItem: Item {
                        Row {
                            id: backRow
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "arrow_back"; iconSize: 18; color: Appearance.colors.colOnLayer0 }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Translation.tr("Library")
                                font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.Medium
                                color: Appearance.colors.colOnLayer0
                            }
                        }
                    }
                }
                Rectangle {
                    width: pageRow.implicitWidth + 22
                    height: 38
                    topLeftRadius: 5; bottomLeftRadius: 5; topRightRadius: height / 2; bottomRightRadius: height / 2
                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                    Row {
                        id: pageRow
                        x: 5
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9
                        Disc { anchors.verticalCenter: parent.verticalCenter; lit: true; icon: "bar_chart" }
                        StyledText {
                            id: pageName
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("Stats")
                            font.pixelSize: Appearance.font.pixelSize.normal; font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            anchors.baseline: pageName.baseline
                            text: root._formatTime(root._stats?.totalMin ?? 0)
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.family: Appearance.font.family.numbers
                            font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                            color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5)
                        }
                        StyledText {
                            anchors.baseline: pageName.baseline
                            text: Translation.tr("played")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                }
            }
            Row { // Three facts as one capsule of joined pieces: an icon disc, the figure bold, what it is small after; the
                // last two weeks tinted, its disc solid with a glow
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 2
                Repeater {
                    id: factPieces
                    // What they don't say is in their tooltips: the median and average game, ProtonDB's tiers
                    model: [
                        { icon: "sports_esports", value: root._thousands(root._stats?.played ?? 0),
                          word: Translation.tr("of %1 played").arg(root._thousands(root._stats?.total ?? 0)),
                          tip: Translation.tr("The middle game you've played has %1, the average %2")
                              .arg(root._formatTime(root._stats?.medianMin ?? 0)).arg(root._formatTime(root._stats?.averageMin ?? 0)) },
                        { icon: "schedule", value: root._formatTime(root._stats?.recentTotalMin ?? 0), word: Translation.tr("in 2 weeks"), lit: true },
                        { icon: "verified", value: (root._stats?.tierGames ?? 0) > 0 ? root._thousands(root._stats.tierGames) : "",
                          word: Translation.tr("on ProtonDB"),
                          tip: (root._stats?.tiers ?? []).map(t => t.count + " " + t.tier).join("  ·  ") }
                    ].filter(f => f.value !== "")
                    Rectangle {
                        id: factChip
                        required property var modelData
                        required property int index
                        readonly property bool isLit: !!modelData.lit
                        readonly property color ink: isLit ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5) : Appearance.colors.colOnLayer0
                        readonly property real leftR: index === 0 ? height / 2 : 5
                        readonly property real rightR: index === factPieces.count - 1 ? height / 2 : 5
                        width: factRow.implicitWidth + 22
                        height: 38 // As the home toolbar's capsules
                        topLeftRadius: leftR; bottomLeftRadius: leftR; topRightRadius: rightR; bottomRightRadius: rightR
                        color: isLit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.05)
                        Row {
                            id: factRow
                            x: 5
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Disc { anchors.verticalCenter: parent.verticalCenter; lit: factChip.isLit; icon: factChip.modelData.icon }
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 5
                                StyledText {
                                    id: factValue
                                    text: factChip.modelData.value
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                                    color: factChip.ink
                                }
                                StyledText {
                                    anchors.baseline: factValue.baseline
                                    text: factChip.modelData.word
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: factChip.isLit ? factChip.ink : Appearance.colors.colSubtextGlass
                                }
                            }
                        }
                        HoverHandler { id: factHover }
                        StyledToolTip { text: factChip.modelData.tip ?? ""; visible: text !== "" && factHover.hovered }
                    }
                }
            }
        }

        // ── The block: the two wells, then storage and captures ──
        Rectangle {
            id: block
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Appearance.rounding.normal
            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.55)
            ColumnLayout {
                anchors { fill: parent; margins: 8 }
                spacing: 8
                visible: root._stats !== null

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !root._showLeftovers // The review takes the page
                    spacing: 8

                    // Recently played: what you've played most lately on its art with its time big, then the latest
                    // as rows: when, and a bar of their time in the last two weeks
                    Item {
                        Layout.preferredWidth: Math.round((block.width - 24) * 0.44) // From the block's: the row's own is the layout's, a loop
                        Layout.fillHeight: true
                        Well { anchors.fill: parent; radius: 24 }
                        // 4 px down, the 4 under it taken off: centred between the well's top and what's under it
                        SectionTitle { id: recentTitle; y: 4; iconName: "history"; title: Translation.tr("Recently played") }
                        RecentHero {
                            id: recentHero
                            anchors { left: parent.left; top: recentTitle.bottom; bottom: parent.bottom; margins: 10; topMargin: 0 }
                            width: Math.round(parent.width * 0.42)
                            topRightRadius: 5; bottomRightRadius: 5 // Joined to its rows
                            row: root._recentHero
                        }
                        StatList {
                            id: recentList
                            anchors { left: recentHero.right; right: parent.right; top: recentHero.top; bottom: parent.bottom; leftMargin: recentHero.visible ? 2 : 10; rightMargin: 10; bottomMargin: 10 }
                            spacing: 2
                            model: root._recentRows
                            readonly property real maxRecent: Math.max(1, ...root._recentRows.map(r => r.recentMin))
                            // Whole rows only: as many as fit at about 38 px, stretched to fill it exactly (none cut off)
                            readonly property int fits: Math.max(1, Math.floor((height + spacing) / (38 + spacing)))
                            readonly property real rowHeight: Math.floor((height - spacing * (fits - 1)) / fits)
                            snapMode: ListView.SnapToItem
                            delegate: RecentRow {
                                required property var modelData
                                required property int index
                                // One stack with the hero: round only on its outer corners
                                buttonRadiusTopLeft: recentHero.visible || index > 0 ? 5 : 18
                                buttonRadiusBottomLeft: recentHero.visible || index < recentList.count - 1 ? 5 : 18
                                buttonRadiusTopRight: index === 0 ? 18 : 5
                                buttonRadiusBottomRight: index === recentList.count - 1 ? 18 : 5
                                latest: index === 0
                                width: recentList.width
                                height: recentList.rowHeight
                                row: modelData
                                fraction: modelData.recentMin / recentList.maxRecent
                            }
                        }
                        Empty { anchors.fill: parent; visible: !root._recentHero; text: Translation.tr("Nothing played yet") }
                    }

                    // Most played: eight in two columns, ranked, a bar each from #1
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Well { anchors.fill: parent; radius: 24 }
                        SectionTitle {
                            id: mostTitle
                            y: 4 // As Recently played's: centred over the rows
                            iconName: "emoji_events"
                            title: Translation.tr("Most played")
                        }
                        GridView {
                            id: mostList
                            anchors { left: parent.left; right: parent.right; top: mostTitle.bottom; bottom: parent.bottom; margins: 10; topMargin: 0 }
                            interactive: false
                            cellWidth: Math.floor(width / 2)
                            cellHeight: Math.floor((height + 2) / 4)
                            // Seven games, then all the others as one: each with its share of all your time (its
                            // bar too), when it was last played beside its name, dimmed when that's over a year ago
                            readonly property var rows: {
                                const top = (root._stats?.mostPlayed ?? []).slice(0, 7);
                                const others = (root._stats?.played ?? 0) - top.length;
                                const rest = (root._stats?.totalMin ?? 0) - top.reduce((t, r) => t + r.minutes, 0);
                                return others > 0 && rest > 0 ? top.concat([{ others: others, minutes: rest }]) : top;
                            }
                            model: rows
                            delegate: GameRow {
                                required property var modelData
                                required property int index
                                readonly property bool others: modelData.others !== undefined
                                readonly property int line: Math.floor(index / 2)
                                width: mostList.cellWidth - 7; height: mostList.cellHeight - 2
                                // Each column one stack: round only at its top and foot
                                buttonRadiusTop: line === 0 ? 18 : 5
                                buttonRadiusBottom: line === Math.floor((mostList.count - 1) / 2) ? 18 : 5
                                game: others ? { name: modelData.others === 1 ? Translation.tr("1 other game") : Translation.tr("%1 other games").arg(root._thousands(modelData.others)), _placeholder: true } : modelData.game
                                rank: others ? 0 : index + 1
                                rankLabel: others ? "…" : ""
                                aside: others || !(modelData.last > 0) ? "" : GameLauncherService.agoText(modelData.last).toLowerCase()
                                dimmed: !others && modelData.last > 0 && Date.now() - modelData.last > 365 * 86400000
                                share: Math.round(modelData.minutes / Math.max(1, root._stats.totalMin) * 100) + "%"
                                trailing: root._formatTime(modelData.minutes)
                                fraction: modelData.minutes / Math.max(1, root._stats.totalMin)
                                barColour: others ? Appearance.colors.colSubtext : Appearance.colors.colPrimary
                            }
                        }
                        Empty { anchors.fill: parent; visible: mostList.count === 0; text: Translation.tr("Nothing played yet") }
                    }
                }

                // Storage and Captures in one slim well: the drive as a slim bar, each game named under its
                // slice with its cover; captures at the right end. Or the review of what uninstalled games left
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: root._showLeftovers
                    Layout.preferredHeight: 106 // The title, the bar and its pieces, no more
                    Well { anchors.fill: parent; radius: 24 }

                    Item { // ── Storage ──
                        id: storage
                        visible: !root._showLeftovers
                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: capturesSep.left; margins: 10; rightMargin: 14 }
                        SectionTitle {
                            id: storageTitle
                            x: 8; y: -10 // Level with the wells' titles above
                            iconName: "hard_drive"
                            title: Translation.tr("Storage")
                            value: (root._stats?.installed ?? 0) === 1 ? Translation.tr("%1 in 1 game").arg(root._formatBytes(root._stats?.diskTotal ?? 0))
                                : Translation.tr("%1 in %2 games").arg(root._formatBytes(root._stats?.diskTotal ?? 0)).arg(root._stats?.installed ?? 0)
                        }
                        Row { // On the title's line: what uninstalled games left
                            anchors { right: parent.right; verticalCenter: storageTitle.verticalCenter }
                            spacing: 6
                            Item { // What uninstalled games left
                                visible: root._leftovers.length > 0
                                width: leftRow.implicitWidth + 22
                                height: 22
                                Rectangle { anchors.fill: parent; radius: height / 2; color: Appearance.ink(leftHover.hovered ? 0.1 : 0.05); border { width: 1; color: Appearance.ink(0.1) } }
                                Row {
                                    id: leftRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "cleaning_services"; iconSize: 14; color: Appearance.colors.colSubtext }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (root._leftovers.length === 1 ? Translation.tr("1 uninstalled game left %1")
                                            : Translation.tr("%1 uninstalled games left %2").arg(root._leftovers.length)).replace(/%[12]/, root._formatBytes(root._leftoverTotal))
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colOnLayer2
                                    }
                                    StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Review"); font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.Medium; color: Appearance.colors.colPrimary }
                                }
                                HoverHandler { id: leftHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: root._showLeftovers = true }
                            }
                        }
                        Row { // The bar: each game a slice (at least wide enough for its label under it), free at the end
                            id: slices
                            anchors { left: parent.left; right: parent.right; top: storageTitle.bottom; topMargin: -4 }
                            height: 60 // The bar, then the pieces under it
                            spacing: 2 // Joined: round only at the bar's two ends
                            readonly property real minSlice: 108
                            readonly property real freeWidth: root._freeBytes >= 0 ? 150 : 0
                            readonly property var downloads: root._downloads.slice(0, 2) // More are in Downloads
                            readonly property real downloadWidth: 150
                            readonly property var widths: {
                                const sl = root._driveSlices;
                                const avail = Math.max(0, width - freeWidth - downloads.length * downloadWidth - spacing * (sl.length + downloads.length));
                                const total = Math.max(1, sl.reduce((t, x) => t + x.size, 0));
                                const small = sl.map(x => avail * x.size / total < minSlice);
                                const bigTotal = Math.max(1, sl.reduce((t, x, i) => small[i] ? t : t + x.size, 0));
                                const left = Math.max(0, avail - small.filter(b => b).length * minSlice);
                                return sl.map((x, i) => small[i] ? minSlice : left * x.size / bigTotal);
                            }
                            Repeater {
                                model: root._driveSlices
                                Item {
                                    id: slice
                                    required property var modelData
                                    required property int index
                                    readonly property string cover: GameLauncherService.localArt(modelData.game, "boxArt")
                                    readonly property bool first: index === 0
                                    readonly property bool last: index === root._driveSlices.length - 1 && slices.downloads.length === 0 && slices.freeWidth === 0
                                    width: slices.widths[index] ?? 0
                                    height: slices.height
                                    Rectangle {
                                        width: parent.width * (root.animationReady ? 1 : 0)
                                        height: 10
                                        topLeftRadius: slice.first ? 5 : 2; bottomLeftRadius: topLeftRadius
                                        topRightRadius: slice.last ? 5 : 2; bottomRightRadius: topRightRadius
                                        color: root._sliceColor(slice.modelData.slice)
                                        Behavior on width { NumberAnimation { duration: Appearance.durations.large; easing.type: Easing.OutCubic } }
                                    }
                                    SlicePiece { // Its cover in a round, its name over its size
                                        first: slice.first; last: slice.last
                                        hovered: sliceHover.hovered && !!slice.modelData.game
                                        ClippingRectangle {
                                            id: sliceCover
                                            visible: slice.cover !== ""
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 28; height: 28; radius: 14
                                            color: Appearance.colors.colLayer2
                                            Image {
                                                anchors.fill: parent
                                                source: slice.cover
                                                fillMode: Image.PreserveAspectCrop
                                                verticalAlignment: Image.AlignTop
                                                asynchronous: true
                                                sourceSize.width: 64
                                            }
                                        }
                                        Disc { visible: !sliceCover.visible; anchors.verticalCenter: parent.verticalCenter; icon: slice.modelData.game ? "sports_esports" : "more_horiz" }
                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.parent.width - 52
                                            StyledText {
                                                width: parent.width
                                                elide: Text.ElideRight
                                                text: slice.modelData.name
                                                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.Medium
                                                color: Appearance.colors.colOnLayer0
                                            }
                                            StyledText {
                                                text: root._formatBytes(slice.modelData.size)
                                                font.pixelSize: Appearance.font.pixelSize.smallest
                                                font.family: Appearance.font.family.numbers
                                                font.variableAxes: Appearance.font.variableAxes.numbersRegular
                                                color: Appearance.colors.colSubtextGlass
                                            }
                                        }
                                    }
                                    HoverHandler { id: sliceHover; cursorShape: slice.modelData.game ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                    TapHandler { enabled: !!slice.modelData.game; onTapped: root.gameSelected(slice.modelData.game) }
                                }
                            }
                            Repeater { // What's downloading: its slice filling as it goes, its piece tinted with a lit disc
                                model: slices.downloads
                                Item {
                                    id: dlSlice
                                    required property var modelData
                                    required property int index
                                    readonly property var item: root._downloadItem(modelData.appid) // Live
                                    readonly property real progress: Math.max(0, Math.min(1, item?.progress ?? 0))
                                    readonly property bool last: index === slices.downloads.length - 1 && slices.freeWidth === 0
                                    width: slices.downloadWidth
                                    height: slices.height
                                    Rectangle {
                                        width: parent.width; height: 10
                                        topLeftRadius: root._driveSlices.length === 0 && dlSlice.index === 0 ? 5 : 2; bottomLeftRadius: topLeftRadius
                                        topRightRadius: dlSlice.last ? 5 : 2; bottomRightRadius: topRightRadius
                                        color: Appearance.ink(0.07)
                                        Rectangle {
                                            width: Math.max(4, parent.width * dlSlice.progress)
                                            height: parent.height
                                            topLeftRadius: parent.topLeftRadius; bottomLeftRadius: parent.bottomLeftRadius
                                            topRightRadius: 2; bottomRightRadius: 2
                                            color: Appearance.colors.colPrimary
                                            Behavior on width { NumberAnimation { duration: Appearance.durations.large; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                    SlicePiece {
                                        first: root._driveSlices.length === 0 && dlSlice.index === 0; last: dlSlice.last
                                        tinted: true
                                        hovered: dlHover.hovered
                                        Disc { anchors.verticalCenter: parent.verticalCenter; lit: true; icon: "download" }
                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.parent.width - 52
                                            StyledText {
                                                width: parent.width
                                                elide: Text.ElideRight
                                                text: dlSlice.modelData.game.name
                                                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.Medium
                                                color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5)
                                            }
                                            StyledText {
                                                width: parent.width
                                                elide: Text.ElideRight
                                                text: [dlSlice.item ? Math.floor(dlSlice.progress * 100) + "%" : "",
                                                       dlSlice.item?.toDownload > 0 ? Translation.tr("%1 left").arg(root._formatBytes(dlSlice.item.toDownload * (1 - dlSlice.progress))) : ""].filter(t => t).join(" · ")
                                                font.pixelSize: Appearance.font.pixelSize.smallest
                                                font.family: Appearance.font.family.numbers
                                                font.variableAxes: Appearance.font.variableAxes.numbersRegular
                                                color: Appearance.colors.colSubtextGlass
                                            }
                                        }
                                    }
                                    HoverHandler { id: dlHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: root.gameSelected(dlSlice.modelData.game) }
                                    StyledToolTip { text: dlSlice.item ? root._downloadText(dlSlice.item) : ""; visible: dlHover.hovered && text !== "" }
                                }
                            }
                            Item { // Free: the bar's plain end, its piece with the figure bold
                                visible: slices.freeWidth > 0
                                width: slices.freeWidth
                                height: slices.height
                                Rectangle { width: parent.width; height: 10; topLeftRadius: 2; bottomLeftRadius: 2; topRightRadius: 5; bottomRightRadius: 5; color: Appearance.ink(0.05) }
                                SlicePiece {
                                    first: root._driveSlices.length === 0 && slices.downloads.length === 0; last: true
                                    leftPadding: 12
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        Row {
                                            spacing: 4
                                            StyledText {
                                                id: freeFigure
                                                text: root._formatBytes(root._freeBytes)
                                                font.pixelSize: Appearance.font.pixelSize.small
                                                font.family: Appearance.font.family.numbers
                                                font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                                                color: Appearance.colors.colOnLayer0
                                            }
                                            StyledText {
                                                anchors.baseline: freeFigure.baseline
                                                text: Translation.tr("free")
                                                font.pixelSize: Appearance.font.pixelSize.smallest
                                                color: Appearance.colors.colSubtextGlass
                                            }
                                        }
                                        StyledText {
                                            visible: root._driveBytes > 0
                                            text: Translation.tr("of %1").arg(root._formatBytes(root._driveBytes))
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            font.family: Appearance.font.family.numbers
                                            font.variableAxes: Appearance.font.variableAxes.numbersRegular
                                            color: Appearance.colors.colSubtextGlass
                                        }
                                    }
                                }
                            }
                        }
                        Empty { anchors.fill: parent; visible: (root._stats?.biggest?.length ?? 0) === 0; text: Translation.tr("No install sizes found") }
                    }

                    Rectangle { // Between Storage and Captures
                        id: capturesSep
                        visible: !root._showLeftovers
                        anchors { right: captures.left; rightMargin: 14; top: parent.top; bottom: parent.bottom; topMargin: 14; bottomMargin: 14 }
                        width: 1
                        color: Appearance.ink(0.08)
                    }

                    Item { // ── Captures: the newest as many as fit, the folders on the title's line ──
                        id: captures
                        readonly property var latest: root._captures?.latest ?? []
                        visible: !root._showLeftovers
                        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 10 }
                        width: Math.round(parent.width * 0.27)
                        SectionTitle {
                            id: capturesTitle
                            x: 8; y: -10
                            iconName: "perm_media"
                            title: Translation.tr("Captures")
                            value: root._captures ? [
                                root._captures.shots === 1 ? Translation.tr("1 shot") : Translation.tr("%1 shots").arg(root._captures.shots),
                                root._captures.clips === 1 ? Translation.tr("1 clip") : Translation.tr("%1 clips").arg(root._captures.clips)
                            ].join("  ·  ") : ""
                        }
                        Row {
                            id: capturesRow
                            anchors { left: parent.left; right: folders.left; rightMargin: folders.visible ? 2 : 0; top: capturesTitle.bottom; bottom: parent.bottom; topMargin: -6 }
                            spacing: 2 // Joined: round only at the row's ends (the folders joined on after it)
                            clip: true
                            // As many as fit at 16:9, widened a little to fill the row exactly
                            readonly property int fits: Math.max(1, Math.floor((width + spacing) / (height * 16 / 9 + spacing)))
                            readonly property real thumbW: Math.floor((width - spacing * (fits - 1)) / fits)
                            Repeater {
                                model: captures.latest.slice(0, capturesRow.fits)
                                CaptureThumb {
                                    required property var modelData
                                    required property int index
                                    readonly property real leftR: index === 0 ? Appearance.rounding.small : 4
                                    readonly property real rightR: !folders.visible && index === Math.min(captures.latest.length, capturesRow.fits) - 1 ? Appearance.rounding.small : 4
                                    topLeftRadius: leftR; bottomLeftRadius: leftR; topRightRadius: rightR; bottomRightRadius: rightR
                                    width: capturesRow.thumbW
                                    height: capturesRow.height
                                    capture: modelData
                                }
                            }
                        }
                        Column { // The folders (each opens in the file manager), joined on at the row's end
                            id: folders
                            visible: folderPieces.count > 0
                            anchors { right: parent.right; top: capturesRow.top }
                            width: visible ? 84 : 0
                            spacing: 2
                            Repeater {
                                id: folderPieces
                                model: [
                                    { icon: "photo_library", text: Translation.tr("Shots"), dir: root._captures?.shotsDir ?? "" },
                                    { icon: "video_library", text: Translation.tr("Clips"), dir: root._captures?.clipsDir ?? "" }
                                ].filter(f => f.dir !== "")
                                RippleButton {
                                    required property var modelData
                                    required property int index
                                    readonly property real outer: Appearance.rounding.small
                                    implicitWidth: folders.width
                                    implicitHeight: Math.floor((capturesRow.height - 2 * (folderPieces.count - 1)) / folderPieces.count)
                                    padding: 0; horizontalPadding: 0
                                    buttonRadius: 4
                                    buttonRadiusTopRight: index === 0 ? outer : 4
                                    buttonRadiusBottomRight: index === folderPieces.count - 1 ? outer : 4
                                    colBackground: Appearance.ink(0.05)
                                    colBackgroundHover: Appearance.ink(0.09)
                                    colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.85)
                                    onClicked: Qt.openUrlExternally("file://" + modelData.dir)
                                    contentItem: Row {
                                        x: 6
                                        spacing: 6
                                        Disc { anchors.verticalCenter: parent.verticalCenter; size: 22; icon: modelData.icon }
                                        StyledText { anchors.verticalCenter: parent.verticalCenter; text: modelData.text; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer0 }
                                    }
                                    StyledToolTip { text: Translation.tr("Open the folder") }
                                }
                            }
                        }
                        Empty { anchors.fill: parent; anchors.topMargin: 20; visible: root._captures !== null && captures.latest.length === 0; text: Translation.tr("No screenshots or clips yet") }
                    }

                    // ── Review: back, a note, delete all; then one row per game with a delete (click twice) ──
                    ColumnLayout {
                        visible: root._showLeftovers
                        anchors { fill: parent; margins: 10 }
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            RippleButton {
                                implicitWidth: 30; implicitHeight: 30
                                buttonRadius: height / 2
                                colBackground: "transparent"
                                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.92)
                                onClicked: root._showLeftovers = false
                                contentItem: MaterialSymbol { anchors.centerIn: parent; text: "arrow_back"; iconSize: 16; color: Appearance.colors.colOnLayer3 }
                                StyledToolTip { text: Translation.tr("Back to storage") }
                            }
                            StyledText {
                                text: Translation.tr("Left behind")
                                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                                text: Translation.tr("· saves not in Steam Cloud go too")
                            }
                            DeleteButton {
                                label: armed ? Translation.tr("Delete all?") : Translation.tr("Delete all")
                                onConfirmed: root._removeLeftovers(root._leftovers.map(e => e.appid))
                            }
                        }
                        StatList {
                            model: root._leftovers
                            delegate: RowLayout {
                                required property var modelData
                                width: ListView.view.width
                                spacing: 4
                                GameRow {
                                    game: root._leftoverGame(modelData)
                                    subtitle: Translation.tr("Last used %1").arg(GameLauncherService.agoText(modelData.modified * 1000).toLowerCase())
                                    trailing: root._formatBytes(modelData.size)
                                }
                                DeleteButton { onConfirmed: root._removeLeftovers([modelData.appid]) }
                            }
                        }
                    }
                }
            }
        }
    }
    Rectangle { // The block's fine edge light, round it and along its top
        x: page.x + block.x; y: page.y + block.y
        width: block.width; height: block.height
        radius: Appearance.rounding.normal
        color: "transparent"
        opacity: page.opacity
        border { width: 1; color: Appearance.ink(0.16) }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 40; rightMargin: 40 }
            strength: 0.3
        }
    }

    // ─── Components ───────────────────────────────────────────
    // The piece under a storage slice, as wide as it: joined to its neighbours (round only at the row's two ends),
    // tinted for a download. Its children go in a row, centred down it
    component SlicePiece: Rectangle {
        id: piece
        property bool first: false
        property bool last: false
        property bool tinted: false
        property bool hovered: false
        property real leftPadding: 8
        default property alias content: pieceRow.data
        y: 14
        width: parent.width; height: 46
        topLeftRadius: first ? 14 : 5; bottomLeftRadius: topLeftRadius
        topRightRadius: last ? 14 : 5; bottomRightRadius: topRightRadius
        color: tinted ? ColorUtils.transparentize(Appearance.colors.colPrimary, hovered ? 0.72 : 0.8) : Appearance.ink(hovered ? 0.09 : 0.05)
        clip: true
        Row {
            id: pieceRow
            x: piece.leftPadding
            height: parent.height
            spacing: 8
        }
    }
    // A round: an icon or a figure in it. Lit: solid in the accent with a glow round it, else a quiet ink
    component Disc: Item {
        id: disc
        property real size: 28
        property bool lit: false
        property string icon: ""
        property string label: ""
        implicitWidth: size; implicitHeight: size
        width: size; height: size
        Rectangle { anchors.centerIn: parent; width: disc.size + 8; height: width; radius: width / 2; visible: disc.lit; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82) }
        Rectangle { anchors.fill: parent; radius: width / 2; color: disc.lit ? Appearance.colors.colPrimary : Appearance.ink(0.09) }
        MaterialSymbol { anchors.centerIn: parent; visible: disc.icon !== ""; text: disc.icon; iconSize: Math.round(disc.size * 0.3) * 2; fill: 1
            color: disc.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext }
        StyledText { anchors.centerIn: parent; visible: disc.label !== ""; text: disc.label
            font.pixelSize: Math.round(disc.size * 0.48)
            font.family: Appearance.font.family.numbers; font.variableAxes: Appearance.font.variableAxes.numbersBold
            color: disc.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2 }
    }
    // A well things sit in (as the game page's): darker than the block, a fine rim
    component Well: Rectangle {
        radius: Appearance.rounding.normal
        color: root._wellColor
        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }
    }
    // A well's name: its icon and name in the accent, its number after, in its top left
    component SectionTitle: Row {
        property string iconName
        property string title
        property string value: ""
        x: 18
        height: 34
        spacing: 7
        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: parent.iconName; iconSize: 16; fill: 1; color: Appearance.colors.colPrimary }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: parent.title
            font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
            color: Appearance.colors.colPrimary
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: parent.value !== ""
            text: "·  " + parent.value
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.family: Appearance.font.family.numbers
            font.variableAxes: Appearance.font.variableAxes.numbersRegular
            color: Appearance.colors.colSubtext
        }
    }

    // Recently played's hero: the game on its art, its name, then the one number that matters big (its time in the
    // last two weeks, else when) and what that means. Opens the game
    component RecentHero: ArtBanner {
        id: rh
        property var row: null
        readonly property bool lately: (root._stats?.lately ?? null) !== null && row === root._stats.lately
        visible: row !== null
        game: row?.game ?? null
        showCover: false
        radius: 18
        shadeStart: 0.85; shadeMid: 0.55; shadeEnd: 0.25
        TapHandler { enabled: !!rh.game; onTapped: root.gameSelected(rh.game) }
        HoverHandler { cursorShape: rh.game ? Qt.PointingHandCursor : Qt.ArrowCursor }
        Column {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            spacing: 0
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: rh.game?.name ?? ""
                font.pixelSize: Appearance.font.pixelSize.large; font.weight: Font.DemiBold
                color: Appearance.colors.colOnArt
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: !rh.row ? "" : rh.lately ? root._formatTime(rh.row.recentMin) : GameLauncherService.agoText(rh.row.last)
                font.pixelSize: 38
                font.family: Appearance.font.family.numbers
                font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                color: Appearance.colors.colOnArt
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: !rh.row ? "" : rh.lately ? Translation.tr("%1% of your last two weeks").arg(Math.round(rh.row.recentMin / Math.max(1, root._stats.recentTotalMin) * 100))
                    : rh.row.sessionMin > 0 ? Translation.tr("%1 last time").arg(root._formatTime(rh.row.sessionMin)) : Translation.tr("Played last")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.25)
            }
        }
        Rectangle { // Its rim
            anchors.fill: parent
            topLeftRadius: rh.topLeftRadius; bottomLeftRadius: rh.bottomLeftRadius
            topRightRadius: rh.topRightRadius; bottomRightRadius: rh.bottomRightRadius
            color: "transparent"
            border { width: 1; color: ColorUtils.transparentize("white", 0.88) }
        }
    }

    // A recently played game as a row: its cover, its name, when (lit this week), a bar of its time in the last two
    // weeks and that time. Opens the game
    component RecentRow: RippleButton {
        id: rr
        property var row
        property real fraction: 0
        property bool latest: false // The one played last: tinted
        readonly property bool fresh: Date.now() - (row?.last ?? 0) < 7 * 86400000
        implicitHeight: 38
        padding: 0; horizontalPadding: 0
        buttonRadius: 5
        colBackground: latest ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.05)
        colBackgroundHover: latest ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.09)
        colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.85)
        onClicked: if (rr.row?.game) root.gameSelected(rr.row.game)
        contentItem: Item {
            ClippingRectangle {
                id: rrCover
                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                width: 20; height: 30
                radius: 4
                color: Appearance.colors.colLayer4
                Image {
                    anchors.fill: parent
                    source: GameLauncherService.localArt(rr.row?.game, "boxArt")
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(48, 72)
                }
            }
            StyledText {
                anchors { left: rrCover.right; leftMargin: 10; right: rrWhen.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                elide: Text.ElideRight
                text: rr.row?.game?.name ?? ""
                font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.Medium
                color: rr.latest ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5) : Appearance.colors.colOnLayer2
            }
            StyledText {
                id: rrWhen
                anchors { right: rrBar.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                width: 92
                elide: Text.ElideRight
                text: GameLauncherService.agoText(rr.row?.last ?? 0)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: rr.fresh ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
            Rectangle {
                id: rrBar
                anchors { right: rrTime.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                width: 64; height: 4; radius: 2
                visible: (rr.row?.recentMin ?? 0) > 0 // None in the two weeks: no empty track
                color: Appearance.ink(0.08)
                Rectangle {
                    visible: rr.fraction > 0
                    width: parent.width * Math.max(0.04, Math.min(1, rr.fraction)) * (root.animationReady ? 1 : 0)
                    height: parent.height; radius: 2
                    color: Appearance.colors.colPrimary
                    Behavior on width { NumberAnimation { duration: Appearance.durations.large; easing.type: Easing.OutCubic } }
                }
            }
            StyledText {
                id: rrTime
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                width: 52
                horizontalAlignment: Text.AlignRight
                // None in the two weeks (played just before them): its time in all, quiet, not a dash that reads as missing
                readonly property bool recent: (rr.row?.recentMin ?? 0) > 0
                text: recent ? root._formatTime(rr.row.recentMin) : (rr.row?.minutes ?? 0) > 0 ? root._formatTime(rr.row.minutes) : ""
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                font.variableAxes: Appearance.font.variableAxes.numbersRegular
                color: recent ? Appearance.colors.colOnLayer2 : Appearance.colors.colSubtext
            }
        }
        StyledToolTip { text: (rr.row?.recentMin ?? 0) > 0 ? Translation.tr("%1 in the last two weeks").arg(root._formatTime(rr.row.recentMin)) : (rr.row?.minutes ?? 0) > 0 ? Translation.tr("%1 in all, none in the last two weeks").arg(root._formatTime(rr.row.minutes)) : Translation.tr("Not played in the last two weeks") }
    }

    // One of the newest captures: its picture, its game's cover in a little round, a clip's length; opens its game's
    // Captures on it
    component CaptureThumb: ClippingRectangle {
        id: thumb
        property var capture
        readonly property var game: capture?.kind ? root._captureGame(capture) : null
        readonly property bool lit: thumbHover.hovered && !!thumb.game
        radius: Appearance.rounding.small
        color: Appearance.colors.colLayer4
        Image {
            anchors.fill: parent
            readonly property string file: thumb.capture?.image ?? ""
            source: file ? "file://" + file : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 320 // Fixed: the section's height eases as the page opens (a changing one flickers)
            scale: thumb.lit ? 1.03 : 1
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
        ClippingRectangle { // Its game's cover, in a little round
            id: thumbGame
            readonly property string art: GameLauncherService.localArt(thumb.game, "boxArt")
            visible: art !== ""
            anchors { left: parent.left; top: parent.top; margins: 6 }
            width: 22; height: 22; radius: 11
            color: ColorUtils.transparentize("black", 0.5)
            border { width: 1; color: ColorUtils.transparentize("white", 0.8) }
            Image {
                anchors.fill: parent
                source: thumbGame.art // (parent here is the clip's content item)
                fillMode: Image.PreserveAspectCrop
                verticalAlignment: Image.AlignTop
                asynchronous: true
                sourceSize.width: 64
            }
        }
        Rectangle { // A clip: play and its length
            visible: thumb.capture?.kind === "clip"
            anchors { right: parent.right; bottom: parent.bottom; margins: 6 }
            width: clipLen.implicitWidth + 12; height: 18
            radius: height / 2
            color: ColorUtils.transparentize("black", 0.45)
            Row {
                id: clipLen
                anchors.centerIn: parent
                spacing: 2
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "play_arrow"; iconSize: 12; fill: 1; color: "white" }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property int secs: Math.round(thumb.capture?.duration ?? 0)
                    visible: secs > 0
                    text: Math.floor(secs / 60) + ":" + String(secs % 60).padStart(2, "0")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.family: Appearance.font.family.numbers
                    font.variableAxes: Appearance.font.variableAxes.numbersRegular
                    color: "white"
                }
            }
        }
        Rectangle { // Hover edge (the clip's own corners: its parent here is its content item)
            anchors.fill: parent
            topLeftRadius: thumb.topLeftRadius; topRightRadius: thumb.topRightRadius
            bottomLeftRadius: thumb.bottomLeftRadius; bottomRightRadius: thumb.bottomRightRadius
            color: "transparent"
            border.width: thumb.lit ? 2 : 1
            border.color: thumb.lit ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.9)
        }
        HoverHandler { id: thumbHover; cursorShape: thumb.game ? Qt.PointingHandCursor : Qt.ArrowCursor }
        TapHandler { enabled: !!thumb.game; onTapped: root.capturesSelected(thumb.game, thumb.capture.kind === "clip" ? "clips" : "shots") }
        StyledToolTip { text: thumb.game?.name ?? ""; visible: thumbHover.hovered && text !== "" }
    }

    // A list: fills what it's given, scrolls inside it
    component StatList: StyledListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 2
        animateAppearance: false // Rows would pop in again whenever a list changes
    }

    // A game: box art, name (+ subtitle or a bar), value on the right. Opens its details. In a card's well: straight
    // on it, a soft card when pointed at (as the game page's rows)
    component GameRow: GlassRow {
        id: row
        property var game
        property int rank: 0
        property string subtitle
        property string trailing
        property real fraction: -1 // < 0: no bar
        property string aside: "" // Small, after the name (Most played: when it was last played)
        property string share: "" // Small, before the trailing value (Most played: its share of all your time)
        property string rankLabel: "" // In the rank's place instead of a number (the "others" row)
        property bool dimmed: false // Not played in a long while
        property color barColour: Appearance.colors.colPrimary
        Layout.fillWidth: true
        implicitHeight: 44
        opacity: dimmed ? Appearance.fadePast : 1
        horizontalPadding: 0
        buttonRadius: 16
        colBackground: Appearance.ink(0.05)
        colBackgroundHover: Appearance.ink(0.09)
        onClicked: if (row.game && !row.game._placeholder) root.gameSelected(row.game)
        contentItem: RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 12 }
            spacing: 10
            Disc { // The rank: the top one solid with a glow
                visible: row.rank > 0 || row.rankLabel !== ""
                size: 26
                lit: row.rank === 1
                label: row.rankLabel !== "" ? row.rankLabel : String(row.rank)
            }
            Item {
                implicitWidth: 26; implicitHeight: 34
                Rectangle {
                    anchors.fill: parent
                    radius: Appearance.rounding.chip
                    color: Appearance.colors.colLayer4
                    visible: thumb.status !== Image.Ready
                    MaterialSymbol { anchors.centerIn: parent; text: "sports_esports"; iconSize: 14; color: Appearance.colors.colSubtext }
                }
                ClippingRectangle { // Rounded without an offscreen layer per row
                    anchors.fill: parent
                    radius: Appearance.rounding.chip
                    color: thumb.box ? "transparent" : Appearance.colors.colLayer4
                    visible: thumb.status === Image.Ready
                    Image {
                        id: thumb
                        anchors.fill: parent
                        // Your own cover if you set one (as the grid), else the game's, else its logo or icon (fitted)
                        readonly property string box: GameLauncherService.localArt(row.game, "boxArt")
                        readonly property string art: box || GameLauncherService.logoArt(row.game)
                        source: art ? "file://" + art : ""
                        fillMode: box ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                        asynchronous: true
                        sourceSize: Qt.size(56, 76)
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Item { // The name, then the aside after it (the name gives way only when the line is short of room)
                    Layout.fillWidth: true
                    implicitHeight: rowName.implicitHeight
                    StyledText {
                        id: rowName
                        width: Math.min(implicitWidth, parent.width - (rowAside.visible ? rowAside.implicitWidth + 8 : 0))
                        elide: Text.ElideRight
                        text: row.game?.name ?? ""
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        id: rowAside
                        visible: row.aside !== ""
                        anchors { left: rowName.right; leftMargin: 8; baseline: rowName.baseline }
                        text: row.aside
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtext
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    visible: row.subtitle !== ""
                    text: row.subtitle
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
                Rectangle { // Bar, relative to the top entry
                    visible: row.fraction >= 0
                    Layout.fillWidth: true
                    implicitHeight: 4
                    radius: 2
                    color: Appearance.ink(0.08)
                    Rectangle { // Lit: from the faint to the full colour
                        width: parent.width * Math.max(0.03, Math.min(1, row.fraction)) * (root.animationReady ? 1 : 0)
                        height: parent.height
                        radius: 2
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: ColorUtils.transparentize(row.barColour, 0.5) }
                            GradientStop { position: 1; color: row.barColour }
                        }
                        Behavior on width { NumberAnimation { duration: Appearance.durations.large; easing.type: Easing.OutCubic } }
                    }
                }
            }
            StyledText {
                visible: row.share !== ""
                text: row.share
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.family: Appearance.font.family.numbers
                font.variableAxes: Appearance.font.variableAxes.numbersRegular
                color: Appearance.colors.colSubtext
            }
            StyledText {
                visible: row.trailing !== ""
                text: row.trailing
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                color: Appearance.colors.colOnLayer2
            }
        }
    }

    // Delete, in two clicks: the first arms it (solid red) for a few seconds, the second confirms
    component DeleteButton: RippleButton {
        id: del
        property bool armed: false
        property string label: "" // Text instead of the icon (text is the button's own, final)
        signal confirmed()
        implicitHeight: 28
        implicitWidth: label !== "" ? delLabel.implicitWidth + 20 : 28
        buttonRadius: Appearance.rounding.chip
        colBackground: armed ? Appearance.colors.colError : "transparent"
        colBackgroundHover: armed ? Appearance.colors.colError : ColorUtils.transparentize(Appearance.colors.colError, 0.88)
        colRipple: ColorUtils.transparentize(Appearance.colors.colError, 0.7)
        onClicked: {
            if (!armed) { armed = true; disarm.restart(); return; }
            armed = false;
            confirmed();
        }
        Timer { id: disarm; interval: 4000; onTriggered: del.armed = false }
        contentItem: Item {
            MaterialSymbol {
                visible: del.label === ""
                anchors.centerIn: parent
                text: del.armed ? "check" : "delete"; iconSize: 16
                color: del.armed ? Appearance.m3colors.m3onError : Appearance.colors.colError
            }
            StyledText {
                id: delLabel
                visible: del.label !== ""
                anchors.centerIn: parent
                text: del.label
                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.Medium
                color: del.armed ? Appearance.m3colors.m3onError : Appearance.colors.colError
            }
        }
        StyledToolTip { text: del.armed ? Translation.tr("Click again to delete") : Translation.tr("Delete") }
    }

    component Empty: StyledText { // Fills the space its hidden list leaves
        Layout.fillWidth: true
        Layout.fillHeight: true
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
}
