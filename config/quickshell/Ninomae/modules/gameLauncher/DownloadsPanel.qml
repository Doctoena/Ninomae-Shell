import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Widgets

/**
 * Steam's downloads, without Steam's window: a panel growing up out of the launcher (LauncherTopPanel),
 * from the toolbar's download button or a game's Play button while it downloads.
 *  - On top, the download that's going (or the one Steam stopped or holds): a banner of its art, the last
 *    minute's speed drawn along its foot over what's done, its state as a tinted pill. On the right the
 *    percentage over the speed, then one dark capsule: pause or resume in a ring that fills as it goes (pause solid
 *    with a glow while it downloads), with off the queue over Steam's own page joined on as its end. Nothing going: one line says so (and what waits), with the drive and
 *    Steam's page.
 *  - Under it, always, one well in two halves: Waiting (the queue in Steam's order with Download now, Steam's
 *    "Move to top"; then stopped ones, in the theme's second colour with their progress, and unscheduled updates) |
 *    Done today (with Play; ✕ or Clear all takes them off the panel, GameLauncherService.clearFinishedDownloads,
 *    until they finish again). The drive in its header.
 *  - The ✕ beside an update takes it off the queue, as Steam's: it updates later, or when it's played. A row
 *    opens its game's page.
 * The buttons go through the shell's Millennium plugin in Steam (GameLauncherService.controlDownload), else
 * they open Steam's Downloads page, and a notice says how to get it. From GameLauncherService.steamDownloads
 * (scripts/game-launcher/steam_downloads.py --watch). Esc closes.
 */
