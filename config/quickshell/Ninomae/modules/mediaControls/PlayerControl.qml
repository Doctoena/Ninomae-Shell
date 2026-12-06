pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import Quickshell.Widgets

/**
 * The media drawer's player card (V4b): one player at a time, the others a tab away. A card filled with the cover's own
 * colours (the cover decoded tiny and stretched, as the game page's frost: no blur shader), dimmed and fading down into
 * the drawer. On it: the cover as a 2:1 banner (a wide logo, as Stremio gives, shown whole on its colours rather than
 * cropped), the players as glass tabs over its top (the shown one named, the others their covers) and Open at the far
 * end, the title and the artist (in the cover's colour, CoverTint) on a shade at its foot; the seek bar as a segment
 * with the times at its ends (none without a length); then the controls and the app's own volume (its PipeWire streams,
 * matched by app name) as one row of joined segments, as the bar's.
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
    // A wide picture is a title logo (Stremio's), not a cover: shown whole, not cropped to the banner. Read off the
    // card's tiny frost (the cover's own fill mode follows this)
    readonly property bool artIsLogo: frost.status === Image.Ready && frost.implicitWidth > frost.implicitHeight * 1.5
    CoverTint { id: tint; overDark: true; cover: root.displayedArtFilePath }
    // The colours glide to the next cover's. Each through a hidden Rectangle's own colour: a Behavior on a custom
    // property at this item's root crashed quickshell (QQmlData::deferData) whenever the drawer opened
    readonly property color pieceColor: pieceFade.color // The card while there's no picture
    readonly property color accent: accentFade.color
    readonly property color subtext: subtextFade.color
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

        // ── The cover as a 2:1 banner: the tabs and Open over its top, the titles on a shade at its foot ──
        Item {
            id: banner
            Layout.fillWidth: true
            implicitHeight: Math.round(width / 2) + 14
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
                Rectangle { // Paused: dimmed (not a logo: it has the dark round it already)
                    anchors.fill: parent
                    color: "black"
                    opacity: root.isPlaying || root.artIsLogo ? 0 : 0.3
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                }
                Rectangle { // The shade the titles sit on
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: parent.height * 0.6
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 0.55; color: Qt.rgba(0, 0, 0, 0.6) }
                        GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.8) }
                    }
                }
                // Two covers crossfade on a new track: the new one fades in over the old, which then lets its
                // picture go. A cover fills the banner; a logo sits whole between the tabs and the titles
                Item {
                    id: coverArea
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
                        onStatusChanged: if (status === Image.Ready) oldCoverRelease.restart()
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
                    font.weight: Font.Bold
                    font.variableAxes: ({}) // Not the main font's weight axis: it won over font.weight
                    color: "white"
                    elide: Text.ElideRight
                    text: root.shownTitle
                }
                StyledText {
                    Layout.fillWidth: true
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.Medium
                    font.variableAxes: ({})
                    color: ColorUtils.mix(root.accent, "white", 0.7)
                    elide: Text.ElideRight
                    visible: text.length > 0
                    text: root.shownArtist
                }
            }
        }

        // ── The seek bar, a segment: a lit fill, the time gone on it and the time left at the end. None without a
        // length (a stream, Stremio): nothing to show or seek ──
        Item {
            id: seek
            Layout.fillWidth: true
            visible: root.hasLength
            implicitHeight: 26
            // Where the pointer has it while held, and for a moment after letting go, until the player has caught up
            // (else the fill snaps back to the old place first); -1 follows the track
            property real held: -1
            readonly property real fraction: held >= 0 ? held : root.progress
            readonly property real at: fraction * timing.length
            Timer { id: holdRelease; interval: 600; onTriggered: seek.held = -1 }
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Qt.rgba(1, 1, 1, seekArea.containsMouse ? 0.1 : 0.07)
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.1) }
                Behavior on color { ColorAnimation { duration: 150 } }
            }
            Rectangle {
                x: 3
                y: 3
                width: Math.max(timeGone.implicitWidth + 18, (parent.width - 6) * seek.fraction)
                height: parent.height - 6
                radius: height / 2
                color: ColorUtils.transparentize(root.accent, 0.35)
                EdgeLight {
                    anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 8; rightMargin: 8 }
                    strength: 0.4
                }
            }
            TimeText {
                id: timeGone
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                font.weight: Font.DemiBold
                color: "white"
                text: StringUtils.friendlyTimeForSeconds(seek.at)
            }
            TimeText {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                text: "-" + StringUtils.friendlyTimeForSeconds(Math.max(0, timing.length - seek.at))
            }
            MouseArea { // Drag or click to seek; the track jumps there on release (no scroll: a stray one shouldn't jump it)
                id: seekArea
                anchors.fill: parent
                enabled: root.canSeek
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true
                function fractionAt(x) { return Math.max(0, Math.min(1, x / width)); }
                onPressed: event => { holdRelease.stop(); seek.held = fractionAt(event.x); }
                onPositionChanged: event => { if (pressed) seek.held = fractionAt(event.x); }
                onReleased: {
                    root.player.position = seek.at;
                    holdRelease.restart();
                }
            }
        }

        // ── One row of joined segments: the controls (play / pause lit), then the app's volume ──
        Item {
            id: controls
            Layout.fillWidth: true
            implicitHeight: root.segmentHeight
            // The controls' share of the row: all of it without a volume
            readonly property real controlsWidth: root.hasVolume ? 238 : width
            Row {
            spacing: root.segmentGap
            Segment { // Shuffle: always there, dimmed for players that can't (browsers)
                share: 0.17
                roundStart: true
                quiet: true
                enabled: root.canShuffle
                active: root.player?.shuffle ?? false
                iconName: "shuffle"
                onClicked: root.player.shuffle = !root.player.shuffle
            }
            Segment {
                share: 0.2
                iconName: "skip_previous"
                enabled: root.player?.canGoPrevious ?? false
                onClicked: root.player.previous()
            }
            Segment { // Play / pause: the lit part
                share: 0.26
                lit: true
                iconName: root.isPlaying ? "pause" : "play_arrow"
                onClicked: root.player?.togglePlaying()
            }
            Segment {
                share: 0.2
                iconName: "skip_next"
                enabled: root.player?.canGoNext ?? false
                onClicked: root.player.next()
            }
            Segment { // Repeat: off → playlist → track. Always there, dimmed for players that can't
                share: 0.17
                roundEnd: !root.hasVolume
                quiet: true
                enabled: root.canLoop
                active: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                iconName: root.player?.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                onClicked: {
                    const s = root.player.loopState;
                    root.player.loopState = s === MprisLoopState.None ? MprisLoopState.Playlist
                        : s === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
                }
            }
            LitSlider { // The app's volume, joined on: the speaker mutes it
                visible: root.hasVolume
                width: controls.width - controls.controlsWidth - root.segmentGap
                height: root.segmentHeight
                startRadius: 5
                figureSize: Appearance.font.pixelSize.smaller // As the seek bar's times above it
                overDark: true
                colour: Qt.rgba(1, 1, 1, 0.85)
                ink: Qt.rgba(0.08, 0.07, 0.1, 1) // Near black on the white fill (the accent's dark ink went purple)
                symbol: root.muted || root.volume === 0 ? "volume_off" : "volume_up"
                canMute: true
                dimmed: root.muted
                tip: root.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
                level: root.volume
                onMoved: value => Audio.setAppVolume(root.streams, value)
                onMuteClicked: {
                    const mute = !root.muted;
                    root.streams.forEach(n => { if (n.audio) n.audio.muted = mute; });
                }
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
        font.variableAxes: ({}) // Not Roboto Flex's tuning (its light wght would win over font.weight)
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
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 8; rightMargin: 8 }
            strength: tab.shown ? 0.45 : 0.2
        }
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
                readonly property bool logo: thumb.status === Image.Ready && thumb.implicitWidth > thumb.implicitHeight * 1.5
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

    // A part of the controls' row, a segment as the bar's: its share of the controls' width; round at the row's outer
    // ends, 5 px where it meets a neighbour. `lit` (play / pause) in the cover's colour with a top light, `quiet` ones
    // (shuffle, repeat) small and dim until they're on (`active`, lit in the cover's colour)
    component Segment: Rectangle {
        id: seg
        property string iconName
        property real share: 0.2
        property bool lit: false
        property bool quiet: false
        property bool active: false
        property bool roundStart: false
        property bool roundEnd: false
        signal clicked()
        width: controls.controlsWidth * share - (roundStart ? 0 : root.segmentGap)
        height: root.segmentHeight
        topLeftRadius: roundStart ? height / 2 : 5
        bottomLeftRadius: topLeftRadius
        topRightRadius: roundEnd ? height / 2 : 5
        bottomRightRadius: topRightRadius
        opacity: enabled ? 1 : 0.4
        color: lit ? ColorUtils.transparentize(root.accent, segMouse.containsMouse ? 0.38 : 0.5)
            : active ? ColorUtils.transparentize(root.accent, 0.72)
            : Qt.rgba(1, 1, 1, segMouse.containsMouse ? 0.12 : 0.07)
        border { width: 1; color: lit || active ? ColorUtils.transparentize(root.accent, 0.5) : Qt.rgba(1, 1, 1, 0.1) }
        Behavior on color { ColorAnimation { duration: 150 } }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 8; rightMargin: 8 }
            strength: seg.lit ? 0.45 : 0.25
        }
        Item { // Pressed, the symbol gives a little
            anchors.fill: parent
            scale: segMouse.pressed ? 0.9 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            MaterialSymbol {
                anchors.centerIn: parent
                text: seg.iconName
                fill: 1
                iconSize: seg.lit ? 26 : seg.quiet ? 18 : 22
                color: seg.active ? ColorUtils.mix(root.accent, "white", 0.4) : "white"
                opacity: seg.active || !seg.quiet || segMouse.containsMouse ? 1 : 0.6
                Behavior on opacity { NumberAnimation { duration: 150 } }
                // A new symbol (play ↔ pause) springs in from half size. A handler, not a Behavior on text:
                // StyledText already has one of those
                onTextChanged: if (seg.lit) symbolPop.restart()
                NumberAnimation on scale { id: symbolPop; running: false; from: 0.5; to: 1; duration: 280; easing.type: Easing.OutBack }
            }
        }
        MouseArea {
            id: segMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: seg.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: seg.clicked()
        }
    }
}
