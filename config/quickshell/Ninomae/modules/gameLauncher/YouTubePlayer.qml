import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

/**
 * A YouTube video played in place (News): yt-dlp finds its streams (the sharpest up to 1080p, then 30 fps over 60, H.264 +
 * AAC, which the GPU decodes), read through a relay here that fetches them in 10 MB pieces (yt_relay.py: as one long
 * download YouTube sends them too slowly to play), and two players play them, the picture and the sound, since YouTube
 * keeps them apart above 360p. The picture leads: after a jump the sound waits and joins it once it plays on, and if they
 * drift apart the sound is put back once, then left to settle. Dragging the seek moves the picture a few times a second.
 * While it plays, GameLauncherService.videoPlaying is set (the game page's particles rest).
 * Until it plays, its thumbnail with a spinner. Along its foot while it's paused or the pointer moves on it, as the clips'
 * player: a lit play button, a lit seek capsule (the time gone on its fill, the time left at its end), the volume
 * (LitSlider, its speaker mutes; kept in Config), full screen and the video on YouTube. Click it to pause or play,
 * double-click for full screen: the picture moves to a window over the whole screen (Esc or the button come back;
 * Space plays/pauses, ←/→ jump 5 s, M mutes). If it can't be played (no yt-dlp, a video that isn't allowed), it says
 * so, with the video on YouTube.
 */
