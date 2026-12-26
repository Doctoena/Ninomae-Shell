import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import qs
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris

/**
 * Bar player, in the middle of the bar while something plays, on three joined pieces (BarContent): the cover's and the
 * track's, both lit in the colour of the cover (CoverTint), and the words' between them. The cover, round, is the
 * play/pause button: pointed at or paused, it darkens with play/pause on it. Then one line: the title, a dot, the
 * artist in a soft shade of the cover's colour. Last the track in steps, as in the media drawer, or a visualizer, or
 * neither (Settings → Bar: media.barVisualizer, media.barSteps; or a narrow screen). Without the steps, the track is a
 * fine ring round the cover. No steps or ring without a length (a stream).
 * Left click opens the media panel (previous / next are there), middle click plays/pauses, right click (or mouse
 * forward) skips, mouse back goes to the previous track.
 */
Item {
    id: root
    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    // The last player closed: the bar fades the player out, so the last track stays on it (title, artist, cover) until
    // it's gone rather than emptying as it fades. A player coming back while it's hidden starts afresh
    readonly property bool gone: activePlayer === null
    onActivePlayerChanged: if (activePlayer && (parent?.opacity ?? 1) === 0) { // The bar fades the slot it sits in
        trackSwap.stop();
        changing = false;
        swapOpacity = 1;
        settle();
        shownArt = displayedArtFilePath;
    }
    // Held with the rest while the closed player fades out: the cover didn't flip to its ▶ as it went
    readonly property bool livePlaying: activePlayer?.isPlaying ?? false
    property bool lastPlaying: false // Set on each change while there's a player; kept once it's gone
    onLivePlayingChanged: if (!gone) lastPlaying = livePlaying
    readonly property bool isPlaying: gone ? lastPlaying : livePlaying
    readonly property string cleanedTitle: StringUtils.cleanMusicTitle(activePlayer?.trackTitle, activePlayer?.trackArtist)
    readonly property string artistText: (activePlayer?.trackArtist ?? "") || AppSearch.playerName(activePlayer)
    // Kept through the gaps where a browser drops the length (TrackTiming.qml); none at all: no steps or ring
    TrackTiming { id: timing; player: root.activePlayer }
    readonly property real maxMediaWidth: 420
    // The cover's colour as it glides between tracks: the cover's segment behind the player is lit with it (BarContent)
    readonly property color accentColour: accentFade.color
    // The track: in steps where there's room for them (and they're on), else a ring round the cover. Held while a closed player fades out, as the rest
    property bool roomForSteps: true
    readonly property real liveFraction: timing.length > 0 ? timing.position / timing.length : 0
    property bool hasTrack: false
    readonly property bool showSoundBars: roomForSteps && Config.options.media.barVisualizer && AudioBars.usable
    readonly property bool showSteps: hasTrack && roomForSteps && Config.options.media.barSteps && !showSoundBars
    readonly property bool showRing: hasTrack && !showSteps
    property real trackFraction: 0
    function noteTrack() {
        if (activePlayer === null) return;
        hasTrack = timing.hasLength;
        trackFraction = liveFraction;
    }
    onLiveFractionChanged: noteTrack()
    readonly property bool hasLength: timing.hasLength
    onHasLengthChanged: noteTrack()
    // The cover's piece, 3 px, the words', 3 px, the steps' or the visualizer's (BarContent draws them)
    readonly property int coverSegmentWidth: 30
    readonly property int segmentGap: 3
    readonly property real stepsWidth: stepsRoom.width // 0 without either; glides as they come and go
    Item {
        id: stepsRoom
        width: root.showSteps || root.showSoundBars ? steps.implicitWidth + 11 + 14 : 0 // A little more by its round end
        Behavior on width { enabled: (root.parent?.opacity ?? 1) === 1; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    }

    // ── Album art (fetched by services/CoverArt.qml, shared with the media panel and the sidebar) ──
    readonly property string artUrl: activePlayer?.trackArtUrl ?? ""
    readonly property string displayedArtFilePath: CoverArt.coverFor(activePlayer)
    // The cover shown: the last one stays while the next downloads (its path is empty until then), so a track
    // change doesn't flash the note badge in between
    property string shownArt: ""
    function noteArt() { if (!gone && (displayedArtFilePath !== "" || artUrl === "")) shownArt = displayedArtFilePath; }
    // Once both have changed: the path empties before the address does, and a player without a cover kept the last one's
    onDisplayedArtFilePathChanged: Qt.callLater(noteArt)
    onArtUrlChanged: Qt.callLater(noteArt)
    readonly property bool hasArt: shownArt !== ""
    CoverTint { id: tint; cover: root.shownArt }
    // The cover's colours, gliding to the next cover's (through hidden Rectangles' own colour, as in the drawer)
    Rectangle { id: accentFade; visible: false; color: tint.accent; Behavior on color { ColorAnimation { duration: 450; easing.type: Easing.OutCubic } } }
    Rectangle { id: subtextFade; visible: false; color: tint.subtext; Behavior on color { ColorAnimation { duration: 450; easing.type: Easing.OutCubic } } }
    Component.onCompleted: {
        lastPlaying = livePlaying; // Already playing as it loads: the handler only sees later changes
        shownArt = displayedArtFilePath;
        noteTrack();
        settle();
    }

    // ── Track change: the old line slides out fading, the player resizes while the text is away, the new one
    // slides in. The cover crossfades as the new one loads ──
    property string settledTitle: ""
    property string settledArtist: ""
    property bool changing: false // The old title and artist are held while they fade out
    property real swapOpacity: 1 // The words, faded out and back in across a track change
    property real wordsOpacity: 1 // The words, faded first as the bar closes the player (BarContent)
    readonly property string titleShown: changing || gone ? settledTitle : cleanedTitle
    readonly property string artistShown: changing || gone ? settledArtist : artistText
    function settle() {
        settledTitle = cleanedTitle;
        settledArtist = artistText;
    }
    onCleanedTitleChanged: {
        if (gone) return; // Held while it fades out
        if (settledTitle === "") settle(); // The first track: nothing to change from
        else if (!changing && cleanedTitle !== settledTitle) {
            changing = true;
            trackSwap.restart();
        }
    }
    // The artist alone changing (a player filling it in late) just updates. Checked a moment later: a new track's
    // title and artist arrive together, and the title's change has to start the swap first
    onArtistTextChanged: Qt.callLater(() => { if (!gone && !changing && cleanedTitle === settledTitle) settledArtist = artistText; })
    SequentialAnimation {
        id: trackSwap
        ParallelAnimation {
            NumberAnimation { target: root; property: "swapOpacity"; to: 0; duration: 140; easing.type: Easing.InCubic }
            NumberAnimation { target: textShift; property: "x"; to: -6; duration: 140; easing.type: Easing.InCubic }
        }
        ScriptAction { // The new text in place (still unseen): the player's width glides to fit it
            script: {
                root.settle();
                root.changing = false;
                textShift.x = 6;
            }
        }
        PauseAnimation { duration: 90 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "swapOpacity"; to: 1; duration: 240; easing.type: Easing.OutCubic }
            NumberAnimation { target: textShift; property: "x"; to: 0; duration: 240; easing.type: Easing.OutCubic }
        }
    }

    implicitWidth: pill.width + (stepsWidth > 0 ? segmentGap + stepsWidth : 0)
    implicitHeight: pill.height

    Item { // The steps or the visualizer (as wide), cut to their piece as it opens and closes
        x: pill.width + root.segmentGap
        width: root.stepsWidth
        height: parent.height
        clip: width < steps.width + 11 + 14
        visible: width > 0
        SoundBars {
            x: steps.x
            anchors.verticalCenter: parent.verticalCenter
            visible: root.showSoundBars
            active: root.showSoundBars && root.isPlaying && !root.gone && (root.QsWindow.window?.visible ?? false)
            accent: accentFade.color
            opacity: steps.opacity
        }
        TrackSteps {
            id: steps
            visible: !root.showSoundBars
            x: 11
            anchors.verticalCenter: parent.verticalCenter
            height: 14
            fraction: root.trackFraction
            accent: accentFade.color
            unlit: Appearance.ink(0.15)
            playing: root.isPlaying
            opacity: root.wordsOpacity * Math.min(1, root.stepsWidth / implicitWidth)
        }
    }
    Item { // The cover and the words
        id: pill
        anchors.verticalCenter: parent.verticalCenter
        height: 36 // As every part of the bar
        // Rounded up: a fraction of a pixel short and the title elides its last letters
        width: Math.min(root.maxMediaWidth, Math.ceil(contentRow.implicitWidth) + contentRow.anchors.leftMargin + contentRow.anchors.rightMargin)
        // Glides between tracks; not while the bar brings it in (from its empty width it grew with the title elided)
        Behavior on width { enabled: (root.parent?.opacity ?? 1) === 1; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

        MouseArea {
            anchors.fill: parent
            anchors.rightMargin: -(root.implicitWidth - pill.width) // The steps too
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton | Qt.BackButton | Qt.ForwardButton
            onPressed: (event) => {
                if (event.button === Qt.LeftButton) GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen;
                else if (!root.activePlayer) return;
                else if (event.button === Qt.MiddleButton) root.activePlayer.togglePlaying();
                else if (event.button === Qt.BackButton) root.activePlayer.previous();
                else root.activePlayer.next(); // Right / forward
            }
        }

        RowLayout {
            id: contentRow
            // The cover's segment at the very left, then the words 12 px into theirs, and 12 px to its end
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 0; rightMargin: 12 }
            spacing: root.segmentGap + 12

            // ── The cover, round: the play/pause button, on its own piece ──
            Item {
                id: coverButton
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: root.coverSegmentWidth
                implicitHeight: 30
                readonly property bool showControl: playMouse.containsMouse || !root.isPlaying

                UsageRing { // How far through the track, without the steps: from the top, clockwise, over a faint full
                    // circle, 2 px inside the piece's round end
                    x: 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    size: 26
                    stroke: 1.5
                    fraction: root.trackFraction
                    colour: accentFade.color
                    trackColour: ColorUtils.transparentize(accentFade.color, 0.82)
                    icon: ""
                    visible: opacity > 0
                    opacity: !root.showRing ? 0 : root.isPlaying ? 1 : 0.55
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                }
                Item { // Concentric with the piece's round end, a little smaller in the ring (even sizes: an odd one sat half a pixel off)
                    anchors.centerIn: parent
                    width: root.showRing ? 20 : 24
                    height: width
                    Rectangle { // Badge when there's no art
                        anchors.fill: parent
                        radius: width / 2
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                        visible: !root.hasArt
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "music_note"
                            fill: 1
                            iconSize: 14
                            color: Appearance.colors.colPrimary
                            opacity: coverButton.showControl ? 0 : 1
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                    }
                    ClippingRectangle { // The cover
                        anchors.fill: parent
                        radius: width / 2
                        color: "transparent"
                        visible: root.hasArt
                        // Two covers crossfading: the new one fades in over the old, which then lets go of its picture
                        // Cached: covers are stored by their URL's hash, so a file never changes under its name, and
                        // the old cover comes back from memory at once rather than being read again mid-swap
                        Image {
                            id: oldCover
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(48, 48)
                        }
                        StyledImage {
                            id: cover
                            anchors.fill: parent
                            source: root.shownArt
                            fillMode: Image.PreserveAspectCrop
                            retainWhileLoading: false // Empty until the new one's ready, so it can fade in over the old
                            sourceSize: Qt.size(48, 48)
                            property string lastSource: ""
                            onSourceChanged: {
                                oldCover.source = lastSource;
                                lastSource = source;
                            }
                            onStatusChanged: if (status === Image.Ready) oldCoverRelease.restart()
                            Timer { id: oldCoverRelease; interval: 600; onTriggered: oldCover.source = "" }
                        }
                    }
                    Rectangle { // Darkening, with play/pause on it, when pointed at or paused
                        anchors.fill: parent
                        radius: width / 2
                        color: "black"
                        opacity: coverButton.showControl ? (playMouse.pressed ? 0.7 : 0.55) : 0
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: root.isPlaying ? "pause" : "play_arrow"
                        fill: 1
                        iconSize: 16
                        color: "white"
                        opacity: coverButton.showControl ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                        // A new symbol (play ↔ pause) springs in from half size. A handler, not a Behavior on text:
                        // StyledText already has one of those
                        onTextChanged: playSymbolPop.restart()
                        NumberAnimation on scale { id: playSymbolPop; running: false; from: 0.5; to: 1; duration: 280; easing.type: Easing.OutBack }
                    }
                }
                MouseArea {
                    id: playMouse
                    anchors.fill: parent // The whole segment
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activePlayer?.togglePlaying()
                }
            }

            // ── One line: the title, a dot, the artist (they slide across on a track change, see trackSwap) ──
            RowLayout {
                opacity: root.swapOpacity * root.wordsOpacity
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                spacing: 6
                transform: Translate { id: textShift }
                StyledText {
                    // Whole pixels, rounded up: the layout rounds widths, and a title a fraction of a pixel short of its
                    // text elides its last letters ("Bagga…"). It still shrinks when the player hits its widest
                    Layout.fillWidth: true
                    Layout.preferredWidth: Math.ceil(implicitWidth)
                    Layout.maximumWidth: Math.ceil(implicitWidth)
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    // Not the main font's own weight axis: it won over font.weight, so the title was measured at one
                    // weight and drawn wider at another, and lost its last letters
                    font.variableAxes: Appearance.font.variableAxes.numbersMedium
                    color: Appearance.colors.colOnLayer0
                    opacity: root.isPlaying ? 1 : Appearance.fadePast
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    elide: Text.ElideRight
                    text: root.titleShown
                }
                Rectangle {
                    visible: artist.text.length > 0
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 3
                    implicitHeight: 3
                    radius: 1.5
                    color: Appearance.colors.colOnLayer0
                    opacity: 0.4
                }
                StyledText {
                    id: artist
                    visible: text.length > 0
                    Layout.preferredWidth: Math.ceil(implicitWidth)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: subtextFade.color
                    opacity: root.isPlaying ? 1 : Appearance.fadePast
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    text: root.artistShown
                }
            }
        }
    }
}
