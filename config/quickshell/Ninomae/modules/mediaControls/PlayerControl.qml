pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.modules.common.functions
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import Quickshell.Widgets

/**
 * The media drawer's player card: one player at a time, the others a tab away. A card filled with the cover's own
 * colours (the cover decoded tiny and stretched, as the game page's frost: no blur shader), dimmed and fading down into
 * the drawer. On it: the cover as a banner (a wide logo, as Stremio gives, shown whole on its colours rather than
 * cropped), its foot melting into its own blurred colours, so lettering in the picture never shows behind the title;
 * the players as glass tabs over its top (the shown one named, the others their covers) and Open at the far end, the
 * title and the artist (in the cover's colour, CoverTint) at its foot; the track in steps lit to where it is, the times
 * joined on (none without a length); the controls as joined pieces with play a round button on the middle one; then the
 * app's own volume (its PipeWire streams, matched by app name).
 */
Item {
    id: root
    required property MprisPlayer player
    property var players: [] // Every player, for the tabs
    signal chose(MprisPlayer player) // A tab clicked
    property real radius: Appearance.rounding.large // The drawer's bottom corners

    readonly property real padding: 10
    readonly property real outer: Math.max(Appearance.rounding.normal, radius - padding) // The card's corners
    readonly property real segmentHeight: 40
    readonly property real rowHeight: 34 // The track's and the volume's
    readonly property real segmentGap: 3 // As the bar's

    readonly property bool isPlaying: player?.isPlaying ?? false
    // Length and position, kept through the gaps where a browser drops them (TrackTiming.qml). With no
    // length at all there's no progress, seeking or times to show (a seek would jump to 0:00)
    TrackTiming { id: timing; player: root.player }
    readonly property bool hasLength: timing.hasLength
    readonly property real progress: hasLength ? Math.max(0, Math.min(1, timing.position / timing.length)) : 0
    readonly property bool canSeek: (player?.canSeek ?? false) && hasLength
    readonly property bool canShuffle: (player?.shuffleSupported ?? false) && (player?.canControl ?? false)
    readonly property bool canLoop: (player?.loopSupported ?? false) && (player?.canControl ?? false)

    // ── Cover art (fetched by services/CoverArt.qml, shared with the bar and the sidebar) and its colours ──
    readonly property string displayedArtFilePath: CoverArt.coverFor(player)
    readonly property bool hasArt: cover.status === Image.Ready || oldCover.status === Image.Ready
    // A very wide picture is a title logo (Stremio's), not a cover: shown whole, not cropped to the banner. A video's
    // 16:9 thumbnail isn't one. Read off the card's tiny frost (the cover's own fill mode follows this)
    readonly property real logoRatio: 2.1
    readonly property bool artIsLogo: frost.status === Image.Ready && frost.implicitWidth > frost.implicitHeight * logoRatio
    CoverTint { id: tint; overDark: true; cover: root.displayedArtFilePath }
    // The colours glide to the next cover's. Each through a hidden Rectangle's own colour: a Behavior on a custom
    // property at this item's root crashed quickshell (QQmlData::deferData) whenever the drawer opened
    readonly property color pieceColor: pieceFade.color // The card while there's no picture
    readonly property color accent: accentFade.color
    readonly property color subtext: subtextFade.color
    readonly property color accentInk: Qt.hsla(Math.max(0, accent.hslHue), Math.min(accent.hslSaturation, 0.6), 0.15, 1)
    ColourFade { id: pieceFade; color: tint.surface(Appearance.m3colors.darkmode ? Appearance.colors.colLayer2 : Appearance.colors.colArtShade, 0.2) }
    ColourFade { id: accentFade; color: tint.accent }
    ColourFade { id: subtextFade; color: tint.subtext }

    // ── Which app, and the site for a browser ("YouTube Music") ──
    function siteOf(p) {
        const url = String(p?.metadata?.["xesam:url"] ?? "");
        return /music\.youtube\.com/.test(url) ? "YouTube Music" : /youtube\.com|youtu\.be/.test(url) ? "YouTube"
            : /soundcloud\.com/.test(url) ? "SoundCloud" : /twitch\.tv/.test(url) ? "Twitch" : "";
    }
    function labelOf(p) { return siteOf(p) || AppSearch.playerName(p) || Translation.tr("Player"); }
    readonly property string appName: AppSearch.playerName(player)

    // ── The app's volume: its playing streams, by the same app name the control centre shows. All of them are
    // tracked: a stream's properties (its names) only arrive once it is ──
    readonly property var allStreams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio)
    PwObjectTracker { objects: root.allStreams }
    readonly property var streams: allStreams.filter(n => AppSearch.streamAppName(n) === root.appName)
    readonly property bool hasVolume: streams.length > 0
    readonly property real volume: streams[0]?.audio?.volume ?? 0
    // Some apps let their stream go while paused: the row stays, dimmed, rather than the drawer shrinking under the
    // pointer. For the player it was seen on, while the drawer's open
    property MprisPlayer heardPlayer: null
    property real heardVolume: 0
    readonly property bool showVolume: hasVolume || (heardPlayer !== null && heardPlayer === player)
    function noteVolume() { if (hasVolume) { heardPlayer = player; heardVolume = volume; } }
    // Once the streams have caught up with the player (straight away, the last player's volume was kept for this one)
    onHasVolumeChanged: Qt.callLater(noteVolume)
    onVolumeChanged: Qt.callLater(noteVolume)
    onPlayerChanged: Qt.callLater(noteVolume)
    readonly property bool muted: streams.length > 0 && streams.every(n => n.audio?.muted ?? false)
    // Open: the player raises itself if it can, else its window (by the same app name) is brought up
    readonly property var appWindow: ToplevelManager.toplevels.values.find(w => AppSearch.appName([w.appId]) === root.appName) ?? null
    readonly property bool canOpen: (player?.canRaise ?? false) || appWindow !== null
    function open() {
        if (player?.canRaise) player.raise();
        else appWindow?.activate();
        GlobalStates.mediaControlsOpen = false;
    }

    implicitHeight: card.height + 4 + padding

    // ── Title and artist: on a new track (or another tab) the pair fades out sliding left, changes, and fades back
    // in. As one block: StyledText's own change animation slides each line back to where it was first made, which in
    // a layout is the top (the artist landed on the title) ──
    readonly property string liveTitle: StringUtils.cleanMusicTitle(player?.trackTitle, player?.trackArtist) || Translation.tr("Untitled")
    readonly property string liveArtist: player?.trackArtist ?? ""
    property string shownTitle: liveTitle
    property string shownArtist: liveArtist
    onLiveTitleChanged: titleSwap.restart()
    onLiveArtistChanged: titleSwap.restart()
    SequentialAnimation {
        id: titleSwap
        ParallelAnimation {
            NumberAnimation { target: titleBlock; property: "opacity"; to: 0; duration: 120; easing.type: Easing.InCubic }
            NumberAnimation { target: titleShift; property: "x"; to: -6; duration: 120; easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                root.shownTitle = root.liveTitle;
                root.shownArtist = root.liveArtist;
                titleShift.x = 6;
            }
        }
        ParallelAnimation {
            NumberAnimation { target: titleBlock; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: titleShift; property: "x"; to: 0; duration: 220; easing.type: Easing.OutCubic }
        }
    }

    // ── The card: the cover's own colours, dimmed, fading down into the drawer ──
    ClippingRectangle {
        id: card
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: root.padding; rightMargin: root.padding; topMargin: 4 }
        height: column.implicitHeight + 20
        radius: root.outer
        color: root.pieceColor
        // Glides to a tab without a seek bar. Not while the drawer's being made: the card grew from nothing as it
        // slid out, and the drawer (as tall as its card) opened slowly
        Behavior on height { enabled: heightGlide.ready; NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Timer { id: heightGlide; property bool ready: false; interval: 600; running: true; onTriggered: ready = true }
        Image { // The cover decoded tiny and stretched: its colours, softly blurred
            id: frost
            anchors.fill: parent
            source: root.displayedArtFilePath
            sourceSize: Qt.size(16, 16)
            fillMode: Image.Stretch
            smooth: true
            opacity: status === Image.Ready ? 0.85 : 0
            Behavior on opacity { NumberAnimation { duration: 450 } }
        }
        Rectangle { // Dimmed, so white text reads on any cover
            anchors.fill: parent
            color: Qt.rgba(0.04, 0.03, 0.08, 0.45)
        }
        Rectangle { // Fading down into the drawer
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * 0.6
            gradient: Gradient {
                GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colArtShade, 1) }
                GradientStop { position: 1; color: ColorUtils.transparentize(Appearance.colors.colArtShade, 0.4) }
            }
        }
    }
    Rectangle { // The card's fine rim
        anchors.fill: card
        radius: card.radius
        color: "transparent"
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.1) }
    }

    ColumnLayout {
        id: column
        anchors { left: card.left; right: card.right; top: card.top; margins: 10 }
        spacing: 8

        // ── The cover as a banner: the tabs and Open over its top, the titles at its foot ──
        Item {
            id: banner
            Layout.fillWidth: true
            implicitHeight: 186
            readonly property real radius: Math.max(12, root.outer - 10) // Concentric with the card, 10 px in
            ClippingRectangle {
                anchors.fill: parent
                radius: banner.radius
                color: root.pieceColor
                MaterialSymbol { // No art (yet)
                    anchors.centerIn: parent
                    visible: !root.hasArt
                    text: "music_note"; fill: 1; iconSize: 56
                    color: root.accent
                }
                Image { // A logo's own colours behind it, as the card's
                    anchors.fill: parent
                    visible: root.artIsLogo
                    source: visible ? root.displayedArtFilePath : ""
                    sourceSize: Qt.size(16, 16)
                    fillMode: Image.Stretch
                    smooth: true
                    opacity: 0.6
                }
                Item { // The cover's foot melting into its own blurred colours
                    anchors.fill: parent
                    visible: root.hasArt && !root.artIsLogo
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0 // Soft: the mask's alpha ramps the picture's
                        maskSource: meltMask
                    }
                    Image {
                        anchors.fill: parent
                        source: root.displayedArtFilePath
                        sourceSize: Qt.size(16, 16)
                        fillMode: Image.Stretch
                        smooth: true
                    }
                }
                Rectangle {
                    id: meltMask
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    gradient: Gradient {
                        GradientStop { position: 0.38; color: "transparent" }
                        GradientStop { position: 0.66; color: "black" }
                    }
                }
                Rectangle { // Paused: dimmed (not a logo: it has the dark round it already)
                    anchors.fill: parent
                    color: "black"
                    opacity: root.isPlaying || root.artIsLogo ? 0 : 0.25
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                }
                Rectangle { // The shade the titles sit on
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.3; color: "transparent" }
                        GradientStop { position: 0.72; color: Qt.rgba(0, 0, 0, 0.6) }
                        GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.72) }
                    }
                }
                // Two covers crossfade on a new track: the new one fades in over the old, which then lets its
                // picture go. A cover fills the banner; a logo sits whole between the tabs and the titles
                Item {
                    anchors.fill: parent
                    anchors.leftMargin: root.artIsLogo ? 40 : 0
                    anchors.rightMargin: root.artIsLogo ? 40 : 0
                    anchors.topMargin: root.artIsLogo ? 52 : 0
                    anchors.bottomMargin: root.artIsLogo ? parent.height * 0.42 : 0
                    z: root.artIsLogo ? 1 : -1 // A logo over the shade, a cover under it
                    Image {
                        id: oldCover
                        anchors.fill: parent
                        fillMode: cover.fillMode
                        sourceSize: cover.sourceSize
                    }
                    StyledImage {
                        id: cover
                        anchors.fill: parent
                        source: root.displayedArtFilePath
                        fillMode: root.artIsLogo ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                        retainWhileLoading: false // Empty until the new one's ready, so it can fade in over the old
                        sourceSize: Qt.size(800, 800) // Fixed: never re-decoded
                        property string lastSource: ""
                        onSourceChanged: {
                            oldCover.source = lastSource;
                            lastSource = source;
                        }
                        onStatusChanged: if (status === Image.Ready || status === Image.Null) oldCoverRelease.restart() // Null: a player without a cover
                        Timer { id: oldCoverRelease; interval: 700; onTriggered: oldCover.source = "" }
                    }
                }
            }
            Rectangle { // The rim
                anchors.fill: parent
                radius: banner.radius
                color: "transparent"
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.12) }
            }
            Row { // The players as glass tabs: the shown one named in its colour, the others their covers
                id: tabs
                x: 10
                y: 10
                spacing: root.segmentGap
                // What the shown tab's name may take: the rest of the row, less the other tabs and Open
                readonly property real nameRoom: banner.width - 20 - 30 - 10 - (root.players.length - 1) * (42 + spacing) - 66
                Repeater {
                    model: root.players
                    PlayerTab {}
                }
            }
            Rectangle { // Open: the app's window
                visible: root.canOpen
                anchors { right: parent.right; top: parent.top; margins: 10 }
                width: 30; height: 30; radius: 15
                color: Qt.rgba(0, 0, 0, openMouse.containsMouse ? 0.62 : 0.5)
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) }
                Behavior on color { ColorAnimation { duration: 150 } }
                MaterialSymbol { anchors.centerIn: parent; text: "open_in_new"; iconSize: 15; color: "white" }
                MouseArea {
                    id: openMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.open()
                }
                StyledToolTip {
                    extraVisibleCondition: openMouse.containsMouse
                    text: Translation.tr("Open %1").arg(root.appName || Translation.tr("the player"))
                }
            }
            ColumnLayout { // The title, bold, and the artist in the cover's colour
                id: titleBlock
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 16; rightMargin: 16; bottomMargin: 12 }
                z: 2
                spacing: 1
                transform: Translate { id: titleShift }
                StyledText {
                    Layout.fillWidth: true
                    font.pixelSize: 22
                    font.variableAxes: Appearance.font.variableAxes.numbersBold
                    color: "white"
                    elide: Text.ElideRight
                    text: root.shownTitle
                }
                StyledText {
                    Layout.fillWidth: true
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.variableAxes: Appearance.font.variableAxes.numbersMedium
                    color: ColorUtils.mix(root.accent, "white", 0.7)
                    elide: Text.ElideRight
                    visible: text.length > 0
                    text: root.shownArtist
                }
            }
        }

        // ── The track in steps, lit to where it is (the newest solid, glowing while it plays), and the times in a piece
        // joined on. None without a length (a stream, Stremio): nothing to show or seek ──
        Item {
            id: seek
            Layout.fillWidth: true
            visible: root.hasLength
            implicitHeight: root.rowHeight
            // Where the pointer has it while held, and for a moment after letting go, until the player has caught up
            // (else the steps snap back to the old place first); -1 follows the track
            property real held: -1
            readonly property real fraction: held >= 0 ? held : root.progress
            readonly property real at: fraction * timing.length
            Timer { id: holdRelease; interval: 600; onTriggered: seek.held = -1 }
            Piece {
                id: track
                width: parent.width - times.width - root.segmentGap
                height: parent.height
                roundLeft: height / 2
                pointed: seekArea.containsMouse && root.canSeek
                readonly property int pitch: 7 // A step and its gap
                readonly property int count: Math.max(1, Math.floor((width - 28 + stepRow.spacing) / pitch))
                readonly property int lit: Math.max(1, Math.round(count * seek.fraction))
                Rectangle { // The newest step's glow (one, gliding to it)
                    x: stepRow.x + (track.lit - 1) * track.pitch - 3
                    y: stepRow.y - 3
                    width: 10
                    height: stepRow.height + 6
                    radius: width / 2
                    color: ColorUtils.transparentize(root.accent, 0.7)
                    opacity: root.isPlaying ? 1 : 0
                    Behavior on x { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
                Row {
                    id: stepRow
                    x: Math.round((track.width - width) / 2) // Whole pixels: every step as sharp
                    y: Math.round((track.height - height) / 2)
                    spacing: 3
                    Repeater {
                        model: track.count
                        Rectangle {
                            required property int index
                            width: track.pitch - stepRow.spacing
                            height: 16
                            radius: 2
                            color: index >= track.lit ? Qt.rgba(1, 1, 1, 0.12)
                                : index === track.lit - 1 ? root.accent : ColorUtils.transparentize(root.accent, 0.4)
                        }
                    }
                }
                MouseArea { // Drag or click to seek, anywhere between the steps too; the track jumps there on release (no scroll: a stray one shouldn't jump it)
                    id: seekArea
                    anchors.fill: parent
                    enabled: root.canSeek
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true
                    function fractionAt(x) { return Math.max(0, Math.min(1, (x - stepRow.x) / stepRow.width)); }
                    onPressed: event => { holdRelease.stop(); seek.held = fractionAt(event.x); }
                    onPositionChanged: event => { if (pressed) seek.held = fractionAt(event.x); }
                    onReleased: {
                        root.player.position = seek.at;
                        holdRelease.restart();
                    }
                }
            }
            Piece { // Where it is, of how long: as wide as the length needs, so it never moves as the time runs
                id: times
                anchors.right: parent.right
                width: Math.max(98, Math.ceil(timeTotal.implicitWidth) * 2 + 40)
                height: parent.height
                roundRight: height / 2
                active: true
                Row {
                    anchors.centerIn: parent
                    TimeText {
                        font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                        color: root.accent
                        text: StringUtils.friendlyTimeForSeconds(seek.at)
                    }
                    TimeText { text: " / " }
                    TimeText { id: timeTotal; text: StringUtils.friendlyTimeForSeconds(timing.length) }
                }
            }
        }

        // ── The controls: joined pieces, previous and next one of them with play on its middle ──
        Item {
            id: controls
            Layout.fillWidth: true
            implicitHeight: 54
            readonly property real endWidth: 76
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.segmentGap
                Segment { // Shuffle: always there, dimmed for players that can't (browsers)
                    width: controls.endWidth
                    roundLeft: height / 2
                    enabled: root.canShuffle
                    active: root.player?.shuffle ?? false
                    iconName: "shuffle"
                    onClicked: root.player.shuffle = !root.player.shuffle
                }
                Piece {
                    width: controls.width - (controls.endWidth + root.segmentGap) * 2
                    height: root.segmentHeight
                    Skip {
                        iconName: "skip_previous"
                        enabled: root.player?.canGoPrevious ?? false
                        onClicked: root.player.previous()
                    }
                    Skip {
                        next: true
                        iconName: "skip_next"
                        enabled: root.player?.canGoNext ?? false
                        onClicked: root.player.next()
                    }
                }
                Segment { // Repeat: off → playlist → track. Always there, dimmed for players that can't
                    width: controls.endWidth
                    roundRight: height / 2
                    enabled: root.canLoop
                    active: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                    iconName: root.player?.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                    onClicked: {
                        const s = root.player.loopState;
                        root.player.loopState = s === MprisLoopState.None ? MprisLoopState.Playlist
                            : s === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
                    }
                }
            }
            Rectangle { // Play's glow, out while paused
                anchors { fill: playDisc; margins: -5 }
                radius: width / 2
                color: ColorUtils.transparentize(root.accent, 0.78)
                opacity: root.isPlaying ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
            Rectangle { // Play / pause
                id: playDisc
                anchors.centerIn: parent
                width: 54
                height: 54
                radius: width / 2
                color: playMouse.containsMouse ? ColorUtils.mix(root.accent, "white", 0.75) : root.accent
                Behavior on color { ColorAnimation { duration: 150 } }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.isPlaying ? "pause" : "play_arrow"
                    fill: 1
                    iconSize: 28
                    color: root.accentInk
                    // A new symbol (play ↔ pause) springs in from half size. A handler, not a Behavior on text:
                    // StyledText already has one of those
                    onTextChanged: symbolPop.restart()
                    NumberAnimation on scale { id: symbolPop; running: false; from: 0.5; to: 1; duration: 280; easing.type: Easing.OutBack }
                }
                scale: playMouse.pressed ? 0.94 : 1 // Pressed, it gives a little
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                MouseArea {
                    id: playMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.player?.togglePlaying()
                }
            }
        }

        // ── The app's volume: the speaker mutes it, the slider sets it (or a scroll), the figure can be typed in ──
        Row {
            id: volumeRow
            Layout.fillWidth: true
            visible: root.showVolume
            enabled: root.hasVolume
            opacity: enabled ? 1 : 0.45
            Behavior on opacity { NumberAnimation { duration: 200 } }
            spacing: root.segmentGap
            readonly property real level: root.hasVolume ? root.volume : root.heardVolume
            function setLevel(value) { Audio.setAppVolume(root.streams, Math.max(0, Math.min(1, value))); }
            Segment {
                width: 44
                height: root.rowHeight
                roundLeft: height / 2
                iconSize: 17
                iconColor: root.muted ? root.subtext : root.accent
                iconName: root.muted || volumeRow.level === 0 ? "volume_off" : "volume_up"
                tip: root.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
                onClicked: {
                    const mute = !root.muted;
                    root.streams.forEach(n => { if (n.audio) n.audio.muted = mute; });
                }
            }
            Piece {
                width: volumeRow.width - 44 - volumeFigure.width - root.segmentGap * 2
                height: root.rowHeight
                InsetSlider {
                    anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    overDark: true
                    accent: root.muted ? root.subtext : root.accent
                    dimmed: root.muted
                    level: volumeRow.level
                    onMoved: value => volumeRow.setLevel(value)
                }
                WheelHandler { // 5 % a notch, a touchpad's small steps as small (a sideways one is 0)
                    onWheel: event => volumeRow.setLevel(volumeRow.level + event.angleDelta.y / 120 * 0.05)
                }
            }
            Piece {
                id: volumeFigure
                width: 72
                height: root.rowHeight
                roundRight: height / 2
                pointed: figure.hovered
                active: figure.typing
                NumberField {
                    id: figure
                    anchors.centerIn: parent
                    plain: true
                    boxless: true // The piece shows pointing and typing
                    tabular: true
                    textSize: 14
                    textWeight: Font.DemiBold
                    onFill: true // White on the dark card, whatever the theme
                    fillInk: "white"
                    unit: "%"
                    opacity: root.muted ? 0.6 : 1
                    value: Math.round(volumeRow.level * 100)
                    onAccepted: newValue => volumeRow.setLevel(newValue / 100)
                }
            }
        }
    }

    // A colour that glides to its next value (the cover's colours on a new track)
    component ColourFade: Rectangle {
        visible: false
        Behavior on color { ColorAnimation { duration: 450; easing.type: Easing.OutCubic } }
    }

    component TimeText: StyledText {
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.family: Appearance.font.family.numbers
        font.variableAxes: Appearance.font.variableAxes.numbersMedium
        font.features: { "tnum": 1 } // Every digit as wide: nothing moves as the time runs
        color: root.subtext
    }

    // A player's tab on the banner: dark glass with its cover; the shown one wide, lit in its colour, with its name and
    // whether it's playing. The first's outer end round, the sides between tabs 5 px, as the bar's segments
    component PlayerTab: Rectangle {
        id: tab
        required property var modelData
        required property int index
        readonly property bool shown: modelData === root.player
        readonly property string art: CoverArt.coverFor(modelData)
        CoverTint { id: tabTint; overDark: true; cover: tab.art }
        height: 30
        width: shown ? tabRow.implicitWidth + 22 : 42
        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        topLeftRadius: index === 0 ? height / 2 : 5
        bottomLeftRadius: topLeftRadius
        topRightRadius: 5
        bottomRightRadius: 5
        color: shown ? ColorUtils.transparentize(ColorUtils.mix(root.accent, "black", 0.35), 0.15)
            : Qt.rgba(0, 0, 0, tabMouse.containsMouse ? 0.62 : 0.5)
        border { width: 1; color: shown ? ColorUtils.transparentize(root.accent, 0.35) : Qt.rgba(1, 1, 1, 0.14) }
        Behavior on color { ColorAnimation { duration: 200 } }
        clip: true
        Row {
            id: tabRow
            x: tab.shown ? 5 : (tab.width - 20) / 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7
            Item { // Its cover, round (a logo: a film symbol on its colour)
                id: thumbItem
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                readonly property bool logo: thumb.status === Image.Ready && thumb.implicitWidth > thumb.implicitHeight * root.logoRatio
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: ColorUtils.mix(tabTint.accent, "black", 0.6)
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: thumbItem.logo || thumb.status !== Image.Ready
                        text: thumbItem.logo ? "movie" : "music_note"
                        fill: 1; iconSize: 12
                        color: tabTint.accent
                    }
                }
                ClippingRectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    visible: !thumbItem.logo
                    Image {
                        id: thumb
                        anchors.fill: parent
                        source: tab.art
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(40, 40)
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border { width: 1; color: Qt.rgba(1, 1, 1, 0.18) }
                }
            }
            StyledText {
                visible: tab.shown
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, Math.max(40, tabs.nameRoom))
                elide: Text.ElideRight
                text: root.labelOf(tab.modelData)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: "white"
            }
            MaterialSymbol {
                visible: tab.shown
                anchors.verticalCenter: parent.verticalCenter
                text: root.isPlaying ? "graphic_eq" : "pause"
                fill: 1; iconSize: 14
                color: ColorUtils.mix(root.accent, "white", 0.4)
                // A new symbol (play ↔ pause) springs in from half size
                onTextChanged: tabSymbolPop.restart()
                NumberAnimation on scale { id: tabSymbolPop; running: false; from: 0.5; to: 1; duration: 280; easing.type: Easing.OutBack }
            }
        }
        Rectangle { // Another player playing: a dot under its cover
            visible: !tab.shown && (tab.modelData?.isPlaying ?? false)
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 }
            width: 4; height: 4; radius: 2
            color: tabTint.accent
        }
        MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !tab.shown
            cursorShape: Qt.PointingHandCursor
            onClicked: root.chose(tab.modelData)
        }
        StyledToolTip {
            extraVisibleCondition: tabMouse.containsMouse
            text: root.labelOf(tab.modelData) + " · " + (StringUtils.cleanMusicTitle(tab.modelData?.trackTitle, tab.modelData?.trackArtist) || Translation.tr("Untitled"))
        }
    }

    // One flat piece of a row, white on the card whatever the theme: 5 px corners where it meets a neighbour, round at
    // the row's outer ends. `active` (on) tinted in the cover's colour, `pointed` a shade up
    component Piece: Rectangle {
        property real roundLeft: 5
        property real roundRight: 5
        property bool active: false
        property bool pointed: false
        topLeftRadius: roundLeft
        bottomLeftRadius: roundLeft
        topRightRadius: roundRight
        bottomRightRadius: roundRight
        color: active ? ColorUtils.transparentize(root.accent, pointed ? 0.72 : 0.8) : Qt.rgba(1, 1, 1, pointed ? 0.12 : 0.065)
        border { width: 1; color: active ? ColorUtils.transparentize(root.accent, 0.7) : Qt.rgba(1, 1, 1, 0.085) }
        Behavior on color { ColorAnimation { duration: 150 } }
    }

    // Previous or next: its half of the middle piece, the symbol halfway between play and the piece's end
    component Skip: MouseArea {
        id: skip
        property string iconName
        property bool next: false
        x: next ? parent.width / 2 : 0
        width: parent.width / 2
        height: parent.height
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle { // Pointed at: its half a shade up
            anchors.fill: parent
            topLeftRadius: skip.next ? 0 : 5
            bottomLeftRadius: topLeftRadius
            topRightRadius: skip.next ? 5 : 0
            bottomRightRadius: topRightRadius
            color: Qt.rgba(1, 1, 1, skip.containsMouse ? 0.06 : 0)
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        MaterialSymbol {
            readonly property real middle: (skip.width - 27) / 2 // Of the half, less what play covers
            x: Math.round((skip.next ? 27 + middle : middle) - width / 2)
            anchors.verticalCenter: parent.verticalCenter
            text: skip.iconName
            fill: 1
            iconSize: 22
            color: "white"
            opacity: skip.enabled ? 1 : 0.35
            scale: skip.pressed ? 0.88 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }

    // A piece that's a button: quiet until it's on (`active`) or pointed at
    component Segment: MouseArea {
        id: seg
        property string iconName
        property int iconSize: 18
        property real roundLeft: 5
        property real roundRight: 5
        property bool active: false
        property color iconColor: active ? ColorUtils.mix(root.accent, "white", 0.8) : "white"
        property string tip: ""
        height: root.segmentHeight
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Piece {
            anchors.fill: parent
            roundLeft: seg.roundLeft
            roundRight: seg.roundRight
            active: seg.active
            pointed: seg.containsMouse
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: seg.iconName
            fill: 1
            iconSize: seg.iconSize
            color: seg.iconColor
            opacity: !seg.enabled ? 0.35 : seg.active || seg.containsMouse || seg.tip !== "" ? 1 : 0.7
            scale: seg.pressed ? 0.88 : 1 // Pressed, it gives a little
            Behavior on opacity { NumberAnimation { duration: 150 } }
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
        StyledToolTip {
            extraVisibleCondition: seg.tip !== "" && seg.containsMouse
            text: seg.tip
        }
    }
}