Item {
    id: yt
    required property string url
    property string poster: "" // Its thumbnail, while it's found
    property real startAt: 0 // Where to start (ms): back where it was, made again after scrolling out of view
    property real radius: Appearance.rounding.normal

    property var streams: [] // The picture's and the sound's addresses (one: both in one)
    property string error: ""
    property bool started: false
    property bool muted: false
    property bool fullscreen: false
    readonly property real volume: Config.options.gameLauncher.newsVideoVolume ?? 1
    readonly property bool hasSound: streams.length > 1
    readonly property bool playing: picture.playbackState === MediaPlayer.PlayingState
    readonly property real position: picture.position
    readonly property real duration: picture.duration
    readonly property bool ended: duration > 0 && position >= duration - 50
    readonly property bool shown: started && picture.position > 0 // Its first frame is up
    // The controls: while paused, or for a moment after the pointer moves on it
    property bool stirred: false
    property bool onControls: false // The pointer on them: they stay
    readonly property bool overlay: shown && (!playing || stirred || onControls)
    function stir() { stirred = true; stillTimer.restart(); }
    Timer { id: stillTimer; interval: 2500; onTriggered: yt.stirred = false }

    onPlayingChanged: GameLauncherService.videoPlaying = playing
    onFullscreenChanged: {
        GameLauncherService.videoFullscreen = fullscreen; // The launcher steps aside, kept open
        onControls = false; // The other set of controls now
    }
    Component.onDestruction: {
        GameLauncherService.videoPlaying = false;
        GameLauncherService.videoFullscreen = false;
    }

    function play() {
        if (ended) seek(0);
        picture.play();
        if (hasSound && !rejoin) sound.play(); // After a jump the sound waits for the picture (sync)
    }
    function pause() { picture.pause(); sound.pause(); }
    function toggle() { if (playing) pause(); else play(); }
    // A jump: the picture goes, the sound pauses and rejoins it once it plays again (sync). Jumping both and
    // correcting the drift while the sound loaded made it jump again and again: a stutter
    property bool rejoin: false
    property real jumpedTo: -1 // Where the picture was sent, until it plays on from there
    property real settledAt: 0 // No drift corrections until then (ms since the epoch): the sound starting lags a little
    function seek(ms) {
        const to = Math.max(0, Math.min(duration, ms));
        picture.position = to;
        jumpedTo = to;
        if (hasSound) {
            sound.pause();
            sound.position = to; // Already loading from there
            rejoin = true;
        }
    }
    // Dragging the seek: where it's at shows at once, the picture follows a few times a second
    property real scrubTo: -1
    function scrub(ms) { scrubTo = Math.max(0, Math.min(duration, ms)); if (!scrubTimer.running) scrubTimer.start(); }
    function endScrub() { scrubTimer.stop(); if (scrubTo >= 0) seek(scrubTo); scrubTo = -1; }
    Timer { id: scrubTimer; interval: 150; onTriggered: if (yt.scrubTo >= 0) yt.seek(yt.scrubTo) }
    function setVolume(v) { Config.options.gameLauncher.newsVideoVolume = Math.round(v * 100) / 100; if (v > 0) muted = false; }
    function durationLabel(ms) {
        const t = Math.max(0, Math.round(ms / 1000));
        const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, s = String(t % 60).padStart(2, "0");
        return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${s}` : `${m}:${s}`;
    }
    // Both ready: from where it was, together
    function tryStart() {
        if (started || streams.length === 0) return;
        const ready = s => s === MediaPlayer.LoadedMedia || s === MediaPlayer.BufferingMedia || s === MediaPlayer.BufferedMedia;
        if (!ready(picture.mediaStatus) || (hasSound && !ready(sound.mediaStatus))) return;
        started = true;
        if (startAt > 0) seek(startAt);
        play();
    }

    Process {
        id: finder
        running: true
        // The sharpest up to 1080p first, then 30 fps over 60 at that size (half the frames to draw), H.264 (the GPU
        // decodes it), over plain https. (A filter like [fps<=30] fell back to 480p on trailers made only in 60)
        command: ["yt-dlp", "-q", "--no-warnings", "--no-playlist", "-g", "-f", "bv*+ba[ext=m4a]/bv*+ba/b",
            "-S", "res:1080,fps:30,vcodec:avc1,proto:https,vbr", "--", yt.url]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.split("\n").filter(l => l.startsWith("http"));
                if (found.length > 0) yt.streams = found.slice(0, 2);
            }
        }
        stderr: StdioCollector { id: finderErr }
        onExited: Qt.callLater(() => {
            if (yt.streams.length > 0 || yt.error !== "") return;
            const why = (finderErr.text.match(/ERROR: (?:\[[^\]]*\] )?(?:[\w-]+: )?(.*)/)?.[1] ?? "").trim();
            yt.error = why !== "" ? why : Translation.tr("yt-dlp is needed to play videos here");
        })
    }

    // The streams through a relay here (scripts/game-launcher/yt_relay.py): YouTube sends one long download at about
    // real time or slower (the 1080p stream starved: it stuttered, and froze after a jump); the relay fetches it in
    // 10 MB pieces, at full speed
    property int relayPort: 0
    onStreamsChanged: { // Started with them (as bindings, it could start before its command had them)
        relay.command = ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/yt_relay.py")].concat(streams);
        relay.running = streams.length > 0;
    }
    Process {
        id: relay
        stdout: SplitParser {
            onRead: line => { const m = /^PORT (\d+)/.exec(line); if (m) yt.relayPort = parseInt(m[1]); }
        }
        onExited: if (yt.relayPort === 0 && yt.error === "") yt.error = Translation.tr("the video couldn't be fetched")
    }
    function relayed(k) { return relayPort > 0 && k < streams.length ? `http://127.0.0.1:${relayPort}/${k}` : ""; }

    MediaPlayer {
        id: picture
        source: yt.relayed(0)
        videoOutput: fullscreenLoader.item?.output ?? output // On the whole screen while it's full screen
        audioOutput: yt.hasSound ? null : soloSound // One stream: its sound is in it
        onMediaStatusChanged: {
            yt.tryStart();
            if (mediaStatus === MediaPlayer.EndOfMedia) sound.pause();
        }
        onErrorOccurred: (code, text) => yt.error = text
    }
    MediaPlayer {
        id: sound
        source: yt.relayed(1)
        audioOutput: AudioOutput { muted: yt.muted; volume: yt.volume }
        onMediaStatusChanged: yt.tryStart()
        onErrorOccurred: (code, text) => yt.error = text
    }
    AudioOutput { id: soloSound; muted: yt.muted; volume: yt.volume }
    Timer { // The sound kept on the picture: it waits while the picture stalls, and is put back when they drift apart
        interval: 300
        repeat: true
        running: yt.started && yt.hasSound && yt.playing
        onTriggered: {
            const stalled = picture.mediaStatus === MediaPlayer.StalledMedia || picture.mediaStatus === MediaPlayer.LoadingMedia;
            if (yt.rejoin) { // After a jump: once the picture plays on from where it went, the sound joins it there
                if (stalled || yt.scrubTo >= 0 || picture.position < yt.jumpedTo + 100) return;
                sound.position = picture.position + 100; // A little ahead: the sound takes about that long to start
                sound.play();
                yt.rejoin = false;
                yt.settledAt = Date.now() + 1500;
                return;
            }
            if (stalled) {
                if (sound.playbackState === MediaPlayer.PlayingState) sound.pause();
                return;
            }
            if (sound.playbackState !== MediaPlayer.PlayingState) sound.play();
            // Drifted apart: put back, then left a while to settle (correcting again while it loads is a stutter)
            if (Date.now() > yt.settledAt && Math.abs(sound.position - picture.position) > 300) {
                sound.position = picture.position;
                yt.settledAt = Date.now() + 2000;
            }
        }
    }

    ClippingRectangle {
        id: screen
        anchors.fill: parent
        radius: yt.radius
        color: "black"
        VideoOutput {
            id: output
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectFit
        }
        Image { // Until its first frame (and while it's full screen): its thumbnail, dimmed
            anchors.fill: parent
            visible: !yt.shown || yt.fullscreen
            source: yt.poster
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 1280
            Rectangle { anchors.fill: parent; color: ColorUtils.transparentize("black", yt.error !== "" ? 0.35 : 0.55) }
        }
        Surface { anchors.fill: parent; enabled: !yt.fullscreen }
        Row { // Being found and loaded
            anchors.centerIn: parent
            visible: !yt.shown && yt.error === ""
            spacing: 8
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: "progress_activity"
                iconSize: 22
                color: "white"
                RotationAnimation on rotation { running: parent.visible; from: 0; to: 360; duration: 1000; loops: Animation.Infinite }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Translation.tr("Loading the video")
                font.pixelSize: Appearance.font.pixelSize.small
                color: "white"
            }
        }
        StyledText { // Full screen: what's here meanwhile
            anchors.centerIn: parent
            visible: yt.fullscreen
            text: Translation.tr("Playing full screen")
            font.pixelSize: Appearance.font.pixelSize.small
            color: "white"
        }
        Column { // Can't be played here: why, and the video on YouTube
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 420)
            visible: yt.error !== ""
            spacing: 12
            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                text: Translation.tr("Couldn't play it here. %1").arg(yt.error)
                font.pixelSize: Appearance.font.pixelSize.small
                color: "white"
            }
            RippleButton {
                anchors.horizontalCenter: parent.horizontalCenter
                implicitHeight: 36
                implicitWidth: onYouTube.implicitWidth + 28
                buttonRadius: height / 2
                focusPolicy: Qt.NoFocus
                colBackground: Appearance.colors.colGlassOverArt
                colBackgroundHover: Appearance.colors.colGlassOverArtHover
                onClicked: StringUtils.openWebLink(yt.url) // Written by the game's developers
                contentItem: Row {
                    id: onYouTube
                    spacing: 6
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "open_in_new"; iconSize: 16; color: Appearance.colors.colPrimary }
                    StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Watch on YouTube"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer0 }
                }
            }
        }
        Overlay { anchors.fill: parent; visible: !yt.fullscreen }
        Rectangle { // Its rim
            anchors.fill: parent
            radius: yt.radius
            color: "transparent"
            border { width: 1; color: ColorUtils.transparentize("white", 0.88) }
        }
    }

    // Full screen: the picture in a window over the whole screen it's on, the same controls along its foot
    Loader {
        id: fullscreenLoader
        active: yt.fullscreen && yt.error === ""
        sourceComponent: PanelWindow {
            readonly property alias output: fsOutput
            screen: yt.QsWindow.window?.screen ?? null
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:video"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "black"
            FocusScope {
                anchors.fill: parent
                focus: true
                // Esc and F leave on release, so the key isn't still down when the launcher takes the keyboard back
                Keys.onReleased: event => {
                    if ((event.key === Qt.Key_Escape || event.key === Qt.Key_F) && !event.isAutoRepeat) {
                        yt.fullscreen = false;
                        event.accepted = true;
                    }
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape || event.key === Qt.Key_F) { event.accepted = true; return; }
                    else if (event.key === Qt.Key_Space || event.key === Qt.Key_K) yt.toggle();
                    else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) yt.seek(yt.position + (event.key === Qt.Key_Left ? -5000 : 5000));
                    else if (event.key === Qt.Key_M) yt.muted = !yt.muted;
                    else return;
                    yt.stir();
                    event.accepted = true;
                }
                VideoOutput {
                    id: fsOutput
                    anchors.fill: parent
                    fillMode: VideoOutput.PreserveAspectFit
                }
                Surface { anchors.fill: parent; blankWhenStill: true }
                Overlay { anchors.fill: parent; big: true }
            }
        }
    }

    // Where the pointer is on the picture: moving shows the controls, a click plays or pauses, a double-click goes full screen
    component Surface: MouseArea {
        property bool blankWhenStill: false
        hoverEnabled: true
        cursorShape: blankWhenStill && !yt.overlay ? Qt.BlankCursor : Qt.PointingHandCursor
        onPositionChanged: yt.stir()
        onEntered: yt.stir()
        onExited: yt.stirred = false
        onClicked: if (yt.shown) yt.toggle()
        onDoubleClicked: if (yt.shown) yt.fullscreen = !yt.fullscreen
    }
    // The shade along the foot, the play mark while paused, and the controls
    component Overlay: Item {
        id: ov
        property bool big: false
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: ov.big ? 160 : 110
            opacity: yt.overlay ? 1 : 0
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
            opacity: yt.shown && !yt.playing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
            MaterialSymbol {
                anchors.centerIn: parent
                text: yt.ended ? "replay" : "play_arrow"
                fill: 1; iconSize: 34
                color: "white"
            }
        }
        Item { // Play, the seek capsule, the volume, full screen and the video on YouTube
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: ov.big ? 24 : 14 }
            height: 40
            visible: opacity > 0
            opacity: yt.overlay ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            HoverHandler { onHoveredChanged: { yt.onControls = hovered; if (!hovered) yt.stir(); } }
            RoundButton {
                id: playButton
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                lit: true
                symbol: yt.playing ? "pause" : "play_arrow"
                onClicked: yt.toggle()
            }
            Item { // The seek: a lit capsule, the time gone on its fill, the time left at its end. Drag or click to seek
                id: seek
                anchors { left: playButton.right; leftMargin: 8; right: volumeSlider.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                height: 32
                readonly property real at: yt.scrubTo >= 0 ? yt.scrubTo : yt.position // Dragged: where it's going
                readonly property real fraction: yt.duration > 0 ? at / yt.duration : 0
                readonly property bool timesFit: width >= timeGone.implicitWidth + timeLeft.implicitWidth + 40
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Appearance.ink(seekArea.containsMouse ? 0.08 : 0.05)
                    border { width: 1; color: Appearance.ink(0.1) }
                }
                Rectangle {
                    width: Math.min(seek.width, Math.max(seek.timesFit ? timeGone.implicitWidth + 24 : height, seek.width * seek.fraction))
                    height: seek.height
                    radius: height / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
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
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: yt.durationLabel(seek.at)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.features: { "tnum": 1 } // Digits keep their width as it counts
                    font.weight: Font.DemiBold
                    color: "white"
                }
                StyledText {
                    id: timeLeft
                    visible: seek.timesFit
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    text: "-" + yt.durationLabel(yt.duration - seek.at)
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
                    function scrubAt(x) { if (yt.duration > 0) yt.scrub(Math.max(0, Math.min(1, x / width)) * yt.duration); }
                    onPressed: event => scrubAt(event.x)
                    onPositionChanged: event => { if (pressed) scrubAt(event.x); }
                    onReleased: yt.endScrub()
                    onCanceled: yt.endScrub()
                }
            }
            LitSlider { // The volume: its speaker mutes
                id: volumeSlider
                anchors { right: fullscreenButton.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                width: ov.big ? 180 : 130
                height: 32
                overDark: true
                figureSize: Appearance.font.pixelSize.smaller // As the seek's times
                symbol: yt.muted || yt.volume === 0 ? "volume_off" : "volume_up"
                canMute: true
                dimmed: yt.muted
                tip: yt.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
                level: yt.volume
                onMoved: value => yt.setVolume(value)
                onMuteClicked: yt.muted = !yt.muted
            }
            RoundButton {
                id: fullscreenButton
                anchors { right: openButton.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                symbol: yt.fullscreen ? "fullscreen_exit" : "fullscreen"
                tip: yt.fullscreen ? Translation.tr("Exit full screen") : Translation.tr("Full screen")
                onClicked: yt.fullscreen = !yt.fullscreen
            }
            RoundButton {
                id: openButton
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                symbol: "open_in_new"
                tip: Translation.tr("Watch on YouTube")
                onClicked: { yt.pause(); yt.fullscreen = false; StringUtils.openWebLink(yt.url); } // Written by the game's developers
            }
        }
    }
    // A round button on the video: lit (play) or glass
    component RoundButton: RippleButton {
        id: rb
        property string symbol
        property bool lit: false
        property string tip: ""
        implicitWidth: 40; implicitHeight: 40
        buttonRadius: height / 2
        padding: 0
        focusPolicy: Qt.NoFocus
        colBackground: lit ? "transparent" : Appearance.colors.colGlassOverArt
        colBackgroundHover: lit ? "transparent" : Appearance.colors.colGlassOverArtHover
        colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
        contentItem: Item {
            LitCapsule { visible: rb.lit; anchors.fill: parent; strength: rb.hovered ? 2.6 : 2.2 }
            MaterialSymbol {
                anchors.centerIn: parent
                text: rb.symbol
                fill: 1; iconSize: rb.lit ? 22 : 19
                color: rb.lit ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
            }
        }
        StyledToolTip { text: rb.tip; visible: rb.tip !== "" && rb.hovered }
    }
}
