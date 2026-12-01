import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// The in-game overlay's clips and screenshots from this session, in their own panel down the right: how many of
// each and buttons to their folders, whether the replay is recording (and its key), then the newest big with its
// Open / Copy / Trash in a capsule under it, and the next ones small. With more than three, the last small tile shows
// them all, three to a row, scrolling within maxHeight. A tile opens the overlay's viewer (openCapture). None yet:
// what the keys do
OverlayPanel {
    id: root
    property var captures: [] // [{ kind: "clip" | "shot", path, thumb (clips), duration (clips), … }], newest first
    property string clipsFolder: ""
    property string shotsFolder: ""
    property real maxHeight: 1000
    property bool showAll: false
    signal openCapture(int index)
    signal openFolder(string folder)
    signal trashed(string path)
    readonly property int clipCount: captures.filter(c => c.kind === "clip").length
    readonly property int shotCount: captures.length - clipCount
    readonly property var newest: captures[0] ?? null
    readonly property var rest: captures.slice(1)
    // Small tiles: all the rest, or the next two (and "All" on the third when there are more)
    readonly property bool hasMore: rest.length > 3
    readonly property var smallTiles: showAll || !hasMore ? rest : rest.slice(0, 2)
    onCapturesChanged: if (!hasMore) showAll = false
    readonly property real smallWidth: (column.width - 16) / 3
    readonly property real smallHeight: Math.round(smallWidth * 9 / 16)
    implicitHeight: Math.min(maxHeight, column.implicitHeight + 28)

    function lengthText(c) {
        return `${Math.floor(c.duration / 60)}:${String(Math.floor(c.duration % 60)).padStart(2, "0")}`;
    }
    function timeText(c) { return Qt.formatTime(new Date(c.time), Config.options?.time?.format ?? "h:mm ap").replace(/\s*[ap]m$/i, ""); }
    readonly property string replayText: GameClips.recording ? Translation.tr("saves the last %1 s").arg(GameClips.seconds)
        : GameClips.enabled ? Translation.tr("records once a game is running") : Translation.tr("clips are off in Settings → In game")
    function agoText(c) {
        const minutes = Math.floor((Date.now() - c.time) / 60000);
        return minutes < 1 ? Translation.tr("just now") : minutes < 60 ? Translation.tr("%1 min ago").arg(minutes)
            : Translation.tr("%1 h ago").arg(Math.floor(minutes / 60));
    }

    CaptureActions {
        id: actions
        onTrashed: path => root.trashed(path)
    }
    property string trashArmedPath: "" // Trash asks twice, as the viewer's
    Timer { id: trashDisarm; interval: 4000; onTriggered: root.trashArmedPath = "" }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 8

        OverlayPanelHead {
            Layout.fillWidth: true
            icon: "photo_library"
            title: Translation.tr("Captures")
            detail: root.captures.length === 0 ? Translation.tr("None yet this session")
                : [root.clipCount === 1 ? Translation.tr("1 clip") : root.clipCount > 1 ? Translation.tr("%1 clips").arg(root.clipCount) : "",
                   root.shotCount === 1 ? Translation.tr("1 screenshot") : root.shotCount > 1 ? Translation.tr("%1 screenshots").arg(root.shotCount) : ""]
                    .filter(t => t).join("  ·  ")
            OverlayChip {
                visible: root.clipsFolder !== ""
                iconName: "movie"
                tip: Translation.tr("Clips folder")
                onClicked: root.openFolder(root.clipsFolder)
            }
            OverlayChip {
                visible: root.shotsFolder !== ""
                iconName: "image"
                tip: Translation.tr("Screenshots folder")
                onClicked: root.openFolder(root.shotsFolder)
            }
        }

        Rectangle { // The replay: recording (lit red), or why not. With nothing yet, the card below says it
            id: replay
            readonly property color tint: GameClips.recording ? Appearance.colors.colError : Appearance.colors.colSubtext
            Layout.fillWidth: true
            visible: root.newest !== null
            implicitHeight: 38
            radius: height / 2
            color: GameClips.recording ? "transparent" : Appearance.ink(0.05)
            LitCapsule {
                anchors.fill: parent
                visible: GameClips.recording
                colour: replay.tint
                strength: 1.4
            }
            RowLayout {
                anchors { left: parent.left; right: parent.right; leftMargin: 4; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 8
                RecordRound { size: 30 }
                StyledText {
                    text: GameClips.recording ? Translation.tr("Replay on") : Translation.tr("Replay off")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colInk
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.replayText
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: GameClips.recording ? ColorUtils.mix(replay.tint, Appearance.colors.colInk, 0.35) : Appearance.colors.colSubtext
                }
                RoundKey { // The clip key
                    visible: GameClips.recording
                    key: Translation.tr("%1 key").arg(GameClips.keyLabel)
                }
            }
        }

        GlassWell { // None yet: what the keys do
            id: none
            Layout.fillWidth: true
            visible: root.newest === null
            implicitHeight: 104
            radius: 22
            clip: true
            Halo {
                visible: GameClips.recording
                colour: Appearance.colors.colError
                strength: 0.25
                reach: 44
                centreX: noneRound.x + noneRound.width / 2
                centreY: noneRound.y + noneRound.height / 2
            }
            RecordRound {
                id: noneRound
                x: 26
                anchors.verticalCenter: parent.verticalCenter
                size: 52
            }
            ColumnLayout {
                anchors { left: noneRound.right; right: parent.right; leftMargin: 20; rightMargin: 16; verticalCenter: parent.verticalCenter }
                spacing: 4
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: Translation.tr("Nothing captured yet")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colInk
                }
                KeyLine { key: GameClips.recording ? Translation.tr("%1 key").arg(GameClips.keyLabel) : ""; text: GameClips.recording ? root.replayText : Translation.tr("Replay off: %1").arg(root.replayText) }
                KeyLine { key: Translation.tr("%1 key").arg("F12"); text: Translation.tr("takes a screenshot") }
            }
        }

        // ── The newest, big ──
        ClippingRectangle {
            id: big
            Layout.fillWidth: true
            visible: root.newest !== null
            implicitHeight: Math.round(width * 9 / 16)
            radius: 22
            color: Appearance.ink(0.05)
            readonly property bool isClip: root.newest?.kind === "clip"
            readonly property bool armed: root.newest !== null && root.trashArmedPath === root.newest.path
            Image {
                anchors.fill: parent
                source: root.newest === null ? "" : big.isClip ? (root.newest.thumb ? "file://" + root.newest.thumb : "") : "file://" + root.newest.path
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 768
            }
            Rim { radius: 22; pointed: bigMouse.containsMouse }
            MouseArea {
                id: bigMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openCapture(0)
            }
            Row { // What it is, when, and how big
                anchors { left: parent.left; bottom: parent.bottom; margins: 10 }
                spacing: 6
                OverlayTag {
                    lit: true
                    symbol: big.isClip ? "movie" : "photo_camera"
                    text: root.newest === null ? "" : Translation.tr("Newest  ·  %1").arg(root.agoText(root.newest))
                }
                OverlayTag {
                    visible: text !== ""
                    text: root.newest === null ? "" : big.isClip ? root.lengthText(root.newest)
                        : root.newest.width > 0 ? `${root.newest.width} × ${root.newest.height}` : ""
                }
            }
            Rectangle { // A clip plays
                visible: big.isClip
                anchors.centerIn: parent
                width: 52
                height: 52
                radius: 26
                color: Qt.rgba(0, 0, 0, bigMouse.containsMouse ? 0.65 : 0.45)
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.2) }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "play_arrow"
                    iconSize: 32
                    fill: 1
                    color: "white"
                }
            }
        }
        GlassStrip { // What can be done with it
            Layout.fillWidth: true
            visible: root.newest !== null
            StripAction {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                first: true
                lit: true
                symbol: "open_in_new"
                label: Translation.tr("Open")
                tip: big.isClip ? Translation.tr("Open in the video player") : Translation.tr("Open in the image viewer")
                onClicked: actions.open(root.newest)
            }
            StripAction {
                readonly property bool copied: actions.copiedPath !== "" && actions.copiedPath === root.newest?.path
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                symbol: copied ? "check" : "content_copy"
                label: copied ? Translation.tr("Copied") : Translation.tr("Copy")
                tip: big.isClip ? Translation.tr("Copy the clip") : Translation.tr("Copy the screenshot")
                onClicked: actions.copy(root.newest)
            }
            TrashAction {
                armed: big.armed
                onClicked: {
                    if (!big.armed) {
                        root.trashArmedPath = root.newest.path;
                        trashDisarm.restart();
                        return;
                    }
                    root.trashArmedPath = "";
                    actions.trash(root.newest);
                }
            }
        }

        // ── The next ones, small, three to a row (all of them once "All" is chosen, scrolling) ──
        StyledFlickable {
            Layout.fillWidth: true
            visible: root.rest.length > 0
            implicitHeight: Math.min(grid.implicitHeight, root.maxHeight - 28 - y)
            contentHeight: grid.implicitHeight
            clip: true
            interactive: contentHeight > height
            Grid {
                id: grid
                width: parent.width
                columns: 3
                spacing: 8
                Repeater {
                    model: root.smallTiles
                    ClippingRectangle {
                        id: tile
                        required property var modelData
                        required property int index
                        width: root.smallWidth
                        height: root.smallHeight
                        radius: 16
                        color: Appearance.ink(0.05)
                        Image {
                            anchors.fill: parent
                            source: tile.modelData.kind === "shot" ? "file://" + tile.modelData.path
                                : tile.modelData.thumb ? "file://" + tile.modelData.thumb : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 256
                        }
                        Rim { radius: 16; pointed: tileMouse.containsMouse }
                        OverlayTag { // A clip and its length, a screenshot
                            anchors { left: parent.left; bottom: parent.bottom; margins: 5 }
                            implicitHeight: 20
                            symbol: tile.modelData.kind === "clip" ? "play_arrow" : "photo_camera"
                            text: tile.modelData.kind === "clip" ? root.lengthText(tile.modelData) : root.timeText(tile.modelData)
                        }
                        MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openCapture(tile.index + 1)
                        }
                    }
                }
                RippleButton { // All of them, or back to a few
                    visible: root.hasMore
                    width: root.smallWidth
                    height: root.smallHeight
                    padding: 0
                    horizontalPadding: 0
                    buttonRadius: 16
                    colBackground: Appearance.ink(0.05)
                    colBackgroundHover: Appearance.ink(0.1)
                    colRipple: Appearance.ink(0.16)
                    onClicked: root.showAll = !root.showAll
                    contentItem: Item {
                        Rim { radius: 16 }
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 1
                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.showAll ? "unfold_less" : "grid_view"
                                iconSize: 18
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.showAll ? Translation.tr("Fewer") : Translation.tr("All %1").arg(root.captures.length)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }
        }
    }

    component Rim: Rectangle { // A picture's fine rim, in the accent while pointed at
        property bool pointed: false
        anchors.fill: parent
        color: "transparent"
        border { width: pointed ? 2 : 1; color: pointed ? Appearance.colors.colPrimary : Qt.rgba(1, 1, 1, 0.14) }
    }
    component RecordRound: Rectangle { // Red while the replay records
        property real size: 30
        implicitWidth: size
        implicitHeight: size
        radius: size / 2
        color: GameClips.recording ? Appearance.colors.colError : Appearance.ink(0.1)
        MaterialSymbol {
            anchors.centerIn: parent
            text: "radio_button_checked"
            iconSize: parent.size * 0.54
            color: GameClips.recording ? Appearance.colors.colOnError : Appearance.colors.colSubtext
        }
    }
    component KeyLine: RowLayout {
        id: keyLine
        property string key
        property string text
        spacing: 6
        RoundKey { visible: keyLine.key !== ""; key: keyLine.key }
        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: keyLine.text
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnLayer0
        }
    }
}
