import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Widgets

/**
 * Steam's downloads, without Steam's window: a panel growing up out of the launcher (LauncherTopPanel),
 * from the toolbar's download button or a game's Play button while it downloads.
 *  - On top, the download that's going (or the one Steam stopped or holds): a banner of its art, the last
 *    minute's speed drawn along its foot over what's done, its state as a lit chip (S3a). On the right the percentage over the speed, and pause or resume in a ring that fills
 *    as it goes; off the queue and Steam's own page small in the corner.
 *  - Under it, glass capsule rows (L4): Up next numbered in the order Steam takes them (updates that wait for
 *    the game to be played have a clock: they don't come in turn), with when the next one starts, and
 *    Stopped in the theme's second colour, each with "Download now" (Steam's "Move to top", which starts it
 *    and puts the rest after it). Each row's state is a lit chip.
 *  - The ✕ beside an update takes it off the queue, as Steam's: it updates later, or when it's played.
 *  - Then what finished in the last day, with Play. Its ✕ (or the heading's Clear all) takes it off the panel
 *    (GameLauncherService.clearFinishedDownloads), until it finishes again, and its Updated badge goes. A row
 *    opens its game's page.
 * The buttons go through the shell's Millennium plugin in Steam (GameLauncherService.controlDownload), else
 * they open Steam's Downloads page, and a notice says how to get it. From GameLauncherService.steamDownloads
 * (scripts/game-launcher/steam_downloads.py --watch). Esc closes.
 */
