import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Library statistics. A header: back, the hours you've played, the rest as chips (games played, the average, the
// installs; the last two weeks lit in the accent, the library's ProtonDB in gold). Under it, Recently played on the
// left: what you've played most lately on its art, then the latest as covers with when on them. On the right, one
// well: Most played (ranked rows with lit bars), Storage (the games as a split bar, free space in a chip, what's
// downloading, what uninstalled games left) and Captures (the newest across the width, the folders at the end).
// Every game opens its details.
Item {
    id: root
    signal backPressed()
    signal gameSelected(var game)
    signal capturesSelected(var game, string page) // A capture's game, on its Captures (page: shots or clips)
    property bool animationReady: false
    // Built ahead by the launcher (hidden): the scripts read again each time it's shown, so it's never stale, and
    // a result the same as last time changes nothing
    property bool shown: true
    // How much taller the page is still getting as the drawer eases open: covers are laid out for where it ends,
    // so they don't resize (and change how many fit) every frame on the way
    property real growBy: 0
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
        const heroId = _recentHero?.game.id;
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
    function _sliceColor(i) {
        const c = Appearance.colors, p = c.colPrimary, t = Appearance.m3colors.m3tertiary;
        return [p, ColorUtils.mix(p, t, 0.5), t, ColorUtils.mix(p, Appearance.m3colors.m3secondaryContainer, 0.45), c.colSubtext][Math.min(i, 4)];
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
        let totalMin = 0, installed = 0, played = 0, diskTotal = 0, backlog = 0, tierGames = 0, recentTotalMin = 0;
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
            if (isInstalled) { installed++; diskTotal += size; if (minutes === 0) backlog++; }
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
            totalMin, total: games.length, installed, played, backlog, diskTotal, tierGames, recentTotalMin,
            averageMin: played > 0 ? totalMin / played : 0,
            // The middle of the games played: the average is pulled far up by one or two played for thousands of
            // hours (and down by the many tried for minutes), so it said little about a typical game
            medianMin: root._median(playedMinutes),
            mostPlayed, maxMinutes: mostPlayed.length ? mostPlayed[0].minutes : 1,
            // The banner's game: the most played lately, else the most played of all
            lately: _top(rows.filter(r => r.recentMin > 0), "recentMin", 1)[0] ?? null,
            recent, biggest,
            // Best to worst, the order _tierColors lists them in
            tiers: Object.keys(root._tierColors).filter(k => tiers[k]).map(k => ({ tier: k, count: tiers[k] }))
        };
    }

    // ─── Layout ───────────────────────────────────────────────
    // One object, as the home's toolbar and well: the header strip joined over a block holding Recently played on the
    // left and the sections' well on the right. The fine edge light runs round the whole of it
    readonly property color _wellColor: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
    ColumnLayout {
        id: page
        anchors { fill: parent; margins: 16 }
        spacing: 3 // The header joined to the block
        opacity: root.animationReady ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

        // ── Header: back, the hours, the rest as one line with dots ──
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 52
            topLeftRadius: Appearance.rounding.normal; topRightRadius: Appearance.rounding.normal
            bottomLeftRadius: Appearance.rounding.joined; bottomRightRadius: Appearance.rounding.joined
            color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.3)
            RippleButton {
                id: backButton
                anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                implicitWidth: 36; implicitHeight: 36; padding: 0
                buttonRadius: height / 2
                colBackground: Appearance.ink(0.05)
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.92)
                colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.85)
                contentItem: Item { MaterialSymbol { anchors.centerIn: parent; text: "arrow_back"; iconSize: 20; color: Appearance.colors.colOnLayer0 } }
                onClicked: root.backPressed()
                StyledToolTip { text: Translation.tr("Back") }
            }
            Row {
                anchors { left: backButton.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 8
                StyledText {
                    id: hoursText
                    text: root._formatTime(root._stats?.totalMin ?? 0)
                    font.pixelSize: Appearance.font.pixelSize.huge; font.weight: Font.Medium
                    font.family: Appearance.font.family.numbers
                    font.variableAxes: ({}) // Not Roboto Flex's tuning (its light wght would win over font.weight)
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    anchors.baseline: hoursText.baseline
                    text: Translation.tr("played")
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Row { // The rest as chips (K2): an icon, the figure bold, what it is small after; the last two weeks lit
                // in the accent, ProtonDB in gold
                id: facts
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 6
                Repeater {
                    // Each with what it doesn't say in its tooltip: the average, the installs never played, ProtonDB's tiers
                    model: [
                        { icon: "sports_esports", value: root._thousands(root._stats?.played ?? 0),
                          word: Translation.tr("of %1 played").arg(root._thousands(root._stats?.total ?? 0)) },
                        { icon: "timelapse", value: root._formatTime(root._stats?.medianMin ?? 0), word: Translation.tr("median game"),
                          tip: Translation.tr("Half the games you've played have more, half less. The average is %1")
                              .arg(root._formatTime(root._stats?.averageMin ?? 0)) },
                        { icon: "hard_drive", value: String(root._stats?.installed ?? 0),
                          word: Translation.tr("installed · %1").arg(root._formatBytes(root._stats?.diskTotal ?? 0)),
                          tip: (root._stats?.backlog ?? 0) === 1 ? Translation.tr("1 of them never played")
                              : (root._stats?.backlog ?? 0) > 1 ? Translation.tr("%1 of them never played").arg(root._stats.backlog) : "" },
                        { icon: "schedule", value: root._formatTime(root._stats?.recentTotalMin ?? 0), word: Translation.tr("in 2 weeks"),
                          lit: Appearance.colors.colPrimary },
                        { icon: "verified", value: (root._stats?.tierGames ?? 0) > 0 ? root._thousands(root._stats.tierGames) : "",
                          word: Translation.tr("on ProtonDB"), lit: Appearance.readable("#f2c14e"),
                          tip: (root._stats?.tiers ?? []).map(t => t.count + " " + t.tier).join("  ·  ") }
                    ].filter(f => f.value !== "")
                    Item {
                        id: factChip
                        required property var modelData
                        required property int index
                        readonly property bool isLit: !!modelData.lit
                        readonly property color ink: isLit ? ColorUtils.mix(modelData.lit, Appearance.colors.colInk, 0.5) : Appearance.colors.colOnLayer0
                        width: factRow.implicitWidth + 22
                        height: 28
                        LitCapsule { visible: factChip.isLit; anchors.fill: parent; colour: factChip.modelData.lit ?? Appearance.colors.colPrimary; strength: 1.4 }
                        Rectangle {
                            visible: !factChip.isLit
                            anchors.fill: parent
                            radius: height / 2
                            color: Appearance.ink(0.05)
                            border { width: 1; color: Appearance.ink(0.1) }
                        }
                        Row {
                            id: factRow
                            anchors.centerIn: parent
                            spacing: 5
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: factChip.modelData.icon
                                iconSize: 15; fill: 1
                                color: factChip.isLit ? factChip.modelData.lit : Appearance.colors.colSubtextGlass
                            }
                            StyledText {
                                id: factValue
                                anchors.verticalCenter: parent.verticalCenter
                                text: factChip.modelData.value
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: ({})
                                font.weight: Font.DemiBold
                                color: factChip.ink
                            }
                            StyledText {
                                anchors.baseline: factValue.baseline
                                text: factChip.modelData.word
                                font.pixelSize: Appearance.font.pixelSize.smallie - 1
                                color: factChip.isLit ? factChip.ink : Appearance.colors.colSubtextGlass
                            }
                        }
                        HoverHandler { id: factHover }
                        StyledToolTip { text: factChip.modelData.tip ?? ""; visible: text !== "" && factHover.hovered }
                    }
                }
            }
        }

        // ── The block: the hero, then the column ──
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            topLeftRadius: Appearance.rounding.joined; topRightRadius: Appearance.rounding.joined
            bottomLeftRadius: Appearance.rounding.normal; bottomRightRadius: Appearance.rounding.normal
            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.55)
            RowLayout {
                anchors { fill: parent; margins: 8 }
                spacing: 8
                visible: root._stats !== null

                // Recently played: what you've played most lately big on its art, the rest of the latest as covers
                ColumnLayout {
                    id: hero
                    Layout.preferredWidth: parent.width * 0.42
                    Layout.maximumWidth: parent.width * 0.42
                    Layout.fillHeight: true
                    spacing: 3
                    Headline {
                        readonly property var row: root._recentHero
                        readonly property bool lately: (root._stats?.lately ?? null) !== null
                        // From the row's height (its anchors'), not the column's: that's the layout's own, a loop
                        Layout.preferredHeight: Math.round(hero.parent.height * 0.46)
                        solo: recentList.count === 0
                        topLeftRadius: Appearance.rounding.normal; topRightRadius: Appearance.rounding.normal
                        game: row?.game ?? null
                        name: row?.game?.name ?? ""
                        line: !row ? "" : lately ? Translation.tr("%1 of your last 2 weeks").arg(root._formatTime(row.recentMin))
                            : GameLauncherService.agoText(row.last) + (row.sessionMin > 0 ? "  ·  " + root._formatTime(row.sessionMin) : "")
                        share: lately ? row.recentMin / Math.max(1, root._stats.recentTotalMin) : -1
                        chip: share >= 0 ? Translation.tr("%1% of your 2 weeks").arg(Math.round(share * 100)) : ""
                        CardTitle { iconName: "history"; title: Translation.tr("Recently played") }
                    }
                    Well {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: recentList.count > 0
                        topLeftRadius: Appearance.rounding.joined; topRightRadius: Appearance.rounding.joined
                        StatList {
                            id: recentList
                            anchors { fill: parent; margins: 10 }
                            orientation: ListView.Horizontal
                            spacing: 8
                            snapMode: ListView.SnapToItem // Scrolled a cover at a time: none left cut off
                            // As many whole covers as fit at about 2:3, widened a little to fill the well exactly. At the
                            // height it ends at (the list clips them until it gets there)
                            readonly property real restingHeight: height + root.growBy
                            readonly property int fits: Math.max(1, Math.floor((width + spacing) / (restingHeight * 2 / 3 + spacing)))
                            readonly property real posterWidth: Math.floor((width - spacing * (fits - 1)) / fits)
                            // Resized while the page opens, it could end up a cover past its start
                            onPosterWidthChanged: Qt.callLater(positionViewAtBeginning)
                            onCountChanged: Qt.callLater(positionViewAtBeginning)
                            model: root._recentRows
                            delegate: PosterTile {
                                required property var modelData
                                width: recentList.posterWidth
                                height: recentList.restingHeight
                                game: modelData.game
                                when: GameLauncherService.agoText(modelData.last)
                                fresh: Date.now() - modelData.last < 7 * 86400000 // This week: lit
                                // Its tooltip: the name, and the time in the last two weeks (else the last session)
                                detail: modelData.recentMin > 0 ? Translation.tr("%1 in 2 weeks").arg(root._formatTime(modelData.recentMin))
                                    : modelData.sessionMin > 0 ? Translation.tr("%1 last time").arg(root._formatTime(modelData.sessionMin)) : ""
                            }
                        }
                    }
                    Empty { visible: recentList.count === 0 && !root._recentHero; text: Translation.tr("Nothing played yet") }
                }

                Item { // Most played, Storage and Captures: sections in one well
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Well { anchors.fill: parent; radius: 24 }
                    ColumnLayout {
                        anchors { fill: parent; margins: 10; topMargin: 8 }
                        spacing: 6

                        SideCard { // Every game you've played, most first
                            // Two rows of them (GameGrid: rows of at least 42), Captures take what's left
                            Layout.fillHeight: false
                            Layout.preferredHeight: 28 + 2 * 49
                            iconName: "emoji_events"
                            title: Translation.tr("Most played")
                            value: root._stats?.mostPlayed?.[0] ? root._formatTime(root._stats.mostPlayed[0].minutes) : ""
                            GameGrid {
                                id: mostList
                                anchors { fill: parent; margins: 4 }
                                model: root._stats?.mostPlayed ?? []
                                delegate: GameRow {
                                    required property var modelData
                                    required property int index
                                    width: mostList.cellWidth - 4; height: mostList.cellHeight
                                    game: modelData.game
                                    rank: index + 1
                                    trailing: root._formatTime(modelData.minutes)
                                    fraction: modelData.minutes / root._stats.maxMinutes
                                }
                            }
                            Empty { anchors.fill: parent; visible: mostList.count === 0; text: Translation.tr("Nothing played yet") }
                        }

                        SideCard { // The games as a bar sliced by game, free space in a chip, what's downloading and what
                            // uninstalled games left as chips on its title's line; or the review of those
                            id: storageCard
                            iconName: "hard_drive"
                            title: root._showLeftovers ? Translation.tr("Left behind") : Translation.tr("Storage")
                            value: root._showLeftovers ? "" : Translation.tr("%1 in games").arg(root._formatBytes(games))
                            readonly property real games: root._stats?.diskTotal ?? 0
                            extras: [ // On the title's line: rows of their own squashed Captures
                            Repeater {
                                model: root._showLeftovers ? [] : root._downloads.slice(0, 2) // More are in Downloads
                                Item {
                                    id: dl
                                    required property var modelData
                                    readonly property var item: root._downloadItem(modelData.appid) // Live
                                    width: dlRow.implicitWidth + 22
                                    height: 22
                                    LitCapsule { anchors.fill: parent; strength: dlHover.hovered ? 2 : 1.6 }
                                    Row {
                                        id: dlRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "downloading"; iconSize: 14; fill: 1; color: Appearance.colors.colPrimary }
                                        StyledText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: [dl.modelData.game.name, dl.item ? root._downloadText(dl.item) : "",
                                                   dl.item?.toDownload > 0 ? Translation.tr("%1 left").arg(root._formatBytes(dl.item.toDownload)) : ""].filter(t => t).join(" · ")
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5)
                                        }
                                    }
                                    HoverHandler { id: dlHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: root.gameSelected(dl.modelData.game) }
                                }
                            },
                                Item { // What uninstalled games left
                                    visible: !root._showLeftovers && root._leftovers.length > 0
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
                            ]
                            // As tall as the bar (Captures take the rest); the review, all it can
                            Layout.fillHeight: root._showLeftovers
                            Layout.preferredHeight: root._showLeftovers ? 1 : 28 + storageCol.implicitHeight + 8
                            ColumnLayout {
                                id: storageCol
                                anchors { fill: parent; margins: 4 }
                                spacing: 6
                                Item { // The games: each of the four biggest a named slice in its colour (a click opens it), the rest one; free in a chip after
                                    id: driveBar
                                    Layout.fillWidth: true
                                    implicitHeight: 26
                                    visible: !root._showLeftovers && (root._stats?.biggest?.length ?? 0) > 0
                                    Item { // Free of the drive, its fill as a little line
                                        id: freeChip
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        visible: root._freeBytes >= 0
                                        width: visible ? freeRow.implicitWidth + 24 : 0; height: 26
                                        Rectangle { anchors.fill: parent; radius: height / 2; color: Appearance.ink(0.05); border { width: 1; color: Appearance.ink(0.1) } }
                                        Row {
                                            id: freeRow
                                            anchors.centerIn: parent
                                            spacing: 8
                                            Item {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: root._driveBytes > 0
                                                width: 34; height: 6
                                                Rectangle { anchors.fill: parent; radius: 3; color: Appearance.ink(0.12) }
                                                Rectangle {
                                                    width: parent.width * Math.max(0.05, Math.min(1, 1 - root._freeBytes / Math.max(1, root._driveBytes))) * (root.animationReady ? 1 : 0)
                                                    height: parent.height; radius: 3
                                                    color: Appearance.colors.colPrimary
                                                    Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                                                }
                                            }
                                            StyledText {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: root._driveBytes > 0 ? Translation.tr("%1 free of %2").arg(root._formatBytes(root._freeBytes)).arg(root._formatBytes(root._driveBytes))
                                                    : Translation.tr("%1 free").arg(root._formatBytes(root._freeBytes))
                                                font.pixelSize: Appearance.font.pixelSize.smallest
                                                font.family: Appearance.font.family.numbers
                                                font.variableAxes: ({})
                                                color: Appearance.colors.colOnLayer0
                                            }
                                        }
                                    }
                                    Row {
                                        id: slices
                                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                        width: parent.width - freeChip.width - (freeChip.visible ? 8 : 0)
                                        height: parent.height
                                        spacing: 3
                                        // Each at least wide enough for its size; the bigger ones share the rest by size
                                        readonly property var widths: {
                                            const sl = root._driveSlices, min = 64;
                                            const avail = Math.max(0, width - spacing * Math.max(0, sl.length - 1));
                                            const total = Math.max(1, sl.reduce((t, x) => t + x.size, 0));
                                            const small = sl.map(x => avail * x.size / total < min);
                                            const smallCount = small.filter(b => b).length;
                                            const bigTotal = Math.max(1, sl.reduce((t, x, i) => small[i] ? t : t + x.size, 0));
                                            const left = Math.max(0, avail - smallCount * min);
                                            return sl.map((x, i) => small[i] ? min : left * x.size / bigTotal);
                                        }
                                        Repeater {
                                            model: root._driveSlices
                                            Rectangle {
                                                id: slice
                                                required property var modelData
                                                required property int index
                                                readonly property string label: `${modelData.name} · ${root._formatBytes(modelData.size)}`
                                                height: driveBar.height
                                                width: (slices.widths[index] ?? 0) * (root.animationReady ? 1 : 0)
                                                radius: height / 2
                                                color: ColorUtils.transparentize(root._sliceColor(modelData.slice), sliceHover.hovered ? 0.05 : 0.25)
                                                Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                TextMetrics { id: fullLabel; text: slice.label; font.pixelSize: Appearance.font.pixelSize.smallest; font.family: Appearance.font.family.main }
                                                StyledText { // The name and size; narrower, just the size
                                                    anchors.centerIn: parent
                                                    visible: implicitWidth < slice.width - 10
                                                    text: fullLabel.advanceWidth < slice.width - 20 ? slice.label : root._formatBytes(slice.modelData.size)
                                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                                    font.weight: Font.Medium
                                                    color: "white"
                                                }
                                                HoverHandler { id: sliceHover; cursorShape: slice.modelData.game ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                                TapHandler { enabled: !!slice.modelData.game; onTapped: root.gameSelected(slice.modelData.game) }
                                                StyledToolTip { text: slice.label; extraVisibleCondition: sliceHover.hovered }
                                            }
                                        }
                                    }
                                }
                                Empty { visible: (root._stats?.biggest?.length ?? 0) === 0 && !root._showLeftovers; text: Translation.tr("No install sizes found") }
                                // ── Review: back, a note, delete all; then one row per game with a delete (click twice) ──
                                RowLayout {
                                    Layout.fillWidth: true
                                    visible: root._showLeftovers
                                    spacing: 6
                                    RippleButton {
                                        implicitWidth: 30; implicitHeight: 30
                                        buttonRadius: Appearance.rounding.segment
                                        colBackground: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 1)
                                        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.92)
                                        onClicked: root._showLeftovers = false
                                        contentItem: MaterialSymbol { anchors.centerIn: parent; text: "arrow_back"; iconSize: 16; color: Appearance.colors.colOnLayer3 }
                                        StyledToolTip { text: Translation.tr("Back to storage") }
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                        text: Translation.tr("Saves not in Steam Cloud go too")
                                    }
                                    DeleteButton {
                                        label: armed ? Translation.tr("Delete all?") : Translation.tr("Delete all")
                                        onConfirmed: root._removeLeftovers(root._leftovers.map(e => e.appid))
                                    }
                                }
                                StatList {
                                    visible: root._showLeftovers
                                    model: root._leftovers
                                    delegate: RowLayout {
                                        id: leftoverRow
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

                        SideCard { // The newest screenshots and clips, as many as fit, then the folders
                            id: capturesCard
                            readonly property var latest: root._captures?.latest ?? []
                            iconName: "perm_media"
                            title: Translation.tr("Captures")
                            value: root._captures ? [
                                root._captures.shots === 1 ? Translation.tr("1 shot") : Translation.tr("%1 shots").arg(root._captures.shots),
                                root._captures.clips === 1 ? Translation.tr("1 clip") : Translation.tr("%1 clips").arg(root._captures.clips)
                            ].join("  ·  ") : ""
                            Row {
                                id: capturesRow
                                anchors { fill: parent; leftMargin: 4; rightMargin: 4; bottomMargin: 4 }
                                spacing: 6
                                clip: true
                                readonly property real foldersW: 92
                                // As many as fit at 16:9 beside the folders' tile, widened a little to fill the row exactly
                                readonly property real room: width - foldersW - spacing
                                readonly property int fits: Math.max(1, Math.floor((room + spacing) / (height * 16 / 9 + spacing)))
                                readonly property real thumbW: Math.floor((room - spacing * (fits - 1)) / fits)
                                Repeater {
                                    model: capturesCard.latest.slice(0, capturesRow.fits)
                                    CaptureThumb {
                                        required property var modelData
                                        width: capturesRow.thumbW
                                        height: capturesRow.height
                                        capture: modelData
                                    }
                                }
                                Rectangle { // The folders: screenshots, clips (each opens in the file manager)
                                    visible: capturesCard.latest.length > 0
                                    width: capturesRow.foldersW; height: capturesRow.height
                                    radius: Appearance.rounding.small
                                    color: Appearance.ink(0.04)
                                    border { width: 1; color: Appearance.ink(0.09) }
                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Repeater {
                                            model: [
                                                { icon: "photo_library", text: Translation.tr("Shots"), dir: root._captures?.shotsDir ?? "" },
                                                { icon: "video_library", text: Translation.tr("Clips"), dir: root._captures?.clipsDir ?? "" }
                                            ].filter(f => f.dir !== "")
                                            RippleButton {
                                                required property var modelData
                                                implicitWidth: 78; implicitHeight: 28
                                                buttonRadius: height / 2
                                                colBackground: "transparent"
                                                colBackgroundHover: Appearance.ink(0.08)
                                                colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.85)
                                                onClicked: Qt.openUrlExternally("file://" + modelData.dir)
                                                contentItem: Row {
                                                    anchors.centerIn: parent
                                                    spacing: 5
                                                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: modelData.icon; iconSize: 16; color: Appearance.colors.colPrimary }
                                                    StyledText { anchors.verticalCenter: parent.verticalCenter; text: modelData.text; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer0 }
                                                }
                                                StyledToolTip { text: Translation.tr("Open the folder") }
                                            }
                                        }
                                    }
                                }
                            }
                            Empty { anchors.fill: parent; visible: root._captures !== null && capturesCard.latest.length === 0; text: Translation.tr("No screenshots or clips yet") }
                        }
                    }
                }
            }
        }
    }
    Rectangle { // The fine edge light round the whole page (the header and the block as one object), and along its top
        anchors.fill: page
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
    // A well things sit in (as the game page's): darker than the block, a fine rim
    component Well: Rectangle {
        radius: Appearance.rounding.normal
        color: root._wellColor
        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }
    }
    // Recently played's name on its art: the icon and the name, on a glass capsule
    component CardTitle: Rectangle {
        property string iconName
        property string title
        x: 12; y: 12
        width: ctRow.implicitWidth + 20; height: 30
        radius: height / 2
        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.88) }
        Row {
            id: ctRow
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.iconName; iconSize: 16; fill: 1; color: Appearance.colors.colPrimary }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: parent.parent.title
                font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
        }
    }
    // A section of the right column's well: a line with its icon and name in the accent and its number, what's inside
    // under it. Those that fill share the column evenly
    component SideCard: Item {
        id: side
        property string iconName
        property string title
        property string value
        default property alias content: sideBody.data
        property alias extras: sideExtras.data // At the title line's right
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 1
        Row {
            id: sideHead
            x: 8
            height: 24
            spacing: 7
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: side.iconName; iconSize: 16; fill: 1; color: Appearance.colors.colPrimary }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: side.title
                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                color: Appearance.colors.colPrimary
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: "·  " + side.value
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                font.variableAxes: ({})
                color: Appearance.colors.colSubtext
            }
        }
        Row {
            id: sideExtras
            anchors { right: parent.right; rightMargin: 4; verticalCenter: sideHead.verticalCenter }
            spacing: 6
        }
        Item {
            id: sideBody
            anchors { left: parent.left; right: parent.right; top: sideHead.bottom; topMargin: 4; bottom: parent.bottom }
            clip: true
        }
    }

    // A recently played game: its cover, when on it (the name and time in its tooltip). Opens its details
    component PosterTile: RippleButton { // Its width is the list's (a whole number of them fill it)
        id: poster
        property var game
        property string when
        property bool fresh: false
        property string detail
        readonly property string art: GameLauncherService.localArt(game, "boxArt")
        padding: 0
        buttonRadius: Appearance.rounding.small
        colBackground: "transparent"
        colBackgroundHover: "transparent"
        colRipple: "transparent"
        onClicked: if (poster.game) root.gameSelected(poster.game)
        StyledToolTip { text: [poster.game?.name ?? "", poster.detail].filter(t => t).join("  ·  "); visible: poster.hovered && text !== "" }
        contentItem: ClippingRectangle { // The cover, the whole tile; when on it
            id: posterArt
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer4
            Image {
                anchors.fill: parent
                source: poster.art
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                // One fixed size: the cover's own follows the page's height, which eases as it opens, and a
                // changing sourceSize decodes it again each frame (it flickered, as the grid's once did)
                sourceSize.width: 400
                scale: poster.hovered ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
            Column { // No cover: its name
                anchors.centerIn: parent
                width: parent.width - 16
                visible: poster.art === ""
                spacing: 4
                MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "sports_esports"; iconSize: 24; color: Appearance.colors.colSubtext }
                StyledText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                    text: poster.game?.name ?? ""
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colOnLayer2
                }
            }
            Rectangle { // Shade under the chip
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: Math.min(parent.height, 48)
                gradient: Gradient {
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 1; color: ColorUtils.transparentize("black", 0.3) }
                }
            }
            Item { // When: lit this week, else dark glass
                visible: poster.when !== ""
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
                width: Math.min(parent.width - 8, whenText.implicitWidth + 14); height: 20
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: ColorUtils.transparentize("black", poster.fresh ? 0.6 : 0.5)
                    border { width: poster.fresh ? 0 : 1; color: ColorUtils.transparentize("white", 0.86) }
                }
                LitCapsule { visible: poster.fresh; anchors.fill: parent; strength: 2.4 }
                StyledText {
                    id: whenText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 10)
                    elide: Text.ElideRight
                    text: poster.when
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: poster.fresh ? Font.DemiBold : Font.Medium
                    color: poster.fresh ? ColorUtils.mix(Appearance.colors.colArtAccent, "white", 0.55) : ColorUtils.transparentize("white", 0.12)
                }
            }
            Rectangle { // Hover edge
                anchors.fill: parent
                radius: posterArt.radius
                color: "transparent"
                border.width: poster.hovered ? 2 : 1
                border.color: poster.hovered ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.9)
            }
        }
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
                    font.variableAxes: ({})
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

    // Rows in a short, wide well: as many rows as fit, in columns about 240 px wide that fill it exactly, the rest
    // scrolling sideways (one long row each stretched the bars across the whole well, and showed two games)
    component GameGrid: GridView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        flow: GridView.FlowTopToBottom
        boundsBehavior: Flickable.StopAtBounds
        readonly property int rows: Math.max(1, Math.floor(height / 42))
        readonly property int columns: Math.max(1, Math.floor(width / 240))
        cellHeight: Math.floor(height / rows)
        cellWidth: Math.floor(width / columns)
        snapMode: GridView.SnapToRow // A column at a time
    }
    // A list: fills what it's given, scrolls inside it
    component StatList: StyledListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 2
        animateAppearance: false // Rows would pop in again whenever a list changes
    }

    // Recently played's headline: a game on its art (the title over its top), its name and a line at the bottom left,
    // its share as a lit chip on the right and a bar along the bottom. Opens the game
    component Headline: ArtBanner {
        id: headline
        property string name
        property string line
        property string chip: ""
        property real share: -1 // < 0: no bar
        property bool solo: false // Nothing joined under it: rounded at the bottom too
        Layout.fillWidth: true
        Layout.preferredHeight: 106
        showCover: false
        shadeMid: 0.5; shadeEnd: 0.15 // The text is on the left: the art shows on the right
        topLeftRadius: Appearance.rounding.small; topRightRadius: Appearance.rounding.small
        bottomLeftRadius: solo ? Appearance.rounding.small : Appearance.rounding.joined
        bottomRightRadius: bottomLeftRadius
        TapHandler { enabled: !!headline.game; onTapped: root.gameSelected(headline.game) }
        HoverHandler { cursorShape: headline.game ? Qt.PointingHandCursor : Qt.ArrowCursor }
        Column {
            visible: headline.name !== ""
            anchors { left: parent.left; leftMargin: 12; right: headChip.left; rightMargin: 12; bottom: parent.bottom; bottomMargin: headline.share >= 0 ? 16 : 12 }
            spacing: 1
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: headline.name
                font.pixelSize: Appearance.font.pixelSize.huge; font.weight: Font.DemiBold
                color: Appearance.colors.colOnArt
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                text: headline.line
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.22)
            }
        }
        Item { // Top right, level with the card's title: lit
            id: headChip
            visible: headline.chip !== ""
            anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 13 }
            width: headChipText.implicitWidth + 22; height: 28
            Rectangle { anchors.fill: parent; radius: height / 2; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45) }
            LitCapsule { anchors.fill: parent; strength: 1.6 }
            StyledText {
                id: headChipText
                anchors.centerIn: parent
                text: headline.chip
                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                font.family: Appearance.font.family.numbers
                font.variableAxes: ({}) // Not Roboto Flex's tuning
                color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5)
            }
        }
        Item { // The share
            visible: headline.share >= 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 12; rightMargin: 12; bottomMargin: 7 }
            height: 4
            Rectangle { anchors.fill: parent; radius: 2; color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.85) }
            Rectangle {
                width: parent.width * Math.max(0.02, Math.min(1, headline.share)) * (root.animationReady ? 1 : 0)
                height: parent.height
                radius: 2
                color: Appearance.colors.colArtAccent
                Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
            }
        }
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
        Layout.fillWidth: true
        implicitHeight: 44
        buttonRadius: 16
        colBackground: Appearance.ink(0.035)
        colBackgroundHover: Appearance.ink(0.08)
        onClicked: if (row.game && !row.game._placeholder) root.gameSelected(row.game)
        Rectangle { // The capsule's rim
            anchors.fill: parent
            radius: 16
            color: "transparent"
            border { width: 1; color: Appearance.ink(0.08) }
        }
        contentItem: RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 12 }
            spacing: 10
            StyledText {
                visible: row.rank > 0
                Layout.preferredWidth: 16
                horizontalAlignment: Text.AlignHCenter
                text: row.rank
                font.family: Appearance.font.family.numbers
                font.variableAxes: ({}) // Not Roboto Flex's tuning (its light wght would win over font.weight)
                font.weight: Font.Bold
                color: row.rank === 1 ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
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
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: row.game?.name ?? ""
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer2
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
                            GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) }
                            GradientStop { position: 1; color: Appearance.colors.colPrimary }
                        }
                        Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                    }
                }
            }
            StyledText {
                visible: row.trailing !== ""
                text: row.trailing
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                font.variableAxes: ({}) // Not Roboto Flex's tuning (its light wght would win over font.weight)
                font.weight: Font.DemiBold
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