LauncherTopPanel {
    id: root
    // The banner on the glass edge, then the two halves in one well
    panelWidth: 1100
    // As tall as what it holds, up to 440 (then it scrolls); empty, just its one line
    panelHeight: empty ? 200 : Math.min(440, column.height + 28)
    Behavior on panelHeight { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    signal openGame(var game)

    onShownChanged: if (shown) keys.forceActiveFocus()
    function handleKey(key, modifiers) { // From the details page, which keeps the keys while it's open
        if (key !== Qt.Key_Escape) return false;
        root.closeRequested();
        return true;
    }

    readonly property var feed: GameLauncherService.steamDownloads
    readonly property var items: GameLauncherService.downloadItems // The feed's, with what was removed here as waiting
    // The banner's: the one downloading (the feed's current: a game's redistributables can run beside it), else the
    // first Steam stopped or holds, else the queue's head (queued with nothing running before it)
    readonly property var featured: items.find(i => i.current) ?? items.find(i => i.state === "downloading")
        ?? items.find(i => ["error", "suspended", "paused"].includes(i.state)) ?? items.find(i => i.state === "queued") ?? null
    // The sections' rows. Set only when what they show changes: the feed sends a new speed every second while
    // something downloads, and a new list each time would rebuild every row (and reload its cover) with it
    property var upNext: [] // In turn, after the banner's, in Steam's order
    property var notInTurn: [] // Stopped, or waiting (Steam's Unscheduled: games until they're played, its runtimes too)
    property var finished: []
    function _sections() {
        const set = (key, rows) => { if (JSON.stringify(rows) !== JSON.stringify(root[key])) root[key] = rows; };
        const featuredId = root.featured?.appid;
        set("upNext", items.filter(i => i.appid !== featuredId && ["queued", "scheduled"].includes(i.state)));
        set("notInTurn", items.filter(i => i.appid !== featuredId
            && ["paused", "error", "suspended", "stopped", "waiting"].includes(i.state)));
        set("finished", GameLauncherService.finishedDownloads.filter(f => root.gameFor(f.appid))); // Not Steam's runtimes
    }
    // The idle line's end: what still waits, in words
    readonly property string waitingLine: {
        const waits = notInTurn.filter(r => r.state === "waiting").length;
        const held = notInTurn.length - waits;
        const bits = [];
        if (waits) bits.push(Translation.tr("%1 unscheduled").arg(waits));
        if (held) bits.push(held === 1 ? Translation.tr("1 stopped") : Translation.tr("%1 stopped").arg(held));
        return bits.length ? "· " + bits.join(", ") : "";
    }
    onItemsChanged: _sections()
    Connections {
        target: GameLauncherService
        function onFinishedDownloadsChanged() { root._sections(); }
    }
    Component.onCompleted: _sections()
    readonly property bool canControl: GameLauncherService.canControlDownloads
    // Nothing to show: no banner and no rows (Steam's runtimes waiting to be played are left out)
    readonly property bool empty: featured === null && upNext.length + notInTurn.length + finished.length === 0
    // The time, a minute at a time while it's open: "starts in 5 min" and "2 min ago" count on without a change
    // from the feed
    property real now: Date.now() / 1000
    Timer {
        interval: 60000
        running: root.shown
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now() / 1000
    }

    function gameFor(appid) { return GameLauncherService.gamesById["steam_" + appid] ?? null; }
    function busy(appid) { // A button pressed for it, or for the whole queue, that Steam hasn't answered yet
        const pending = GameLauncherService.downloadControlPending;
        return !!pending[appid] || !!pending["all"];
    }
    function size(bytes) {
        return bytes >= 1e9 ? (bytes / 1e9).toFixed(1) + " GB"
            : bytes >= 1e6 ? Math.round(bytes / 1e6) + " MB" : Math.max(0, Math.round(bytes / 1e3)) + " KB";
    }
    function duration(secs) {
        if (secs < 60) return Translation.tr("less than a minute");
        const m = Math.round(secs / 60);
        if (m < 60) return Translation.tr("%1 min").arg(m);
        const h = Math.floor(m / 60);
        if (h < 48) return m % 60 > 0 && h < 10 ? Translation.tr("%1 h %2 min").arg(h).arg(m % 60) : Translation.tr("%1 h").arg(h);
        return Translation.tr("%1 days").arg(Math.round(h / 24));
    }
    function amount(row) { // "4.2 GB of 15.2 GB", or just the size
        if (!(row.toDownload > 0)) return "";
        return row.progress >= 0 ? Translation.tr("%1 of %2").arg(size(row.toDownload * row.progress)).arg(size(row.toDownload)) : size(row.toDownload);
    }
    // A row's state, for its pill (and the colour it's tinted in), and the rest of what's known as text
    function stateWord(row) {
        switch (row.state) {
        case "downloading": return row.installing ? Translation.tr("Installing") : Translation.tr("Updating");
        case "queued": return Translation.tr("Queued");
        case "paused": return Translation.tr("Paused");
        case "error": return Translation.tr("Stopped");
        case "suspended": return root.feed.gameRunning ? Translation.tr("Held while you play") : Translation.tr("Paused");
        case "scheduled": return Translation.tr("Scheduled");
        case "stopped": return Translation.tr("Waiting for Steam");
        }
        return ""; // Waiting to be played: just its line
    }
    function stateColour(row) {
        return row.state === "error" ? Appearance.colors.colError
            : ["paused", "suspended", "stopped"].includes(row.state) ? Appearance.colors.colTertiary : Appearance.colors.colPrimary;
    }
    function detailText(row) {
        switch (row.state) {
        case "downloading": return [amount(row), row.eta >= 0 ? Translation.tr("%1 left").arg(duration(row.eta)) : ""].filter(s => s).join("  ·  ");
        case "error": return row.error || Translation.tr("An error");
        case "scheduled": return Translation.tr("Steam starts it in %1").arg(duration(Math.max(0, row.delayUntil - root.now)));
        case "waiting": return gameFor(row.appid) ? Translation.tr("Updates when you play it") : Translation.tr("Unscheduled");
        }
        return amount(row);
    }
    function stateIcon(row) {
        switch (row.state) {
        case "downloading": return "download";
        case "paused": case "suspended": return "pause";
        case "error": return "error";
        case "scheduled": return "event";
        case "queued": return "hourglass_top";
        }
        return "hourglass_empty";
    }
    // The banner's pieces after its state: how much, the time left (and when it'll be done), or why it stopped
    function factsFor(row) {
        const facts = [];
        switch (row.state) {
        case "error": return [{ icon: "error", words: row.error || Translation.tr("An error"), error: true }];
        case "scheduled": case "waiting": return [{ words: detailText(row) }];
        }
        if (row.toDownload > 0)
            facts.push(row.progress >= 0
                ? { icon: "hard_drive", fig: size(row.toDownload * row.progress), words: Translation.tr("of %1").arg(size(row.toDownload)) }
                : { icon: "hard_drive", fig: size(row.toDownload) });
        if (row.state === "downloading" && row.eta >= 0)
            facts.push({ icon: "schedule", fig: duration(row.eta), words: Translation.tr("left"),
                extra: "· " + Qt.formatTime(new Date((root.now + row.eta) * 1000), Config.options.time.format) });
        return facts;
    }
    readonly property color readyColour: Appearance.readable("#7bd88f") // Finished: ready to play
    function ago(at) {
        const secs = root.now - at;
        return secs < 60 ? Translation.tr("just now") : Translation.tr("%1 ago").arg(duration(secs));
    }
    // A row's button, as Steam's Downloads page: the one downloading pauses the queue (and resumes it once
    // it's paused); any other moves to the top and starts, which is also the retry after an error
    function actionFor(row) {
        switch (row?.state) {
        case "downloading": return { verb: "pause-all", icon: "pause", label: Translation.tr("Pause"), tip: Translation.tr("Pause downloads"), primary: false };
        case "suspended":
            return root.feed.gameRunning ? { verb: "resume", icon: "download", label: Translation.tr("Download now"), tip: Translation.tr("Download now, while you play"), primary: true }
                : { verb: "resume-all", icon: "play_arrow", label: Translation.tr("Resume"), tip: Translation.tr("Resume downloads"), primary: true };
        case "error": return { verb: "resume", icon: "refresh", label: Translation.tr("Try again"), tip: Translation.tr("Try again"), primary: true };
        case "paused": return { verb: "resume", icon: "play_arrow", label: Translation.tr("Resume"), tip: Translation.tr("Resume"), primary: true };
        case "queued": case "scheduled": case "waiting":
            return { verb: "resume", icon: "download", label: Translation.tr("Download now"), tip: Translation.tr("Download now"), primary: false };
        }
        return null;
    }

    Item { // Takes the keys while it's open from the grid (the search bar has them otherwise)
        id: keys
        focus: true
        Keys.onPressed: event => { if (root.handleKey(event.key, event.modifiers)) event.accepted = true; }
    }

    // No header and no close: the button that opened it (the toolbar's, the game page's) closes it, as Esc does.
    // Steam's own Downloads page is a button in the banner's corner

    Flickable {
        id: scroller
        anchors { top: parent.top; topMargin: 14; bottom: parent.bottom; left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 16 }
        contentHeight: column.height + 14
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
            id: column
            width: scroller.width
            spacing: 8

            // Steam closed, or without the plugin the buttons can't reach it: say so (and how to get it)
            Rectangle {
                readonly property bool steamOff: !(root.feed.steamRunning ?? false)
                width: parent.width
                height: 44
                visible: !root.empty && (steamOff || !root.canControl)
                radius: Appearance.rounding.normal
                // On glass: an accent tint with a fine rim, not a solid card
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86)
                border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) }
                MaterialSymbol {
                    id: offIcon
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    text: "info"; iconSize: 18; color: Appearance.colors.colPrimary
                }
                StyledText {
                    anchors { left: offIcon.right; leftMargin: 10; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: parent.steamOff ? Translation.tr("Steam isn't running. Its downloads go on when it starts.")
                        : Translation.tr("To pause, resume or pick what downloads first from here, Steam needs Millennium and the Ninomae plugin. Run ninomae update to set them up.")
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnLayer3
                }
            }

            // ── The banner: the download that's going, or the one stopped ──
            Item { // The banner and, on glass, its edge (a soft falloff outside it: not clipped with the picture)
                width: parent.width
                height: banner.height
                visible: banner.row !== null
                GlassEdge { anchors.fill: banner; radius: banner.radius }
                ArtBanner {
                    id: banner
                    readonly property var row: root.featured
                    readonly property bool live: row?.state === "downloading"
                    readonly property real progress: Math.max(0, Math.min(1, row?.progress ?? 0))
                    readonly property color tint: row ? root.stateColour(row) : Appearance.colors.colPrimary
                    game: root.gameFor(row?.appid)
                    showCover: false // The art is the bar: the whole of it shows
                    // Dark enough on the left for the name on any art (a bright one washed the fill out), and under
                    // the percentage on the right
                    shadeStart: 0.86; shadeMid: 0.62; shadeEnd: 0.55
                    width: parent.width
                    height: 118
                    TapHandler { enabled: !!banner.game; onTapped: root.openGame(banner.game) }
                    HoverHandler { cursorShape: banner.game ? Qt.PointingHandCursor : Qt.ArrowCursor }

                    SpeedGraph { // The foot: the last minute's speed drawn over what's done, from the very edge
                        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 1; bottomMargin: 1 }
                        width: Math.max(0, (parent.width - 2) * banner.progress) + 6 // Room for the dot. Not eased: there at once
                        height: 22 // Under the facts
                        opacity: 0.9
                        visible: banner.live && (banner.row?.progress ?? -1) >= 0
                        colour: banner.tint
                        samples: root.feed.history ?? []
                    }
                    Rectangle { // Its rim, in its colour
                        anchors.fill: parent
                        radius: banner.radius
                        color: "transparent"
                        border { width: 1; color: ColorUtils.transparentize(banner.tint, 0.6) }
                    }

                    Column { // The name, then what's known as one capsule of joined pieces: the state, then the facts
                        anchors { left: parent.left; leftMargin: 20; right: bannerSide.left; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        spacing: 7
                        StyledText {
                            x: 2
                            width: Math.min(implicitWidth, parent.width - 2)
                            text: banner.game?.name ?? banner.row?.name ?? ""
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.huge; font.weight: Font.DemiBold
                            color: "white"
                        }
                        Row {
                            id: bannerFacts
                            readonly property var facts: banner.row ? root.factsFor(banner.row) : []
                            spacing: 2
                            BannerPiece { // The state: tinted, its disc solid with a glow while it goes
                                visible: stateText.text !== ""
                                first: true; last: bannerFacts.facts.length === 0
                                width: stateRow.implicitWidth + 16
                                color: ColorUtils.transparentize(banner.tint, 0.72)
                                Row {
                                    id: stateRow
                                    x: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 7
                                    Item {
                                        width: 20; height: 20
                                        Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: width / 2; visible: banner.live; color: ColorUtils.transparentize(banner.tint, 0.8) }
                                        Rectangle {
                                            anchors.fill: parent
                                            radius: width / 2
                                            color: banner.live ? banner.tint : ColorUtils.transparentize("white", 0.8)
                                            MaterialSymbol {
                                                anchors.centerIn: parent
                                                text: banner.row ? root.stateIcon(banner.row) : ""
                                                iconSize: 13; fill: 1
                                                color: banner.live ? Appearance.colors.colOnPrimary : "white"
                                            }
                                        }
                                    }
                                    StyledText {
                                        id: stateText
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: banner.row ? root.stateWord(banner.row) : ""
                                        font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                                        color: ColorUtils.mix(banner.tint, "white", 0.55)
                                    }
                                }
                            }
                            Repeater {
                                model: bannerFacts.facts
                                BannerPiece {
                                    required property var modelData
                                    required property int index
                                    first: !stateText.text && index === 0; last: index === bannerFacts.facts.length - 1
                                    width: factRow.implicitWidth + 22
                                    Row { // Its icon, the figure bold, the words dim, then anything after quieter still
                                        id: factRow
                                        anchors.centerIn: parent
                                        spacing: 5
                                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; visible: !!modelData.icon; text: modelData.icon ?? ""; iconSize: 13
                                            color: modelData.error ? Appearance.colors.colError : ColorUtils.transparentize("white", 0.4) }
                                        StyledText { anchors.verticalCenter: parent.verticalCenter; visible: !!modelData.fig; text: modelData.fig ?? ""
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            font.family: Appearance.font.family.numbers; font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                                            color: "white" }
                                        StyledText { anchors.verticalCenter: parent.verticalCenter; visible: !!modelData.words; text: modelData.words ?? ""
                                            width: Math.min(implicitWidth, 380); elide: Text.ElideRight
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: modelData.error ? Appearance.colors.colError : ColorUtils.transparentize("white", 0.35) }
                                        StyledText { anchors.verticalCenter: parent.verticalCenter; visible: !!modelData.extra; text: modelData.extra ?? ""
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: ColorUtils.transparentize("white", 0.55) }
                                    }
                                }
                            }
                        }
                    }

                    Row { // How far, big, over the speed; then pause or resume in a ring that fills as it goes
                        id: bannerSide
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        spacing: 16
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: (banner.row?.progress ?? -1) >= 0
                            spacing: -2
                            Row {
                                anchors.right: parent.right
                                spacing: 1
                                StyledText {
                                    id: bannerPercent
                                    text: Math.floor(banner.progress * 100)
                                    font.pixelSize: 36
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: Appearance.font.variableAxes.numbersBold
                                    color: "white"
                                }
                                StyledText {
                                    anchors.baseline: bannerPercent.baseline
                                    text: "%"
                                    font.pixelSize: 18
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                                    color: ColorUtils.transparentize("white", 0.3)
                                }
                            }
                            Row {
                                anchors.right: parent.right
                                visible: banner.live && root.feed.rate > 0
                                spacing: 4
                                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "south"; iconSize: 13; color: Appearance.colors.colArtAccent }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.size(root.feed.rate) + "/s"
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: Appearance.font.variableAxes.numbersMedium
                                    color: ColorUtils.mix(Appearance.colors.colArtAccent, "white", 0.5)
                                }
                            }
                        }
                        Row { // One dark capsule: the ring with its button, then × over Steam's page joined on as its end
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Rectangle { // Pause or resume, in a ring that fills as it goes
                                id: ringPiece
                                width: 72; height: 72
                                topLeftRadius: height / 2; bottomLeftRadius: height / 2
                                topRightRadius: 5; bottomRightRadius: 5
                                color: ColorUtils.transparentize("black", 0.45)
                                visible: root.actionFor(banner.row) !== null // (Not the button's own: it reads hidden while this is)
                                Canvas {
                                    anchors { fill: parent; margins: 6 }
                                    readonly property real progress: Math.max(0, banner.progress)
                                    readonly property color colour: banner.tint
                                    onProgressChanged: requestPaint()
                                    onColourChanged: requestPaint()
                                    onPaint: {
                                        const ctx = getContext("2d");
                                        ctx.reset();
                                        const r = width / 2 - 3;
                                        ctx.lineWidth = 5;
                                        ctx.strokeStyle = ColorUtils.transparentize("white", 0.84);
                                        ctx.beginPath();
                                        ctx.arc(width / 2, height / 2, r, 0, Math.PI * 2);
                                        ctx.stroke();
                                        if (progress <= 0) return;
                                        ctx.strokeStyle = colour;
                                        ctx.lineCap = "round";
                                        ctx.beginPath();
                                        ctx.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, progress));
                                        ctx.stroke();
                                    }
                                }
                                // Downloading is in use: pause solid with a glow. Anything else (resume, retry, download
                                // now) on a light disc
                                ActionButton { anchors.centerIn: parent; row: banner.row; size: 42; worded: false; lit: banner.live; dark: !banner.live }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                RemoveButton {
                                    id: bannerRemove
                                    anchors.verticalCenter: undefined // (Its own centring is for rows)
                                    implicitWidth: 40
                                    size: 35
                                    row: banner.row; headOfQueue: true
                                    dark: true
                                    joinLeft: ringPiece.visible; joinBottom: true
                                }
                                CapsuleButton { // Alone (no ×), the capsule's whole end
                                    anchors.verticalCenter: undefined
                                    implicitWidth: 40
                                    size: bannerRemove.visible || !ringPiece.visible ? 35 : 72
                                    dark: true
                                    joinLeft: ringPiece.visible; joinTop: bannerRemove.visible
                                    symbol: "open_in_new"
                                    tip: Translation.tr("Open Steam's Downloads page")
                                    onClicked: GameLauncherService.openDownloads()
                                }
                            }
                        }
                    }
                }
            }

            // ── Nothing downloading: one line saying so (and what waits), with the drive and Steam's own page ──
            Item {
                width: parent.width
                height: 44
                visible: root.featured === null && !root.empty
                Row {
                    anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "download_done"; iconSize: 22; color: Appearance.colors.colSubtextGlass }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("Nothing downloading")
                        font.pixelSize: Appearance.font.pixelSize.large; font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: text !== ""
                        text: root.waitingLine
                        color: Appearance.colors.colSubtextGlass
                    }
                }
                Row { // The drive | Steam's page, joined
                    anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    DriveChip { id: idleDrive; joinRight: true; brief: true; height: 30 }
                    CapsuleButton {
                        joinLeft: idleDrive.visible
                        symbol: "open_in_new"
                        label: Translation.tr("Steam's Downloads")
                        tip: Translation.tr("Open Steam's Downloads page")
                        onClicked: GameLauncherService.openDownloads()
                    }
                }
            }

            // ── One well, two halves: Waiting (the queue in Steam's order, then stopped and unscheduled ones) | Done
            //    today. Always there, so the panel keeps its shape as rows come and go. Nothing done today: Waiting
            //    takes the width, and Done today folds to one line, the last of its stack ──
            Item {
                readonly property real pad: 8
                width: parent.width
                height: halves.height + pad * 2
                GlassWell { anchors.fill: parent }
                Row {
                    id: halves
                    x: parent.pad; y: parent.pad
                    spacing: 10
                    readonly property bool noneDone: root.finished.length === 0
                    readonly property real half: (parent.width - parent.pad * 2 - spacing * 2 - 1) / 2
                    Half {
                        width: halves.noneDone ? parent.parent.width - parent.parent.pad * 2 : halves.half
                        title: Translation.tr("Waiting")
                        icon: "schedule"
                        colour: Appearance.colors.colTertiary
                        rows: root.upNext.concat(root.notInTurn)
                        foldedDone: halves.noneDone
                    }
                    Rectangle { // Hairline between the halves
                        visible: !halves.noneDone
                        anchors.bottom: parent.bottom
                        width: 1
                        height: parent.height - 6
                        color: Appearance.ink(0.08)
                    }
                    Half {
                        visible: !halves.noneDone
                        width: halves.half
                        title: Translation.tr("Done today")
                        icon: "check_circle"
                        colour: root.readyColour
                        rows: root.finished
                        finishedRows: true
                        showDrive: root.featured !== null // Idle, it's on the line at the top
                    }
                }
            }
        }
    }

    SheetEmptyState {
        anchors { centerIn: parent; verticalCenterOffset: 20 }
        visible: root.empty
        icon: "download_done"
        text: Translation.tr("Nothing downloading")
        hint: Translation.tr("Installs and updates show here while Steam downloads them")
    }

    // Room left where Steam installs: each drive once, how full they are
    component DriveChip: Item {
        id: drive
        property bool joinRight: false // The first of a joined pair: its right end squared
        property bool brief: false // Just how much is free (its size in the tooltip)
        readonly property var drives: {
            const seen = {};
            for (const l of GameLauncherService.steamLibraries) seen[`${l.free}:${l.size}`] = l;
            return Object.values(seen);
        }
        readonly property real free: drives.reduce((t, d) => t + d.free, 0)
        readonly property real total: drives.reduce((t, d) => t + d.size, 0)
        anchors.verticalCenter: parent?.verticalCenter
        visible: total > 0
        width: visible ? driveRow.implicitWidth + 24 : 0
        height: 28
        Rectangle {
            anchors.fill: parent
            topLeftRadius: height / 2; bottomLeftRadius: height / 2
            topRightRadius: drive.joinRight ? 5 : height / 2; bottomRightRadius: topRightRadius
            color: Appearance.ink(0.05)
            border { width: 1; color: Appearance.ink(0.1) }
        }
        HoverHandler { id: driveHover }
        StyledToolTip { text: Translation.tr("%1 free of %2").arg(root.size(drive.free)).arg(root.size(drive.total)); extraVisibleCondition: drive.brief && driveHover.hovered }
        Row {
            id: driveRow
            anchors.centerIn: parent
            spacing: 8
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "hard_drive"; iconSize: 15; color: Appearance.colors.colSubtextGlass }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 34; height: 6
                Rectangle { anchors.fill: parent; radius: 3; color: Appearance.ink(0.12) }
                Rectangle {
                    width: parent.width * Math.max(0.05, Math.min(1, 1 - drive.free / drive.total))
                    height: parent.height; radius: 3
                    color: Appearance.colors.colPrimary
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: drive.brief ? Translation.tr("%1 free").arg(root.size(drive.free)) : Translation.tr("%1 free of %2").arg(root.size(drive.free)).arg(root.size(drive.total))
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.family: Appearance.font.family.numbers
                font.variableAxes: Appearance.font.variableAxes.numbersRegular
                color: Appearance.colors.colOnLayer0
            }
        }
    }

    // A half of the well: its name with an icon in its colour (Clear all on Done today), then its one-line rows as one
    // stack (2 px apart, round only at its top and bottom), or "Nothing yet". foldedDone: nothing done today, so Done
    // today is one line, the stack's last
    component Half: Column {
        id: half
        property string title
        property string icon
        property color colour
        property var rows: []
        property bool finishedRows: false
        property bool showDrive: false
        property bool foldedDone: false
        spacing: 4
        Item {
            width: half.width
            height: 28
            Row {
                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 6
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: half.icon; iconSize: 15; fill: 1; color: half.colour }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: half.title
                    font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                    color: half.colour
                }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 6
                RippleButton {
                    id: clearAll
                    anchors.verticalCenter: parent.verticalCenter
                    visible: half.finishedRows && half.rows.length > 1
                    height: 22; implicitWidth: clearLabel.implicitWidth + 16; padding: 0
                    buttonRadius: height / 2
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.ink(0.08)
                    onClicked: GameLauncherService.clearFinishedDownloads(half.rows)
                    contentItem: StyledText {
                        id: clearLabel
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: Translation.tr("Clear all")
                        font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.Medium
                        color: clearAll.hovered ? Appearance.colors.colOnLayer3 : Appearance.colors.colSubtext
                    }
                }
                DriveChip { visible: half.showDrive && total > 0; height: 24 }
            }
        }
        Column {
            width: half.width
            spacing: 2
            Repeater {
                model: half.rows
                delegate: LineRow {
                    required property var modelData
                    required property int index
                    width: half.width
                    row: modelData
                    finishedRow: half.finishedRows
                    first: index === 0
                    last: index === half.rows.length - 1 && !half.foldedDone
                }
            }
            Item {
                visible: half.rows.length === 0
                width: half.width; height: 42
                StyledText {
                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    text: Translation.tr("Nothing yet")
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Rectangle { // Nothing done today, folded to a line: the stack's last
                visible: half.foldedDone
                width: half.width; height: 34
                readonly property bool alone: half.rows.length === 0
                topLeftRadius: alone ? height / 2 : 5; topRightRadius: topLeftRadius
                bottomLeftRadius: height / 2; bottomRightRadius: height / 2
                color: Appearance.ink(0.035)
                border { width: 1; color: Appearance.ink(0.08) }
                Row {
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "check_circle"; iconSize: 15; fill: 1; color: root.readyColour }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("Done today")
                        font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer3
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("Nothing yet")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                }
            }
        }
    }

    // A one-line row: a glass capsule (tinted in the theme's second colour while it's stopped), the cover, the name,
    // its state as a lit chip and the rest, then its buttons; a stopped one's progress along its foot
    component LineRow: Item {
        id: rowItem
        property var row: ({})
        property bool finishedRow: false
        property bool first: true // Round at the top: the stack's first
        property bool last: true // Round at the bottom: its last
        readonly property var game: root.gameFor(row.appid)
        readonly property string cover: GameLauncherService.localArt(game, "boxArt")
        readonly property bool stopped: ["paused", "suspended", "stopped", "error"].includes(row.state)
        readonly property color tint: finishedRow ? root.readyColour : root.stateColour(row)
        height: 42
        Rectangle { // The capsule: a piece of the stack, round only at its ends
            anchors.fill: parent
            topLeftRadius: rowItem.first ? height / 2 : 5; topRightRadius: topLeftRadius
            bottomLeftRadius: rowItem.last ? height / 2 : 5; bottomRightRadius: bottomLeftRadius
            color: rowItem.stopped ? ColorUtils.transparentize(rowItem.tint, rowHover.hovered ? 0.88 : 0.93)
                : Appearance.ink(rowHover.hovered && rowItem.game ? 0.07 : 0.035)
            border { width: 1; color: rowItem.stopped ? ColorUtils.transparentize(rowItem.tint, 0.7) : Appearance.ink(0.08) }
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        HoverHandler { id: rowHover; cursorShape: rowItem.game ? Qt.PointingHandCursor : Qt.ArrowCursor }
        TapHandler { enabled: !!rowItem.game; onTapped: root.openGame(rowItem.game) }
        ClippingRectangle { // The cover, else a tile with an icon (Steam's runtimes and Proton have no art)
            id: rowCover
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            width: 22; height: 31
            radius: 5
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.9)
            Image {
                anchors.fill: parent
                source: rowItem.cover
                sourceSize: Qt.size(60, 80)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: rowItem.cover === ""
                text: rowItem.game ? "sports_esports" : "build"
                iconSize: 13
                color: Appearance.colors.colPrimary
            }
        }
        Row {
            anchors { left: rowCover.right; leftMargin: 10; right: rowSide.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 8
            StyledText {
                id: rowName
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width * 0.5)
                text: rowItem.game?.name ?? rowItem.row.name ?? ""
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.Medium
                color: Appearance.colors.colOnLayer3
            }
            StateChip {
                id: rowState
                anchors.verticalCenter: parent.verticalCenter
                row: rowItem.finishedRow || rowItem.row.state === "waiting" ? null : rowItem.row
                ready: rowItem.finishedRow
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - rowName.width - (rowState.visible ? rowState.width + 8 : 0) - 8
                text: rowItem.finishedRow ? root.ago(rowItem.row.at) : root.detailText(rowItem.row)
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: rowItem.row.state === "error" ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
            }
        }
        Rectangle { // A stopped one's progress, along its foot
            visible: rowItem.stopped && (rowItem.row.progress ?? -1) > 0
            anchors { left: parent.left; leftMargin: 18; right: parent.right; rightMargin: 18; bottom: parent.bottom; bottomMargin: 2 }
            height: 2; radius: 1
            color: Appearance.ink(0.06)
            Rectangle {
                width: parent.width * Math.min(1, rowItem.row.progress ?? 0)
                height: parent.height; radius: parent.radius
                color: rowItem.tint
            }
        }
        Row {
            id: rowSide
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 2 // Joined: one split capsule
            ActionButton { id: rowAction; visible: !rowItem.finishedRow && act !== null; row: rowItem.row; joinRight: rowRemove.visible }
            CapsuleButton {
                id: rowPlay
                visible: rowItem.finishedRow && !!rowItem.game?.launchCommand
                joinRight: true
                symbol: "play_arrow"
                label: Translation.tr("Play")
                lit: true
                colour: root.readyColour
                onClicked: {
                    GameLauncherService.launchGame(rowItem.game, GameLauncherService.lastLaunchOption[rowItem.game.id] ?? -1);
                    GlobalStates.gameLauncherOpen = false;
                }
            }
            RemoveButton { id: rowRemove; visible: !rowItem.finishedRow && removable; row: rowItem.row; joinLeft: rowAction.visible }
            CapsuleButton { // Off the panel (not Steam's: only the launcher's list)
                visible: rowItem.finishedRow
                joinLeft: rowPlay.visible
                symbol: "close"
                danger: true
                tip: Translation.tr("Clear from the list")
                onClicked: GameLauncherService.clearFinishedDownloads([rowItem.row])
            }
        }
    }

    // A row's state as a small pill tinted in its colour (finished: Ready to play, in green)
    component StateChip: Rectangle {
        id: chip
        property var row: null
        property bool ready: false
        readonly property string word: ready ? Translation.tr("Ready to play") : row ? root.stateWord(row) : ""
        readonly property color colour: ready ? root.readyColour : row ? root.stateColour(row) : Appearance.colors.colPrimary
        visible: word !== ""
        width: visible ? chipText.implicitWidth + 16 : 0; height: 22
        radius: height / 2
        color: ColorUtils.transparentize(chip.colour, 0.78)
        StyledText {
            id: chipText
            anchors.centerIn: parent
            text: chip.word
            font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.DemiBold
            color: ColorUtils.mix(chip.colour, Appearance.colors.colInk, 0.75)
        }
    }

    // A dark piece of the banner's facts capsule: round only at its ends
    component BannerPiece: Rectangle {
        property bool first: false
        property bool last: false
        height: 28
        topLeftRadius: first ? height / 2 : 5; bottomLeftRadius: first ? height / 2 : 5
        topRightRadius: last ? height / 2 : 5; bottomRightRadius: last ? height / 2 : 5
        color: ColorUtils.transparentize("black", 0.5)
    }

    // Pause, resume, download now or try again (root.actionFor): worded in a row, round on the banner; tinted with a
    // solid disc when it starts something (in the second colour for a stopped one)
    component ActionButton: CapsuleButton {
        property var row: null
        property bool worded: true
        readonly property var act: root.actionFor(row)
        visible: act !== null
        enabled: !root.busy(row?.appid)
        lit: act?.primary ?? false
        colour: row ? root.stateColour(row) : Appearance.colors.colPrimary
        symbol: enabled ? act?.icon ?? "" : "more_horiz"
        label: worded ? act?.label ?? "" : ""
        tip: (act?.tip ?? "") + (root.canControl ? "" : Translation.tr(" (opens Steam)"))
        onClicked: GameLauncherService.controlDownload(act.verb, act.verb === "resume" ? row.appid : undefined)
    }

    // A button piece: plain with its icon on a disc, or tinted in its colour with the disc solid and glowing (lit);
    // dark on the banner's art. Joined on any side (5 px there, round elsewhere), as split capsules and pairs. A lone
    // one without a word is round (on the banner, big: solid in its colour when lit). Red on hover when it removes
    component CapsuleButton: RippleButton {
        id: capsule
        property string symbol
        property string label
        property string tip
        property int size: 30 // Its height
        property bool lit: false
        property bool danger: false
        property bool dark: false // On the banner's art
        property color colour: Appearance.colors.colPrimary
        property bool joinLeft: false
        property bool joinRight: false
        property bool joinTop: false
        property bool joinBottom: false
        readonly property bool worded: label !== ""
        readonly property bool solo: !worded && !(joinLeft || joinRight || joinTop || joinBottom)
        readonly property bool big: solo && size >= 40 // The banner's, in its ring: no disc, the icon large
        readonly property real round: Math.min(width, height) / 2 // A tall narrow end (the banner's ↗ alone) too: more than that and none is drawn
        readonly property real tl: joinLeft || joinTop ? 5 : round
        readonly property real tr: joinRight || joinTop ? 5 : round
        readonly property real bl: joinLeft || joinBottom ? 5 : round
        readonly property real br: joinRight || joinBottom ? 5 : round
        anchors.verticalCenter: parent?.verticalCenter
        implicitHeight: size
        implicitWidth: worded ? capsuleRow.implicitWidth + 16 : solo ? size : size + 4
        padding: 0
        horizontalPadding: 0 // The style adds 2 to padding at the sides
        buttonRadius: round
        buttonRadiusTopLeft: tl; buttonRadiusTopRight: tr
        buttonRadiusBottomLeft: bl; buttonRadiusBottomRight: br
        colBackground: "transparent" // The piece draws it
        colBackgroundHover: "transparent"
        colRipple: danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.7) : ColorUtils.transparentize(lit ? colour : Appearance.colors.colOnLayer3, 0.8)
        contentItem: Item {
            Rectangle { // The glow, round and lit (in use)
                anchors.centerIn: parent
                visible: capsule.big && capsule.lit
                width: parent.width + 6; height: width; radius: width / 2
                color: ColorUtils.transparentize(capsule.colour, 0.8)
            }
            Rectangle { // The piece
                anchors.fill: parent
                topLeftRadius: capsule.tl; topRightRadius: capsule.tr
                bottomLeftRadius: capsule.bl; bottomRightRadius: capsule.br
                color: capsule.big && capsule.dark ? ColorUtils.transparentize("white", capsule.hovered ? 0.72 : 0.8) // In the ring's dark capsule
                    : capsule.dark ? ColorUtils.transparentize("black", capsule.hovered ? 0.3 : 0.45)
                    : capsule.big && capsule.lit ? capsule.colour
                    : capsule.lit ? ColorUtils.transparentize(capsule.colour, capsule.hovered ? 0.72 : 0.8)
                    : capsule.danger && capsule.hovered ? ColorUtils.transparentize(Appearance.colors.colError, 0.8)
                    : Appearance.ink(capsule.down ? 0.12 : capsule.hovered ? 0.08 : 0.045)
                border { width: capsule.lit || capsule.dark ? 0 : 1; color: Appearance.ink(0.08) }
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            Row {
                id: capsuleRow
                x: capsule.worded ? 4 : (parent.width - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Item { // The icon on its disc (solid with a glow when lit)
                    anchors.verticalCenter: parent.verticalCenter
                    width: capsule.big ? icon.implicitWidth : 22; height: width
                    Rectangle {
                        anchors.centerIn: parent
                        visible: capsule.lit && !capsule.big
                        width: 27; height: 27; radius: width / 2
                        color: ColorUtils.transparentize(capsule.colour, 0.8)
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: !capsule.big
                        radius: width / 2
                        color: capsule.lit ? capsule.colour : capsule.dark ? "transparent" : Appearance.ink(0.08)
                    }
                    MaterialSymbol {
                        id: icon
                        anchors.centerIn: parent
                        text: capsule.symbol
                        iconSize: capsule.big ? Math.round(capsule.size * 0.45) : 14
                        fill: 1
                        color: capsule.lit ? Appearance.colors.colOnPrimary
                            : capsule.danger && capsule.hovered ? Appearance.colors.colError
                            : capsule.dark ? Appearance.colors.colOnArt : Appearance.colors.colOnLayer3
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: capsule.worded
                    rightPadding: 4
                    text: capsule.label
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.Medium
                    color: capsule.lit ? ColorUtils.mix(capsule.colour, Appearance.colors.colInk, 0.75) : Appearance.colors.colOnLayer3
                }
            }
        }
        StyledToolTip { text: capsule.tip; extraVisibleCondition: capsule.tip !== "" && capsule.hovered }
    }

    // Off the queue, as Steam's ✕: updates only (not ones that already wait for the game to be played). An
    // install that isn't finished can't leave: Steam puts it straight back, paused. For the download at the
    // queue's head while the queue is paused, the rest then go again (as Steam does)
    component RemoveButton: CapsuleButton {
        property var row: null
        property bool headOfQueue: false
        readonly property bool removable: !(row?.installing ?? true)
            && ["downloading", "queued", "scheduled", "paused", "error", "suspended"].includes(row?.state ?? "")
        visible: removable
        enabled: !root.busy(row?.appid)
        symbol: "close"
        danger: true
        tip: Translation.tr("Remove from the queue") + (root.canControl ? "" : Translation.tr(" (opens Steam)"))
        onClicked: GameLauncherService.controlDownload(headOfQueue && root.feed.queuePaused ? "remove-and-resume" : "remove", row.appid)
    }

    // The last minute's speed (the banner's foot): a smooth line with a soft fill under it and a lit dot at now, drawn to its
    // bottom edge (the bar's line runs along it). Redrawn only when a new sample comes in or it's resized
    component SpeedGraph: Canvas {
        property var samples: []
        property color colour: Appearance.colors.colPrimary
        onSamplesChanged: requestPaint()
        onWidthChanged: requestPaint()
        onColourChanged: requestPaint()
        renderStrategy: Canvas.Cooperative
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const n = samples.length;
            if (n < 2) return;
            const max = Math.max(...samples) || 1;
            const w = width - 6, top = 6, h = height - top - 1;
            const x = i => i * w / (n - 1);
            const y = v => top + h - (v / max) * h;
            ctx.beginPath();
            ctx.moveTo(0, y(samples[0]));
            for (let i = 1; i < n; i++) { // Smooth: a curve through the samples
                const xm = (x(i - 1) + x(i)) / 2;
                ctx.bezierCurveTo(xm, y(samples[i - 1]), xm, y(samples[i]), x(i), y(samples[i]));
            }
            ctx.lineWidth = 2;
            ctx.strokeStyle = colour;
            ctx.stroke();
            ctx.lineTo(x(n - 1), height);
            ctx.lineTo(0, height);
            ctx.closePath();
            const fill = ctx.createLinearGradient(0, 0, 0, height);
            fill.addColorStop(0, ColorUtils.transparentize(colour, 0.6));
            fill.addColorStop(1, ColorUtils.transparentize(colour, 1));
            ctx.fillStyle = fill;
            ctx.fill();
            const ny = y(samples[n - 1]); // Now: a white dot in a soft ring
            ctx.beginPath();
            ctx.arc(x(n - 1), ny, 6.5, 0, Math.PI * 2);
            ctx.fillStyle = ColorUtils.transparentize(colour, 0.65);
            ctx.fill();
            ctx.beginPath();
            ctx.arc(x(n - 1), ny, 3.2, 0, Math.PI * 2);
            ctx.fillStyle = "white";
            ctx.fill();
        }
    }
}