LauncherTopPanel {
    id: root
    // The banner on the glass edge; the sections and the drive in one well, rows as glass capsules on it (L4)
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

    readonly property var data: GameLauncherService.steamDownloads
    readonly property var items: GameLauncherService.downloadItems // The feed's, with what was removed here as waiting
    // The banner's: the one downloading (the feed's current: a game's redistributables can run beside it), else the
    // first Steam stopped or holds
    readonly property var featured: items.find(i => i.current) ?? items.find(i => i.state === "downloading")
        ?? items.find(i => ["error", "suspended", "paused"].includes(i.state)) ?? null
    // The sections' rows. Set only when what they show changes: the feed sends a new speed every second while
    // something downloads, and a new list each time would rebuild every row (and reload its cover) with it
    property var upNext: []
    property var stopped: []
    property var finished: []
    function _sections() {
        const set = (key, rows) => { if (JSON.stringify(rows) !== JSON.stringify(root[key])) root[key] = rows; };
        const featuredId = root.featured?.appid;
        // Waiting for a game to be played means nothing for Steam's runtimes and redistributables: those wait out of sight
        set("upNext", items.filter(i => i.appid !== featuredId && ["queued", "scheduled", "waiting"].includes(i.state)
            && (i.state !== "waiting" || root.gameFor(i.appid))));
        set("stopped", items.filter(i => i.appid !== featuredId && ["paused", "error", "suspended", "stopped"].includes(i.state)));
        set("finished", GameLauncherService.finishedDownloads.filter(f => root.gameFor(f.appid))); // Not Steam's runtimes
    }
    onItemsChanged: _sections()
    Connections {
        target: GameLauncherService
        function onFinishedDownloadsChanged() { root._sections(); }
    }
    Component.onCompleted: _sections()
    readonly property bool canControl: GameLauncherService.canControlDownloads
    // Nothing to show: no banner and no rows (Steam's runtimes waiting to be played are left out of Up next)
    readonly property bool empty: featured === null && upNext.length + stopped.length + finished.length === 0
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
    // A row's state, for its lit chip (and the colour it's lit in), and the rest of what's known as text
    function stateWord(row) {
        switch (row.state) {
        case "downloading": return row.installing ? Translation.tr("Installing") : Translation.tr("Updating");
        case "queued": return Translation.tr("Queued");
        case "paused": return Translation.tr("Paused");
        case "error": return Translation.tr("Stopped");
        case "suspended": return data.gameRunning ? Translation.tr("Held while you play") : Translation.tr("Paused");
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
        case "waiting": return Translation.tr("Updates when you play it");
        }
        return amount(row);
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
            return data.gameRunning ? { verb: "resume", icon: "download", label: Translation.tr("Download now"), tip: Translation.tr("Download now, while you play"), primary: true }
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
                readonly property bool steamOff: !(root.data.steamRunning ?? false)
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
                    readonly property bool failed: row?.state === "error"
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

                    SpeedGraph { // The foot (S3a): the last minute's speed drawn over what's done, from the very edge
                        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 1; bottomMargin: 1 }
                        width: Math.max(0, (parent.width - 2) * banner.progress) + 6 // Room for the dot. Not eased: there at once
                        height: 30 // Under the text
                        opacity: 0.9
                        visible: banner.live && (banner.row?.progress ?? -1) >= 0
                        colour: banner.tint
                        samples: root.data.history ?? []
                    }
                    Rectangle { // Its rim, in its colour
                        anchors.fill: parent
                        radius: banner.radius
                        color: "transparent"
                        border { width: 1; color: ColorUtils.transparentize(banner.tint, 0.6) }
                    }

                    Column {
                        anchors { left: parent.left; leftMargin: 22; right: bannerSide.left; rightMargin: 18; verticalCenter: parent.verticalCenter; verticalCenterOffset: -8 }
                        spacing: 4
                        Row {
                            width: parent.width
                            spacing: 10
                            StyledText {
                                id: bannerName
                                width: Math.min(implicitWidth, parent.width - bannerState.width - 10)
                                text: banner.game?.name ?? banner.row?.name ?? ""
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.huge; font.weight: Font.DemiBold
                                color: "white"
                            }
                            StateChip { id: bannerState; anchors.verticalCenter: bannerName.verticalCenter; row: banner.row }
                        }
                        StyledText {
                            width: parent.width
                            text: banner.row ? root.detailText(banner.row) : ""
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: banner.failed ? Appearance.colors.colError : ColorUtils.transparentize("white", 0.2)
                        }
                    }

                    Row { // How far, big, over the speed; then pause or resume in a ring that fills as it goes
                        id: bannerSide
                        anchors { right: parent.right; rightMargin: 44; verticalCenter: parent.verticalCenter }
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
                                    font.pixelSize: 36; font.weight: Font.Bold
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: ({}) // Not Roboto Flex's tuning
                                    color: "white"
                                }
                                StyledText {
                                    anchors.baseline: bannerPercent.baseline
                                    text: "%"
                                    font.pixelSize: 18; font.weight: Font.DemiBold
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: ({})
                                    color: ColorUtils.transparentize("white", 0.3)
                                }
                            }
                            Row {
                                anchors.right: parent.right
                                visible: banner.live && root.data.rate > 0
                                spacing: 4
                                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "south"; iconSize: 13; color: Appearance.colors.colArtAccent }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.size(root.data.rate) + "/s"
                                    font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.Medium
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: ({})
                                    color: ColorUtils.mix(Appearance.colors.colArtAccent, "white", 0.5)
                                }
                            }
                        }
                        Item { // Pause or resume, in a ring that fills as it goes
                            anchors.verticalCenter: parent.verticalCenter
                            width: 62; height: 62
                            visible: root.actionFor(banner.row) !== null // (Not the button's own: it reads hidden while this is)
                            Canvas {
                                anchors.fill: parent
                                readonly property real progress: Math.max(0, banner.progress)
                                readonly property color colour: banner.tint
                                onProgressChanged: requestPaint()
                                onColourChanged: requestPaint()
                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.reset();
                                    const r = width / 2 - 2.5;
                                    ctx.lineWidth = 4;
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
                            ActionButton { id: bannerAction; anchors.centerIn: parent; row: banner.row; size: 48; worded: false }
                        }
                    }
                    Row { // Small in the corner: off the queue, Steam's own page
                        anchors { right: parent.right; top: parent.top; margins: 10 }
                        spacing: 4
                        RemoveButton { row: banner.row; headOfQueue: true; size: 26 }
                        CapsuleButton {
                            size: 26
                            symbol: "open_in_new"
                            tip: Translation.tr("Open Steam's Downloads page")
                            onClicked: GameLauncherService.openDownloads()
                        }
                    }
                }
            }

            // ── Up next, then stopped, then finished, and the drive: all in one well ──
            Item {
                readonly property real pad: 8
                width: parent.width
                height: listColumn.height + pad * 2
                visible: !root.empty // (Not from its children: they all read hidden while it is)
                GlassWell {
                    anchors.fill: parent
                }
                Column {
                    id: listColumn
                    x: parent.pad; y: parent.pad
                    width: parent.width - parent.pad * 2
                    spacing: 4
                    Section { title: Translation.tr("Up next"); rows: root.upNext; ranked: true }
                    Section { title: Translation.tr("Stopped"); rows: root.stopped }
                    Section {
                        title: Translation.tr("Finished today")
                        rows: root.finished
                        finishedRows: true
                        clearable: true
                    }
                    Item { // The foot: Steam's own page while there's no banner (its button is on the banner), the drive
                        width: parent.width
                        height: 40
                        visible: !root.empty
                        CapsuleButton {
                            anchors { left: parent.left; leftMargin: 2 }
                            visible: root.featured === null
                            symbol: "open_in_new"
                            label: Translation.tr("Steam's Downloads")
                            tip: Translation.tr("Open Steam's Downloads page")
                            onClicked: GameLauncherService.openDownloads()
                        }
                        Item { // Room left where Steam installs: each drive once, how full they are
                            id: drive
                            readonly property var drives: {
                                const seen = {};
                                for (const l of GameLauncherService.steamLibraries) seen[`${l.free}:${l.size}`] = l;
                                return Object.values(seen);
                            }
                            readonly property real free: drives.reduce((t, d) => t + d.free, 0)
                            readonly property real total: drives.reduce((t, d) => t + d.size, 0)
                            visible: total > 0
                            anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
                            width: driveRow.implicitWidth + 24; height: 28
                            Rectangle { anchors.fill: parent; radius: height / 2; color: Appearance.ink(0.05); border { width: 1; color: Appearance.ink(0.1) } }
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
                                    text: Translation.tr("%1 free of %2").arg(root.size(drive.free)).arg(root.size(drive.total))
                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: ({}) // Not Roboto Flex's tuning
                                    color: Appearance.colors.colOnLayer0
                                }
                            }
                        }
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

    // A heading and its rows, hidden when there are none
    component Section: Column {
        id: section
        property string title
        property var rows: []
        property bool finishedRows: false
        property bool ranked: false // Up next: numbered in the order Steam takes them
        property bool clearable: false // A "Clear all" by the heading (finished rows)
        width: parent.width
        spacing: 4
        visible: rows.length > 0
        Item {
            width: section.width
            height: 26
            StyledText {
                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                text: section.title
                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                color: Appearance.colors.colPrimary
            }
            RippleButton {
                id: clearAll
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: section.clearable && section.rows.length > 1
                height: 22; implicitWidth: clearLabel.implicitWidth + 16; padding: 0
                buttonRadius: height / 2
                colBackground: "transparent"
                colBackgroundHover: Appearance.ink(0.08)
                onClicked: GameLauncherService.clearFinishedDownloads(section.rows)
                contentItem: StyledText {
                    id: clearLabel
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Translation.tr("Clear all")
                    font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.Medium
                    color: clearAll.hovered ? Appearance.colors.colOnLayer3 : Appearance.colors.colSubtext
                }
            }
        }
        Repeater {
            model: section.rows
            delegate: DownloadRow {
                required property var modelData
                required property int index
                width: section.width
                row: modelData
                finishedRow: section.finishedRows
                // Its place in the queue: the ones waiting to be played don't count (they don't come in turn)
                rank: !section.ranked || modelData.state === "waiting" ? 0
                    : section.rows.slice(0, index + 1).filter(r => r.state !== "waiting").length
                // The first in line: when it starts, after the one downloading
                startsAfter: rank === 1 && root.featured?.state === "downloading" && root.featured.eta >= 0
                    ? Translation.tr("starts after %1, about %2").arg(root.gameFor(root.featured.appid)?.name ?? root.featured.name ?? "").arg(root.duration(root.featured.eta)) : ""
            }
        }
    }

    // A row: a glass capsule (in the theme's second colour while it's stopped), the queue's number or a clock, the
    // cover, the name, its state as a lit chip and the rest; a stopped one's progress along its foot
    component DownloadRow: Item {
        id: rowItem
        property var row: ({})
        property bool finishedRow: false
        property int rank: 0
        property string startsAfter: ""
        readonly property var game: root.gameFor(row.appid)
        readonly property string cover: GameLauncherService.localArt(game, "boxArt")
        readonly property bool stopped: ["paused", "suspended", "stopped", "error"].includes(row.state)
        readonly property bool numbered: rank > 0 || row.state === "waiting"
        readonly property color tint: finishedRow ? root.readyColour : root.stateColour(row)
        height: 48
        Rectangle { // The capsule
            anchors.fill: parent
            radius: 18
            color: rowItem.stopped ? ColorUtils.transparentize(rowItem.tint, rowHover.hovered ? 0.88 : 0.93)
                : Appearance.ink(rowHover.hovered && rowItem.game ? 0.07 : 0.035)
            border { width: 1; color: rowItem.stopped ? ColorUtils.transparentize(rowItem.tint, 0.7) : Appearance.ink(0.08) }
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        HoverHandler { id: rowHover; cursorShape: rowItem.game ? Qt.PointingHandCursor : Qt.ArrowCursor }
        TapHandler { enabled: !!rowItem.game; onTapped: root.openGame(rowItem.game) }

        Item { // Its place in the queue, or a clock for one that waits to be played
            id: rowRank
            visible: rowItem.numbered
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            width: visible ? 30 : 0; height: parent.height
            StyledText {
                anchors { centerIn: parent; horizontalCenterOffset: 3 }
                visible: rowItem.rank > 0
                text: rowItem.rank
                font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.Bold
                font.family: Appearance.font.family.numbers
                font.variableAxes: ({})
                color: rowItem.rank === 1 ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
            MaterialSymbol {
                anchors { centerIn: parent; horizontalCenterOffset: 3 }
                visible: rowItem.rank === 0
                text: "schedule"; iconSize: 17
                color: Appearance.colors.colSubtext
                HoverHandler { id: clockHover }
                StyledToolTip { text: Translation.tr("Updates when you play it, not in turn"); extraVisibleCondition: clockHover.hovered }
            }
        }
        ClippingRectangle { // The cover, else a tile with an icon (Steam's runtimes and Proton have no art)
            id: rowCover
            anchors { left: rowRank.right; leftMargin: rowItem.numbered ? 2 : 10; verticalCenter: parent.verticalCenter }
            width: 26; height: 36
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
                iconSize: 15
                color: Appearance.colors.colPrimary
            }
        }
        Column {
            anchors { left: rowCover.right; leftMargin: 12; right: rowSide.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 2
            StyledText {
                width: parent.width
                text: rowItem.game?.name ?? rowItem.row.name ?? ""
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.Medium
                color: Appearance.colors.colOnLayer3
            }
            Row {
                width: parent.width
                spacing: 6
                StateChip { id: rowState; row: rowItem.finishedRow ? null : rowItem.row; ready: rowItem.finishedRow }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - (rowState.visible ? rowState.width + 6 : 0)
                    text: rowItem.finishedRow ? root.ago(rowItem.row.at)
                        : [root.detailText(rowItem.row), rowItem.startsAfter].filter(t => t).join("  ·  ")
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: rowItem.row.state === "error" ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                }
            }
        }
        Rectangle { // A stopped one's progress, along its foot
            visible: rowItem.stopped && (rowItem.row.progress ?? -1) > 0
            anchors { left: rowCover.right; leftMargin: 12; bottom: parent.bottom; bottomMargin: 5 }
            width: 300; height: 3; radius: 1.5
            color: Appearance.ink(0.08)
            Rectangle {
                width: parent.width * Math.min(1, rowItem.row.progress ?? 0)
                height: parent.height; radius: parent.radius
                color: rowItem.tint
            }
        }
        Row {
            id: rowSide
            anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
            spacing: 6
            ActionButton { visible: !rowItem.finishedRow && act !== null; row: rowItem.row } // First, as the banner's
            CapsuleButton {
                visible: rowItem.finishedRow && !!rowItem.game?.launchCommand
                symbol: "play_arrow"
                label: Translation.tr("Play")
                lit: true
                onClicked: {
                    GameLauncherService.launchGame(rowItem.game, GameLauncherService.lastLaunchOption[rowItem.game.id] ?? -1);
                    GlobalStates.gameLauncherOpen = false;
                }
            }
            RemoveButton { visible: !rowItem.finishedRow && removable; row: rowItem.row }
            CapsuleButton { // Off the panel (not Steam's: only the launcher's list)
                visible: rowItem.finishedRow
                symbol: "close"
                danger: true
                tip: Translation.tr("Clear from the list")
                onClicked: GameLauncherService.clearFinishedDownloads([rowItem.row])
            }
        }
    }

    // A row's state as a small lit chip in its colour (finished: Ready, in green)
    component StateChip: Item {
        id: chip
        property var row: null
        property bool ready: false
        readonly property string word: ready ? Translation.tr("Ready to play") : row ? root.stateWord(row) : ""
        readonly property color colour: ready ? root.readyColour : row ? root.stateColour(row) : Appearance.colors.colPrimary
        visible: word !== ""
        width: visible ? chipText.implicitWidth + 16 : 0; height: 20
        LitCapsule { anchors.fill: parent; colour: chip.colour; strength: 1.6 }
        StyledText {
            id: chipText
            anchors.centerIn: parent
            text: chip.word
            font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.DemiBold
            color: ColorUtils.mix(chip.colour, Appearance.colors.colInk, 0.5)
        }
    }

    // Pause, resume, download now or try again (root.actionFor): worded in a row, round on the banner; lit when it
    // starts something (in the second colour for a stopped one)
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

    // A capsule button: glass, or lit in its colour; round without a word; red on hover when it removes
    component CapsuleButton: RippleButton {
        id: capsule
        property string symbol
        property string label
        property string tip
        property int size: 30 // Its height (round without a word)
        property bool lit: false
        property bool danger: false
        property color colour: Appearance.colors.colPrimary
        anchors.verticalCenter: parent?.verticalCenter
        implicitHeight: size
        implicitWidth: label !== "" ? capsuleRow.implicitWidth + 26 : implicitHeight
        padding: 0
        buttonRadius: height / 2
        colBackground: lit ? "transparent" : Appearance.ink(0.05)
        colBackgroundHover: lit ? ColorUtils.transparentize(colour, 0.88)
            : danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.8) : Appearance.ink(0.1)
        colRipple: danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.7) : ColorUtils.transparentize(lit ? colour : Appearance.colors.colOnLayer3, 0.8)
        contentItem: Item {
            Rectangle { // The glass one's rim
                anchors.fill: parent
                visible: !capsule.lit
                radius: height / 2
                color: "transparent"
                border { width: 1; color: Appearance.ink(0.1) }
            }
            LitCapsule { anchors.fill: parent; visible: capsule.lit; colour: capsule.colour; strength: capsule.hovered ? 2.2 : 1.8 }
            Row {
                id: capsuleRow
                anchors.centerIn: parent
                spacing: 5
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: capsule.symbol
                    iconSize: capsule.size >= 40 ? Math.round(capsule.size * 0.45) : capsule.size <= 26 ? 14 : 17
                    fill: 1
                    color: capsule.lit ? ColorUtils.mix(capsule.colour, Appearance.colors.colInk, 0.4)
                        : capsule.danger && capsule.hovered ? Appearance.colors.colError : Appearance.colors.colOnLayer3
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: capsule.label !== ""
                    text: capsule.label
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: capsule.lit ? Font.DemiBold : Font.Medium
                    color: capsule.lit ? ColorUtils.mix(capsule.colour, Appearance.colors.colInk, 0.5) : Appearance.colors.colOnLayer3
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
        onClicked: GameLauncherService.controlDownload(headOfQueue && root.data.queuePaused ? "remove-and-resume" : "remove", row.appid)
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
