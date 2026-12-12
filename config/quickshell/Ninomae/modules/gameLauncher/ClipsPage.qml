import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

/**
 * The Screenshots sheet's Clips page: the game's saved gameplay clips (services/GameClips.qml puts them
 * in <clips folder>/<game>/), newest first (scripts/clips/list_clips.py lists them and makes the thumbnails, cached).
 * It opens on the newest, large and paused (as the Screenshots page's X1a): as tall as the room, when it was saved and
 * its size as chips and its actions as round glass buttons in its corner (trim, copy, open, back up, Trash), and along
 * its foot play and a lit seek capsule (the time gone on its fill, the time left at its end), all while it's paused or
 * pointed at (or trimming); the other clips as a list in a well on its right (GlassWell; D3: a thumb, when it was
 * saved, its length and size, the one shown lit). There's no grid any more.
 * Keys (from ScreenshotsPanel.handleKey): Space plays/pauses, ←/→ jump 5 s, Page Up/Down go to the previous/next
 * clip; Esc leaves trimming, else closes.
 * Delete (twice) is the panel's: ScreenshotsPanel.requestTrash asks before trashCurrent.
 *
 * Trim (T, or its scissors on the video): [ and ] mark where it starts and ends at the playhead, it loops
 * in that part, and Save makes it a new clip (scripts/clips/export_clip.py; the original is kept).
 * Copy (Ctrl+C, or its button on the video) puts the clip on the clipboard as a
 * file, to paste into Discord or a file manager, as the screenshots' copy does.
 */
