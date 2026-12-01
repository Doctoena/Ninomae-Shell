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
 * One player in the media drawer (P3c), a card filled with its cover's own colours (the cover decoded tiny and
 * stretched, as the game page's frost: no blur shader), dimmed and fading down into the drawer. On it: the cover as a
 * 16:9 banner, the app in a lit chip and Open in its top corners, the title and the artist (in the cover's colour,
 * CoverTint) on a shade at its foot; the seek bar, a thick lit capsule with the time gone on its fill and the time left
 * at its end; then one row: the controls as a segmented capsule (shuffle and repeat quiet, play / pause the lit part)
 * and the app's own volume (its PipeWire streams, matched by app name) as a LitSlider.
 */
Item {
    id: root
    required property MprisPlayer player
    property real radius: Appearance.rounding.large // The drawer's bottom corners

    readonly property real padding: 10
    readonly property real outer: Math.max(Appearance.rounding.normal, radius - padding) // The card's corners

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
    CoverTint { id: tint; overDark: true; cover: root.displayedArtFilePath }
    // The colours glide to the next cover's. Each through a hidden Rectangle's own colour: a Behavior on a custom
    // property at this delegate's root crashed quickshell (QQmlData::deferData) whenever the drawer opened
    readonly property color pieceColor: pieceFade.color // The card while there's no picture
    readonly property color accent: accentFade.color
    readonly property color subtext: subtextFade.color
    ColourFade { id: pieceFade; color: tint.surface(Appearance.m3colors.darkmode ? Appearance.colors.colLayer2 : Appearance.colors.colArtShade, 0.2) }
    ColourFade { id: accentFade; color: tint.accent }
    ColourFade { id: subtextFade; color: tint.subtext }

    // ── Which app, and the site for a browser ("Zen Browser · YouTube") ──
    readonly property string appName: AppSearch.playerName(player)
    readonly property string site: {
        const url = String(player?.metadata?.["xesam:url"] ?? "");
        return /music\.youtube\.com/.test(url) ? "YouTube Music" : /youtube\.com|youtu\.be/.test(url) ? "YouTube"
            : /soundcloud\.com/.test(url) ? "SoundCloud" : /twitch\.tv/.test(url) ? "Twitch" : "";
    }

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

    // ── Title and artist: on a new track the pair fades out sliding left, changes, and fades back in. As one
    // block: StyledText's own change animation slides each line back to where it was first made, which in a
    // layout is the top (the artist landed on the title) ──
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
        Image { // The cover decoded tiny and stretched: its colours, softly blurred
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
        spacing: 10

        // ── The cover as a 16:9 banner: the app and Open on its top corners, the titles on a shade at its foot ──
        Item {
            id: banner
            Layout.fillWidth: true
            implicitHeight: Math.round(width * 9 / 16)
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
                // Two covers crossfade on a new track: the new one fades in over the old, which then lets its
                // picture go
                Image {
                    id: oldCover
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: cover.sourceSize
                }
                StyledImage {
                    id: cover
                    anchors.fill: parent
                    source: root.displayedArtFilePath
                    fillMode: Image.PreserveAspectCrop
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
                Rectangle { // Paused: dimmed
                    anchors.fill: parent
                    color: "black"
                    opacity: root.isPlaying ? 0 : 0.3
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
            }
            Rectangle { // The rim
                anchors.fill: parent
                radius: banner.radius
                color: "transparent"
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.12) }
            }
            LitCapsule { // The app (and site), lit in the cover's colour; its symbol says whether it's playing
                x: 12; y: 12
                width: Math.min(appRow.implicitWidth + 20, banner.width - 70)
                height: 24
                colour: root.accent
                strength: 1.2
                overDark: true
                Rectangle { // A light theme's: the cover alone is too bright behind it
                    z: -1
                    visible: !Appearance.m3colors.darkmode
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.rgba(0, 0, 0, 0.5)
                }
                Row {
                    id: appRow
                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.isPlaying ? "graphic_eq" : "pause"
                        fill: 1; iconSize: 14; color: root.accent
                        // A new symbol (play ↔ pause) springs in from half size
                        onTextChanged: sourceSymbolPop.restart()
                        NumberAnimation on scale { id: sourceSymbolPop; running: false; from: 0.5; to: 1; duration: 280; easing.type: Easing.OutBack }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, banner.width - 116)
                        elide: Text.ElideRight
                        text: root.site || root.appName || Translation.tr("Player")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.DemiBold
                        color: ColorUtils.mix(root.accent, "white", 0.55)
                    }
                }
            }
            Rectangle { // Open: the app's window
                visible: root.canOpen
                anchors { right: parent.right; top: parent.top; margins: 12 }
                width: 30; height: 30; radius: 15
                color: Qt.rgba(0, 0, 0, openMouse.containsMouse ? 0.5 : 0.35)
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
                spacing: 1
                transform: Translate { id: titleShift }
                StyledText {
                    Layout.fillWidth: true
                    font.pixelSize: 24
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

        // ── The seek bar: a thick lit capsule, the time gone on its fill, the time left at its end ──
        Item {
            id: seek
            Layout.fillWidth: true
            implicitHeight: 28
            opacity: root.hasLength ? 1 : 0.4
            // Where the pointer has it while held, and for a moment after letting go, until the player has caught up
            // (else the fill snaps back to the old place first); -1 follows the track
            property real held: -1
            readonly property real fraction: held >= 0 ? held : root.progress
            readonly property real at: fraction * timing.length
            Timer { id: holdRelease; interval: 600; onTriggered: seek.held = -1 }
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Qt.rgba(1, 1, 1, seekArea.containsMouse ? 0.08 : 0.05)
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.1) }
                Behavior on color { ColorAnimation { duration: 150 } }
            }
            Rectangle {
                width: Math.max(timeGone.implicitWidth + 24, parent.width * seek.fraction)
                height: parent.height
                radius: height / 2
                visible: root.hasLength
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: ColorUtils.transparentize(root.accent, 0.6) }
                    GradientStop { position: 1; color: ColorUtils.transparentize(root.accent, 0.15) }
                }
                EdgeLight {
                    anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
                    strength: 0.45
                }
            }
            TimeText {
                id: timeGone
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: root.hasLength
                font.weight: Font.DemiBold
                color: "white"
                text: StringUtils.friendlyTimeForSeconds(seek.at)
            }
            TimeText {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                visible: root.hasLength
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

        // ── One row: the controls as a segmented capsule, then the app's volume ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Item {
                id: controls
                Layout.fillWidth: !root.hasVolume
                Layout.preferredWidth: 250
                implicitHeight: 44
                Rectangle { // The capsule
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.05)
                    border { width: 1; color: Qt.rgba(1, 1, 1, 0.1) }
                }
                Row {
                    id: segments
                    anchors.fill: parent
                    Segment { // Shuffle: always there, dimmed for players that can't (browsers)
                        share: 0.17
                        quiet: true
                        enabled: root.canShuffle
                        active: root.player?.shuffle ?? false
                        iconName: "shuffle"
                        onClicked: root.player.shuffle = !root.player.shuffle
                    }
                    Segment {
                        share: 0.2
                        divider: true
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
                        divider: true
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
                }
            }
            LitSlider { // The app's volume: the speaker mutes it
                visible: root.hasVolume
                implicitHeight: 44
                overDark: true
                colour: Qt.rgba(1, 1, 1, 0.85)
                ink: Qt.rgba(0.08, 0.07, 0.1, 1) // Near black on the white fill (the accent's dark ink went purple)
                symbol: root.muted || root.volume === 0 ? "volume_off" : "volume_up"
                canMute: true
                dimmed: root.muted
                tip: root.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
                level: root.volume
                onMoved: value => root.streams.forEach(n => { if (n.audio) n.audio.volume = value; })
                onMuteClicked: {
                    const mute = !root.muted;
                    root.streams.forEach(n => { if (n.audio) n.audio.muted = mute; });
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

    // A part of the controls' capsule: its share of the width; `lit` (play / pause) in the cover's colour with a top
    // light, `quiet` ones (shuffle, repeat) small and dim until they're on (`active`, in the cover's colour); a soft
    // capsule when pointed at; `divider` draws the hairline at its left
    component Segment: Item {
        id: seg
        property string iconName
        property real share: 0.2
        property bool lit: false
        property bool quiet: false
        property bool active: false
        property bool divider: false
        signal clicked()
        width: segments.width * share
        height: segments.height
        opacity: enabled ? 1 : 0.35
        LitCapsule {
            visible: seg.lit
            anchors { fill: parent; margins: 4 }
            colour: root.accent
            strength: segMouse.containsMouse ? 2.6 : 2.2
        }
        EdgeLight {
            visible: seg.lit
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14; rightMargin: 14; topMargin: 5 }
            strength: 0.5
        }
        Rectangle { // Pointed at (or on): a soft capsule
            visible: !seg.lit
            anchors { fill: parent; margins: 4 }
            radius: height / 2
            color: seg.active ? ColorUtils.transparentize(root.accent, 0.8)
                : Qt.rgba(1, 1, 1, segMouse.containsMouse ? 0.08 : 0)
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        Rectangle {
            visible: seg.divider
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            width: 1
            height: 16
            color: Qt.rgba(1, 1, 1, 0.12)
        }
        Item { // Pressed, the symbol gives a little
            anchors.fill: parent
            scale: segMouse.pressed ? 0.9 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            MaterialSymbol {
                anchors.centerIn: parent
                text: seg.iconName
                fill: 1
                iconSize: seg.lit ? 28 : seg.quiet ? 18 : 24
                color: seg.active ? root.accent : "white"
                opacity: seg.active || !seg.quiet || segMouse.containsMouse ? 1 : 0.55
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