Item {
    id: root
    required property var game
    property bool active: false // The page is showing (the sheet is open on it)

    property var clips: [] // [{ path, time, duration, width, height, size, thumb }], newest first
    readonly property bool loading: lister.running && clips.length === 0
    property int playerIndex: -1
    property bool trashArmed: false // The panel's: Trash asked once
    signal trashRequested()
    // Opening (and back on the page) lands on the newest, paused
    property bool _playOnLoad: true // A clip picked plays; the one it opens on waits
    function _openNewest() {
        if (clips.length === 0 || playerIndex >= 0) return;
        _playOnLoad = false;
        playerIndex = 0;
    }
    function play(index) { _playOnLoad = true; playerIndex = index; }
    readonly property bool viewing: playerIndex >= 0 && playerIndex < clips.length
    readonly property var current: viewing ? clips[playerIndex] : null
    readonly property string folder: GameClips.folderFor(game?.name ?? "")
    // How to get clips, for the empty page: what's missing for them, else the key and how much it keeps
    readonly property string missing: !GameClips.available ? Translation.tr("Install gpu-screen-recorder to record clips")
        : !(Config.options.gameLauncher.clipsEnabled ?? false) ? Translation.tr("Turn on clips in Settings → Captures") : ""
    readonly property string keeps: GameClips.seconds >= 60
        ? (GameClips.seconds === 60 ? Translation.tr("minute") : Translation.tr("%1 minutes").arg(GameClips.seconds / 60))
        : Translation.tr("%1 seconds").arg(GameClips.seconds)
    // The player (videoLoader), or a stopped stand-in while none is loaded, so everything can use it as is
    readonly property var video: videoLoader.item ?? idleVideo
    QtObject {
        id: idleVideo
        property real position: 0
        property real duration: 0
        readonly property int playbackState: MediaPlayer.StoppedState
        function play() {}
        function pause() {}
        function stop() {}
    }

    onActiveChanged: { // Leaving the player unloads it
        if (!active) { playerIndex = -1; return; }
        _openNewest();
        refresh();
    }
    // What was found for it last time (GameLauncherService.clipsCache): opens filled in, looks again behind that
    onGameChanged: { clips = GameLauncherService.clipsCache[game?.id ?? ""] ?? []; playerIndex = -1; if (active) { _openNewest(); refresh(); } }
    Component.onCompleted: clips = GameLauncherService.clipsCache[game?.id ?? ""] ?? []
    function refresh() {
        if (!game?.name) return;
        lister.running = false;
        lister.running = true;
    }
    Process {
        id: lister
        command: ["python3", "-I", Quickshell.shellPath("scripts/clips/list_clips.py"), root.folder,
                  `${GameLauncherService.cacheDir}/clip-thumbs`]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = text.split("\n").map(l => l.split("\t")).filter(f => f.length >= 7).map(f => ({
                    time: parseFloat(f[0]), duration: parseFloat(f[1]), width: parseInt(f[2]), height: parseInt(f[3]),
                    size: parseInt(f[4]), thumb: f[5], path: f.slice(6).join("\t")
                }));
                if (root.game?.id) GameLauncherService.clipsCache[root.game.id] = list;
                if (JSON.stringify(list) === JSON.stringify(root.clips)) return; // Unchanged: the grid isn't rebuilt
                // Stay on the one playing, or go to one just made (a trim)
                const cur = root._openAfterRefresh || (root.current?.path ?? "");
                root._openAfterRefresh = "";
                root.clips = list;
                if (cur !== "") root.playerIndex = Math.max(0, list.findIndex(c => c.path === cur));
                else if (root.active) root._openNewest();
            }
        }
    }

    // ── Actions ──
    function openFolder() { Quickshell.execDetached(["sh", "-c", 'mkdir -p -- "$1" && xdg-open "$1"', "open-folder", folder]); }
    function openExternally() { if (current) { root.video.pause(); Quickshell.execDetached(["xdg-open", current.path]); } }
    function trashCurrent() {
        if (!current) return;
        const i = playerIndex, path = current.path;
        root.video.stop();
        Quickshell.execDetached(["gio", "trash", "--", path]);
        clips = clips.filter(c => c.path !== path);
        if (game?.id) GameLauncherService.clipsCache[game.id] = clips; // Or it'd show again next time, for a moment
        playerIndex = clips.length === 0 ? -1 : Math.min(i, clips.length - 1);
    }
    function togglePlay() {
        if (root.video.playbackState === MediaPlayer.PlayingState) root.video.pause();
        else {
            if (root.video.duration > 0 && root.video.position >= root.video.duration - 50) root.video.position = 0; // Ended: from the start
            root.video.play();
        }
    }
    function seekBy(ms) { root.video.position = Math.max(0, Math.min(root.video.duration, root.video.position + ms)); }

    // ── Trim ──
    // Trimming: the part between trimStart and trimEnd (ms) is what Save keeps
    property bool trimming: false
    property real trimStart: 0
    property real trimEnd: 0
    readonly property real clipLength: root.video.duration > 0 ? root.video.duration : (current?.duration ?? 0) * 1000
    readonly property bool hasRange: trimming && (trimStart > 50 || trimEnd < clipLength - 50)
    function toggleTrim() {
        if (!current || exportKind !== "") return;
        trimming = !trimming;
        if (trimming) { trimStart = 0; trimEnd = clipLength; }
    }
    function markStart() { if (!trimming) toggleTrim(); trimStart = Math.max(0, Math.min(root.video.position, trimEnd - 500)); }
    function markEnd() { if (!trimming) toggleTrim(); trimEnd = Math.min(clipLength, Math.max(root.video.position, trimStart + 500)); }
    Connections { // While trimming, playing loops in the part kept
        target: root.video
        function onPositionChanged() {
            if (root.trimming && root.video.playbackState === MediaPlayer.PlayingState
                && (root.video.position >= root.trimEnd || root.video.position < root.trimStart - 250))
                root.video.position = root.trimStart;
        }
    }

    // Made by GameClips, so closing the launcher doesn't stop one halfway; this page shows how it's going
    readonly property string exportKind: GameClips.exportKind // "trim" while one is being made
    readonly property real exportProgress: GameClips.exportProgress
    property string _openAfterRefresh: ""
    Binding { target: GameClips; property: "pageOpen"; value: root.active } // It notifies only when no page shows it
    // What the last one made says, for a few seconds in the controls card
    property string status: ""
    property bool statusIsError: false
    Timer { id: statusTimer; interval: 5000; onTriggered: root.status = "" }
    function showStatus(text, isError) { status = text; statusIsError = isError; statusTimer.restart(); }
    function exportClip(kind) {
        if (!current || exportKind !== "") return;
        root.video.pause();
        const start = hasRange ? trimStart / 1000 : 0, end = hasRange ? trimEnd / 1000 : clipLength / 1000;
        status = "";
        GameClips.exportClip(kind, current.path, start, end);
    }
    Connections {
        target: GameClips
        function onExportFinished(kind, ok, message, path, bytes) {
            if (!ok) { root.showStatus(message, true); return; }
            root.trimming = false;
            root._openAfterRefresh = path; // The new clip, once the list has it
            root.refresh();
            root.showStatus(Translation.tr("Saved as a new clip"), false);
        }
    }

    // ── Copy: the clip as a file (text/uri-list), what file managers put on the clipboard ──
    property string copiedPath: "" // Its tick (banner) or "Copied" badge (grid) for a moment
    readonly property bool copied: copiedPath !== "" && copiedPath === (current?.path ?? "")
    Timer { id: copiedTimer; interval: 1500; onTriggered: root.copiedPath = "" }
    function copyClip(path) {
        if (!path) return;
        copier.running = false;
        copier.path = path;
        copier.command = ["sh", "-c", 'printf "%s\r\n" "$1" | wl-copy --type text/uri-list', "copy-clip",
                          "file://" + path.split("/").map(encodeURIComponent).join("/")];
        copier.running = true;
    }
    Process {
        id: copier
        property string path
        onExited: exitCode => { if (exitCode === 0) { root.copiedPath = copier.path; copiedTimer.restart(); } }
    }

    // Keys from the sheet. Returns whether it used the key
    function handleKey(key, modifiers) {
        if (key === Qt.Key_C && (modifiers & Qt.ControlModifier)) { if (viewing) copyClip(current.path); return true; }
        if (key === Qt.Key_Escape) {
            if (trimming) { trimming = false; return true; } // Out of trimming first
            return false; // The panel closes
        }
        if (viewing) {
            if (key === Qt.Key_Space) { togglePlay(); return true; }
            if (key === Qt.Key_T) { toggleTrim(); return true; }
            if (key === Qt.Key_BracketLeft) { markStart(); return true; }
            if (key === Qt.Key_BracketRight) { markEnd(); return true; }
            if (key === Qt.Key_Left || key === Qt.Key_Right) { seekBy(key === Qt.Key_Left ? -5000 : 5000); return true; }
            if (key === Qt.Key_PageUp) { play(Math.max(0, playerIndex - 1)); return true; }
            if (key === Qt.Key_PageDown) { play(Math.min(clips.length - 1, playerIndex + 1)); return true; }
            return key === Qt.Key_Up || key === Qt.Key_Down || key === Qt.Key_Return || key === Qt.Key_Enter;
        }
        return false;
    }
    onPlayerIndexChanged: trimming = false // Another clip: its own range

    // ── Labels ──
    function durationLabel(s) {
        const t = Math.max(0, Math.round(s));
        return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, "0")}`;
    }
    function dateLabel(t) {
        if (!(t > 0)) return "";
        const d = new Date(t * 1000), now = new Date();
        const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
        const days = Math.round((day(now) - day(d)) / 86400000);
        const when = days === 0 ? Translation.tr("Today") : days === 1 ? Translation.tr("Yesterday")
            : days > 1 && days < 7 ? d.toLocaleDateString(Qt.locale(), "dddd")
            : d.toLocaleDateString(Qt.locale(), d.getFullYear() === now.getFullYear() ? "MMMM d" : "MMMM d, yyyy");
        return `${when} · ${d.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)}`;
    }
    function sizeLabel(bytes) { return bytes >= 1e9 ? (bytes / 1e9).toFixed(1) + " GB" : Math.round(bytes / 1e6) + " MB"; }

    CaptureEmptyState { // None yet: the page as it will be, waiting
        anchors { fill: parent; topMargin: 12; bottomMargin: 16; leftMargin: 20; rightMargin: 20 }
        visible: root.clips.length === 0
        game: root.game
        loading: root.loading
        icon: "movie"
        title: root.loading ? Translation.tr("Looking for clips…") : Translation.tr("Your first clip goes here")
        before: root.missing || Translation.tr("Press")
        key: root.missing ? "" : GameClips.keyLabel
        after: Translation.tr("while playing to save the last %1").arg(root.keeps)
    }

    // ── Player: the video as tall as the room, play and the seek capsule under it, the other clips two across in a
    //    well on its right, the two centred together (the player keeps all the room the well leaves, moved so the
    //    video centred in it sits beside it) ──
    readonly property real stripGap: 16
    readonly property real stripSpace: clipWell.visible ? clipWell.width + stripGap : 0
    Item {
        id: player
        readonly property real screenWidth: Math.round(Math.min(width, height * aspect))
        readonly property real contentWidth: screenWidth
        readonly property real groupLeft: 20 + (root.width - 40 - contentWidth - root.stripSpace) / 2
        anchors { top: parent.top; topMargin: 12; bottom: parent.bottom; bottomMargin: 16 }
        x: groupLeft + contentWidth / 2 - width / 2
        width: root.width - 40 - root.stripSpace
        visible: root.viewing
        readonly property real aspect: (root.current?.width ?? 0) > 0 && (root.current?.height ?? 0) > 0
            ? Math.max(0.5, Math.min(3, root.current.width / root.current.height)) : 16 / 9
        ClippingRectangle {
            id: screen
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
            width: Math.round(Math.min(parent.width, parent.height * player.aspect))
            height: Math.round(width / player.aspect)
            radius: 20
            color: "black"
            Image { // Its thumbnail until the first frame is up
                anchors.fill: parent
                source: root.current?.thumb ? "file://" + root.current.thumb : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: root.video.position === 0 && root.video.playbackState !== MediaPlayer.PlayingState
            }
            // Made only while a clip is open: the panel opens without building a media player
            Loader {
                id: videoLoader
                anchors.fill: parent
                active: root.viewing
                sourceComponent: Video {
                    source: root.current ? "file://" + root.current.path : ""
                    fillMode: VideoOutput.PreserveAspectFit
                    onSourceChanged: if (source != "" && root._playOnLoad) play() // The one it opens on waits
                    Component.onCompleted: if (source != "" && root._playOnLoad) play()
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.togglePlay()
            }
            HoverHandler { id: screenHover }
            Rectangle { // A shade along its foot for its chips, buttons and controls, while they show
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 150
                opacity: player.overlay ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                gradient: Gradient {
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 1; color: ColorUtils.transparentize("black", 0.4) }
                }
            }
            Rectangle { // Paused or ended: a play mark in the middle
                anchors.centerIn: parent
                width: 64; height: 64
                radius: width / 2
                color: ColorUtils.transparentize("black", 0.45)
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) }
                opacity: root.video.playbackState !== MediaPlayer.PlayingState ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.video.duration > 0 && root.video.position >= root.video.duration - 50 ? "replay" : "play_arrow"
                    fill: 1; iconSize: 34
                    color: "white"
                }
            }
        }
        Rectangle { // A fine rim round it
            anchors.fill: screen
            radius: screen.radius
            color: "transparent"
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.12) }
        }
        // Its chips, buttons and controls: while it's paused, pointed at, or being trimmed (or saved)
        readonly property bool overlay: root.video.playbackState !== MediaPlayer.PlayingState || screenHover.hovered
            || clipActions.hovered || controlsHover.hovered || root.trimming || root.exportKind !== "" || root.status !== ""
        Row { // When it was saved and how big it is: glass chips at its foot
            anchors { left: screen.left; leftMargin: 14; bottom: screen.bottom; bottomMargin: 14 + 40 + 10; right: clipActions.left; rightMargin: 10 }
            spacing: 6
            clip: true
            opacity: player.overlay ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            OverlayChip { icon: "schedule"; text: root.dateLabel(root.current?.time ?? 0) }
            OverlayChip { icon: "save"; text: (root.current?.size ?? 0) > 0 ? root.sizeLabel(root.current.size) : "" }
        }
        Row { // What it can do: round glass buttons in its corner
            id: clipActions
            readonly property bool hovered: actionsHover.hovered
            anchors { right: screen.right; rightMargin: 14; bottom: screen.bottom; bottomMargin: 12 + 40 + 10 }
            spacing: 6
            opacity: player.overlay ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            HoverHandler { id: actionsHover }
            OverlayButton {
                enabled: root.exportKind === ""
                lit: root.trimming
                iconName: "content_cut"; tip: root.trimming ? Translation.tr("Stop trimming (T)") : Translation.tr("Trim (T)")
                onClicked: root.toggleTrim()
            }
            OverlayButton {
                iconName: root.copied ? "check" : "content_copy"
                tip: root.copied ? Translation.tr("Copied") : Translation.tr("Copy clip (Ctrl+C)")
                onClicked: root.copyClip(root.current?.path ?? "")
            }
            OverlayButton {
                iconName: "open_in_new"; tip: Translation.tr("Open in video app")
                onClicked: root.openExternally()
            }
            OverlayButton {
                readonly property string uploadState: GameLauncherService.immichUploadState
                visible: GameLauncherService.immichReady
                enabled: uploadState !== "uploading"
                iconName: ({ uploading: "hourglass_top", done: "check", failed: "error" })[uploadState] ?? "cloud_upload"
                tip: uploadState === "uploading" ? Translation.tr("Uploading to Immich…")
                    : uploadState === "failed" ? Translation.tr("Upload failed") : Translation.tr("Back up to Immich")
                onClicked: GameLauncherService.uploadToImmich([root.current?.path ?? ""], root.game?.name ?? "")
            }
            OverlayButton { // Asked twice (the panel's)
                danger: true
                armed: root.trashArmed
                iconName: root.trashArmed ? "delete_forever" : "delete"
                tip: root.trashArmed ? Translation.tr("Click again to move to Trash") : Translation.tr("Move to Trash (Delete)")
                onClicked: root.trashRequested()
            }
        }
        SheetNavButton {
            anchors { left: screen.left; leftMargin: 10; verticalCenter: screen.verticalCenter }
            iconName: "chevron_left"; enabled: root.playerIndex > 0
            onClicked: root.play(root.playerIndex - 1)
        }
        SheetNavButton {
            anchors { right: screen.right; rightMargin: 10; verticalCenter: screen.verticalCenter }
            iconName: "chevron_right"; enabled: root.playerIndex < root.clips.length - 1
            onClicked: root.play(root.playerIndex + 1)
        }
    }
    // Play/pause and where it is: a round lit button and a lit seek capsule along the video's foot, then what's being
    // made, what was just made or the trim controls. With its chips and buttons (player.overlay)
    Item {
        id: controls
        x: player.x + screen.x + 14
        y: player.y + screen.y + screen.height - height - 14
        width: screen.width - 28
        height: 40
        visible: root.viewing && opacity > 0
        opacity: player.overlay ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        HoverHandler { id: controlsHover }
        RippleButton {
            id: playButton
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            implicitWidth: 40; implicitHeight: 40
            buttonRadius: height / 2
            padding: 0
            focusPolicy: Qt.NoFocus
            colBackground: "transparent"
            colBackgroundHover: "transparent"
            colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
            onClicked: root.togglePlay()
            contentItem: Item {
                LitCapsule { anchors.fill: parent; strength: playButton.hovered ? 2.6 : 2.2 }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.video.playbackState === MediaPlayer.PlayingState ? "pause" : "play_arrow"
                    fill: 1; iconSize: 22
                    color: Appearance.colors.colPrimary
                }
            }
        }
        Item { // The seek: a lit capsule, the time gone on its fill, the time left at its end. Drag or click to seek
            id: seek
            anchors { left: playButton.right; leftMargin: 8; right: chips.left; rightMargin: chips.width > 0 ? 10 : 0; verticalCenter: parent.verticalCenter }
            height: 32
            // As a slider's, for the trim range over it
            readonly property real handleMargins: 0
            readonly property real effectiveDraggingWidth: width
            readonly property real trackWidth: height
            readonly property real trackRadius: height / 2
            readonly property real fraction: root.video.duration > 0 ? root.video.position / root.video.duration : 0
            // Trimming, the fill and the times are the kept part's: the fill from its start, the time left to its end
            // (from the bar's start, both sat under the part cut away, and the time left went to the clip's end)
            readonly property bool inRange: root.trimming && root.clipLength > 0
            readonly property real fromX: inRange ? root.trimStart / root.clipLength * width : 0
            readonly property real toX: inRange ? root.trimEnd / root.clipLength * width : width
            readonly property real keptWidth: toX - fromX
            readonly property real untilMs: root.trimming ? root.trimEnd : root.clipLength
            // Room for both times in it, else neither (a short part: the trim chips beside it say where and how long)
            readonly property bool timesFit: keptWidth >= timeGone.implicitWidth + timeLeft.implicitWidth + 40
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Appearance.ink(seekArea.containsMouse ? 0.08 : 0.05)
                border { width: 1; color: Appearance.ink(0.1) }
            }
            Rectangle {
                x: seek.fromX
                width: Math.min(seek.keptWidth, Math.max(seek.timesFit ? timeGone.implicitWidth + 24 : height, seek.width * seek.fraction - seek.fromX))
                height: seek.height
                radius: height / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    // The time on it is white: a light theme's fill is strong all along
                    GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, Appearance.m3colors.darkmode ? 0.6 : 0.15) }
                    GradientStop { position: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.15) }
                }
                EdgeLight {
                    anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
                    strength: 0.45
                }
            }
            StyledText {
                id: timeGone
                visible: seek.timesFit
                x: seek.fromX + 12
                anchors.verticalCenter: parent.verticalCenter
                text: root.durationLabel(root.video.position / 1000)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.features: { "tnum": 1 } // Digits keep their width as it counts
                font.weight: Font.DemiBold
                color: "white"
            }
            StyledText {
                id: timeLeft
                visible: seek.timesFit
                anchors { right: parent.right; rightMargin: 12 + seek.width - seek.toX; verticalCenter: parent.verticalCenter }
                text: "-" + root.durationLabel(Math.max(0, seek.untilMs - root.video.position) / 1000)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.features: { "tnum": 1 }
                color: Appearance.colors.colSubtext
            }
            MouseArea {
                id: seekArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true
                function seekTo(x) { if (root.video.duration > 0) root.video.position = Math.max(0, Math.min(1, x / width)) * root.video.duration; }
                onPressed: event => seekTo(event.x)
                onPositionChanged: event => { if (pressed) seekTo(event.x); }
            }
        }
        // Trimming: the parts cut away dimmed, the part kept framed between two grips to drag. Dragging one
        // pauses and scrubs the video to it, so the cut lands on the frame you see; the rest of the bar
        // still seeks
        Item {
            id: range
            visible: root.trimming && root.clipLength > 0
            anchors.fill: parent
            readonly property real startX: xOf(root.trimStart)
            readonly property real endX: xOf(root.trimEnd)
            function xOf(ms) { return seek.x + seek.handleMargins + ms / root.clipLength * seek.effectiveDraggingWidth; }
            function msAt(x) { return Math.max(0, Math.min(root.clipLength, (x - seek.x - seek.handleMargins) / seek.effectiveDraggingWidth * root.clipLength)); }
            component CutAway: Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: seek.trackWidth
                color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.3)
            }
            CutAway {
                x: seek.x; width: root.trimStart > 0 ? range.startX - x : 0 // None until that end moves
                topLeftRadius: seek.trackRadius; bottomLeftRadius: seek.trackRadius
            }
            CutAway {
                x: range.endX; width: root.trimEnd < root.clipLength ? seek.x + seek.width - x : 0
                topRightRadius: seek.trackRadius; bottomRightRadius: seek.trackRadius
            }
            Rectangle { // The frame round the part kept
                x: range.startX; width: Math.max(0, range.endX - x)
                anchors.verticalCenter: parent.verticalCenter
                height: seek.trackWidth + 8
                radius: seek.trackRadius + 2
                color: "transparent"
                border { width: 2; color: Appearance.colors.colPrimary }
            }
            TrimHandle { isEnd: false }
            TrimHandle { isEnd: true }
        }
        // Right side: what's being made, what was just made, or the trim controls (the clip's details are on it)
        Item {
            id: chips
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            implicitWidth: root.exportKind !== "" ? progressRow.implicitWidth : root.status !== "" ? statusChip.implicitWidth
                : root.trimming ? trimRow.implicitWidth : 0
            implicitHeight: 28
            width: implicitWidth; height: implicitHeight
            Row { // Being made
                id: progressRow
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: root.exportKind !== ""
                spacing: 8
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Translation.tr("Saving trim…") + `  ${Math.round(root.exportProgress * 100)}%`
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.features: { "tnum": 1 }
                    color: Appearance.colors.colOnLayer1
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 110; height: 6; radius: 3
                    color: Appearance.colors.colLayer4
                    Rectangle {
                        width: parent.width * root.exportProgress; height: parent.height; radius: 3
                        color: Appearance.colors.colPrimary
                        Behavior on width { NumberAnimation { duration: 200 } }
                    }
                }
            }
            Rectangle { // Just made (or why it couldn't be)
                id: statusChip
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: root.exportKind === "" && root.status !== ""
                implicitWidth: statusRow.implicitWidth + 16
                implicitHeight: 28
                radius: Appearance.rounding.chip
                color: root.statusIsError ? Appearance.colors.colErrorContainer : Appearance.colors.colPrimary
                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 5
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.statusIsError ? "error" : "check"; iconSize: 15
                        color: root.statusIsError ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnPrimary
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.status
                        width: Math.min(implicitWidth, 320); elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.Medium
                        color: root.statusIsError ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnPrimary
                    }
                }
            }
            Row { // Trimming: set each end at the playhead, then save
                id: trimRow
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: root.exportKind === "" && root.status === "" && root.trimming
                spacing: 6
                ChipButton {
                    chipIcon: "first_page"; label: root.durationLabel(root.trimStart / 1000)
                    tip: Translation.tr("Start here ( [ )")
                    onClicked: root.markStart()
                }
                ChipButton {
                    chipIcon: "last_page"; label: root.durationLabel(root.trimEnd / 1000)
                    tip: Translation.tr("End here ( ] )")
                    onClicked: root.markEnd()
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Translation.tr("%1 s").arg(Math.round((root.trimEnd - root.trimStart) / 1000))
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
                ChipButton {
                    accent: true
                    enabled: root.hasRange
                    chipIcon: "content_cut"; label: Translation.tr("Save")
                    tip: Translation.tr("Save this part as a new clip (the original stays)")
                    onClicked: root.exportClip("trim")
                }
            }
        }
    }

    // The other clips as a list in a well beside it, as tall as the room: each a thumb, when it was saved, its length
    // and size; the one shown lit, kept in sight
    GlassWell {
        id: clipWell
        visible: root.viewing && root.clips.length > 1
        readonly property real room: root.height - 12 - 16
        x: player.groupLeft + player.contentWidth + root.stripGap
        y: 12
        width: 344
        height: room // The full height, however many there are
        radius: 22
        ListView {
            id: clipList
            anchors { fill: parent; margins: 8 }
            spacing: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.viewing ? root.clips : [] // Built only while one plays
            currentIndex: root.playerIndex
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            layer.enabled: !(atYBeginning && atYEnd)
            layer.effect: ScrollFadeMask { topActive: !clipList.atYBeginning; bottomActive: !clipList.atYEnd }
            delegate: ListRow {
                id: clipRow
                required property var modelData
                required property int index
                width: clipList.width
                selected: index === root.playerIndex
                title: root.dateLabel(modelData.time ?? 0)
                detail: [root.durationLabel(modelData.duration ?? 0), (modelData.size ?? 0) > 0 ? root.sizeLabel(modelData.size) : ""]
                    .filter(t => t).join(" · ")
                onClicked: root.play(index)
                ClipTile {
                    anchors.fill: parent
                    clipData: clipRow.modelData
                    current: clipRow.selected || clipRow.hovered
                    onClicked: root.play(clipRow.index)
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

    // ── Pieces ──
    // A detail on the video: a glass chip (hidden without text)
    component OverlayChip: Rectangle {
        id: oc
        property string icon
        property string text
        visible: text !== ""
        width: ocRow.implicitWidth + 20
        height: 26
        radius: height / 2
        color: ColorUtils.transparentize("black", 0.45)
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) }
        Row {
            id: ocRow
            anchors.centerIn: parent
            spacing: 5
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: oc.icon; iconSize: 14; color: Appearance.colors.colArtAccent }
            StyledText { anchors.verticalCenter: parent.verticalCenter; text: oc.text; font.pixelSize: Appearance.font.pixelSize.smaller; color: "white" }
        }
    }
    // An action on the video: a round glass button; lit while on (trimming), red for Trash (solid once it's armed)
    component OverlayButton: RippleButton {
        id: ob
        property string iconName
        property string tip
        property bool lit: false
        property bool danger: false
        property bool armed: false
        width: 36; height: 36
        padding: 0
        buttonRadius: height / 2
        opacity: enabled ? 1 : 0.5
        colBackground: armed ? Appearance.colors.colError : lit ? "transparent" : ColorUtils.transparentize("black", 0.45)
        colBackgroundHover: armed ? Appearance.colors.colError : lit ? "transparent"
            : danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.6) : ColorUtils.transparentize("black", 0.25)
        colRipple: Qt.rgba(1, 1, 1, 0.2)
        focusPolicy: Qt.NoFocus // The page keeps the keys
        contentItem: Item {
            LitCapsule { visible: ob.lit; anchors.fill: parent; strength: 2.2 }
            Rectangle { visible: !ob.lit; anchors.fill: parent; radius: height / 2; color: "transparent"; border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) } }
            MaterialSymbol {
                anchors.centerIn: parent
                text: ob.iconName
                iconSize: 17
                fill: ob.lit ? 1 : 0
                color: ob.armed ? Appearance.colors.colOnError : ob.lit ? Appearance.colors.colArtAccent : ob.danger ? Appearance.colors.colArtError : "white"
            }
        }
        StyledToolTip { text: ob.tip }
    }
    // A clip's thumb in the list: rounded, how long it is in its corner, dimmed unless it's the one shown or pointed at
    // (then an accent ring)
    component ClipTile: Item {
        id: tile
        property var clipData
        property bool current: false
        signal clicked()
        readonly property bool hovered: tileMa.containsMouse
        ClippingRectangle {
            id: frame
            anchors.fill: parent
            radius: 12
            color: Appearance.colors.colLayer1
            Image {
                id: thumb
                anchors.fill: parent
                source: tile.clipData?.thumb ? "file://" + tile.clipData.thumb : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 192
                opacity: status !== Image.Ready ? 0 : tile.current || tile.hovered ? 1 : 0.5
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
            Rectangle { // A faint edge, so dark clips don't melt into the panel
                anchors.fill: parent
                radius: frame.radius
                color: "transparent"
                border.width: 1
                border.color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.88)
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: thumb.status !== Image.Ready
                text: "movie"
                iconSize: 18
                color: Appearance.colors.colSubtext
            }
            Rectangle { // How long it is
                anchors { right: parent.right; bottom: parent.bottom; margins: 4 }
                implicitWidth: lengthRow.implicitWidth + 10
                implicitHeight: 20
                radius: height / 2
                color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.25)
                Row {
                    id: lengthRow
                    anchors.centerIn: parent
                    spacing: 2
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "play_arrow"; fill: 1; iconSize: 12; color: Appearance.colors.colOnLayer0 }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.durationLabel(tile.clipData?.duration ?? 0)
                        font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
        }
        Rectangle { // The ring
            anchors.fill: parent
            radius: frame.radius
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

    // One end of the trim range on the seek bar: a grip on the frame's edge to drag (wider hit area than it looks)
    component TrimHandle: Item {
        id: th
        property bool isEnd: false
        readonly property real ms: isEnd ? root.trimEnd : root.trimStart
        readonly property bool engaged: thMa.containsMouse || thMa.pressed
        x: range.xOf(ms) - width / 2
        width: 20; height: parent.height
        Rectangle {
            anchors.centerIn: parent
            width: th.engaged ? 10 : 8; height: seek.trackWidth + (th.engaged ? 14 : 10)
            radius: Appearance.rounding.unsharpenmore
            color: Appearance.colors.colPrimary
            Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Rectangle { // Grip line
                anchors.centerIn: parent
                width: 2; height: parent.height * 0.45; radius: 1
                color: Appearance.colors.colOnPrimary
            }
        }
        MouseArea {
            id: thMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.SizeHorCursor
            preventStealing: true
            onPressed: root.video.pause()
            onPositionChanged: mouse => {
                if (!pressed) return;
                const at = range.msAt(mapToItem(range, mouse.x, 0).x);
                if (th.isEnd) root.trimEnd = Math.max(root.trimStart + 500, at);
                else root.trimStart = Math.min(root.trimEnd - 500, at);
                root.video.position = th.ms; // Scrub: the frame where it cuts
            }
        }
    }

    // A chip you can press (the trim controls): neutral, or accent for the action
    component ChipButton: RippleButton {
        id: cb
        property string chipIcon
        property string label
        property string tip: ""
        property bool accent: false
        focusPolicy: Qt.NoFocus // The details page keeps the keys
        implicitWidth: cbRow.implicitWidth + 16
        implicitHeight: 28
        buttonRadius: Appearance.rounding.chip
        opacity: enabled ? 1 : 0.5
        colBackground: accent ? Appearance.colors.colPrimary : Appearance.colors.colLayer4 // On the controls (colLayer3)
        colBackgroundHover: accent ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer4Hover
        colRipple: accent ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer4Active
        contentItem: Item {
            Row {
                id: cbRow
                anchors.centerIn: parent
                spacing: 5
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: cb.chipIcon; iconSize: 15
                    color: cb.accent ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer4
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: cb.label
                    font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.Medium
                    font.features: { "tnum": 1 }
                    color: cb.accent ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer4
                }
            }
        }
        StyledToolTip { text: cb.tip; visible: cb.tip !== "" && cb.hovered }
    }


}
