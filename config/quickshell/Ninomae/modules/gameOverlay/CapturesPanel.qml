import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// The in-game overlay's clips and screenshots from this session: how many of each and buttons to their folders, then the
// newest with the next two small beside it, joined to its Open, Trim (a clip), Copy and Trash. With more than three, the
// last of those shows them all under it, three to a row. A picture opens the overlay's viewer (openCapture). None yet:
// what the keys do
EdgePanel {
    id: root
    signal putAway()
    signal trim(string path)
    property var captures: [] // [{ kind: "clip" | "shot", path, thumb (clips), duration (clips), … }], newest first
    property string clipsFolder: ""
    property string shotsFolder: ""
    property bool showAll: false
    property real now: Date.now()
    signal openCapture(int index)
    signal openFolder(string folder)
    signal trashed(string path)
    readonly property int clipCount: captures.filter(c => c.kind === "clip").length
    readonly property int shotCount: captures.length - clipCount
    readonly property var newest: captures[0] ?? null
    readonly property var rest: captures.slice(1)
    readonly property bool hasMore: rest.length > 2
    onCapturesChanged: if (!hasMore) showAll = false
    readonly property real smallWidth: Math.floor((width - pad * 2 - 12) / 3)

    function lengthText(c) {
        return `${Math.floor(c.duration / 60)}:${String(Math.floor(c.duration % 60)).padStart(2, "0")}`;
    }
    function timeText(c) { return Qt.formatTime(new Date(c.time), Config.options?.time?.format ?? "h:mm ap").replace(/\s*[ap]m$/i, ""); }
    function agoText(c) {
        const minutes = Math.floor((now - c.time) / 60000);
        return minutes < 1 ? Translation.tr("just now") : minutes < 60 ? Translation.tr("%1 min ago").arg(minutes)
            : Translation.tr("%1 h ago").arg(Math.floor(minutes / 60));
    }

    CaptureActions {
        id: actions
        onTrashed: path => root.trashed(path)
    }
    property string trashArmedPath: "" // Trash asks twice, as the viewer's
    Timer { id: trashDisarm; interval: 4000; onTriggered: root.trashArmedPath = "" }

    PanelHead {
        Layout.fillWidth: true
        icon: "photo_library"
        title: Translation.tr("Captures")
        detail: [root.clipCount === 1 ? Translation.tr("1 clip") : root.clipCount > 1 ? Translation.tr("%1 clips").arg(root.clipCount) : "",
            root.shotCount === 1 ? Translation.tr("1 screenshot") : root.shotCount > 1 ? Translation.tr("%1 screenshots").arg(root.shotCount) : ""]
            .filter(t => t).join(" · ")
        onPutAway: root.putAway()
        HeadButton {
            visible: root.clipsFolder !== ""
            symbol: "movie"
            tip: Translation.tr("Clips folder")
            onClicked: root.openFolder(root.clipsFolder)
        }
        HeadButton {
            visible: root.shotsFolder !== ""
            symbol: "image"
            tip: Translation.tr("Screenshots folder")
            onClicked: root.openFolder(root.shotsFolder)
        }
    }

    // ── None yet: what the keys do. The first also when the replay is off, saying why ──
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.newest === null || !GameClips.recording
        spacing: 3
        KeyRow {
            firstRow: true
            lastRow: root.newest !== null
            symbol: "movie"
            text: GameClips.recording ? Translation.tr("Save the last %1 s").arg(GameClips.seconds) : Translation.tr("Replay off: %1")
                .arg(GameClips.enabled ? Translation.tr("records once a game is running") : Translation.tr("clips are off in Settings → Captures"))
            key: GameClips.recording ? GameClips.keyLabel : ""
        }
        KeyRow {
            visible: root.newest === null
            lastRow: true
            symbol: "photo_camera"
            text: Translation.tr("Take a screenshot")
            key: "F12"
        }
    }

    // ── The newest with the next two beside it, and what can be done with it ──
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.newest !== null
        spacing: 3
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(root.rest.length > 0 ? (root.width - root.pad * 2 - root.smallWidth - 3) * 9 / 16
                : (root.width - root.pad * 2) * 0.52)
            spacing: 3
            ClippingRectangle {
                id: big
                Layout.fillWidth: true
                Layout.fillHeight: true
                topLeftRadius: 18
                topRightRadius: root.rest.length > 0 ? 5 : 18
                bottomLeftRadius: 5
                bottomRightRadius: 5
                color: Appearance.ink(0.05)
                readonly property bool isClip: root.newest?.kind === "clip"
                readonly property bool armed: root.newest !== null && root.trashArmedPath === root.newest.path
                Image {
                    anchors.fill: parent
                    source: root.newest === null ? "" : big.isClip ? (root.newest.thumb ? "file://" + root.newest.thumb : "") : "file://" + root.newest.path
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 512
                }
                Rim { topLeftRadius: 18; topRightRadius: big.topRightRadius; radius: 5; pointed: bigMouse.containsMouse }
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
                        symbol: big.isClip ? "movie" : "photo_camera"
                        text: root.newest === null ? "" : root.agoText(root.newest)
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
            ColumnLayout {
                visible: root.rest.length > 0
                Layout.fillWidth: false // Its tiles would have it take the newest's room
                Layout.preferredWidth: root.smallWidth
                Layout.fillHeight: true
                spacing: 3
                Tile {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: 1
                    radius: 5
                    topRightRadius: 18
                    modelData: root.rest[0] ?? null
                    onClicked: root.openCapture(1)
                }
                Tile { // The third, or with more than that: all of them, or back to these
                    visible: root.rest.length > 1
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: 1
                    radius: 5
                    modelData: root.rest[1] ?? null
                    tagged: !root.hasMore
                    onClicked: if (root.hasMore) root.showAll = !root.showAll; else root.openCapture(2)
                    Rectangle {
                        anchors.fill: parent
                        visible: root.hasMore
                        color: Qt.rgba(0, 0, 0, 0.6)
                        StyledText {
                            anchors.centerIn: parent
                            text: root.showAll ? Translation.tr("Fewer") : Translation.tr("All %1").arg(root.captures.length)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: "white"
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 3
            Action {
                firstCol: true
                symbol: "open_in_new"
                label: Translation.tr("Open")
                tip: big.isClip ? Translation.tr("Open in the video player") : Translation.tr("Open in the image viewer")
                onClicked: actions.open(root.newest)
            }
            Action {
                visible: big.isClip
                symbol: "content_cut"
                label: Translation.tr("Trim")
                tip: Translation.tr("Opens it in the editor")
                available: !(ScreenRecorder.service?.busy ?? false)
                onClicked: root.trim(root.newest.path)
            }
            Action {
                readonly property bool copied: actions.copiedPath !== "" && actions.copiedPath === root.newest?.path
                symbol: copied ? "check" : "content_copy"
                label: copied ? Translation.tr("Copied") : Translation.tr("Copy")
                tip: big.isClip ? Translation.tr("Copy the clip") : Translation.tr("Copy the screenshot")
                onClicked: actions.copy(root.newest)
            }
            Action {
                lastCol: true
                solid: big.armed
                tone: Appearance.colors.colError
                symbol: big.armed ? "delete_forever" : "delete"
                label: big.armed ? Translation.tr("Sure?") : Translation.tr("Trash")
                tip: big.armed ? Translation.tr("Click again to move to the Trash") : Translation.tr("Move to the Trash")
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
    }

    // ── The rest, three to a row, once "All" is chosen ──
    Grid {
        Layout.fillWidth: true
        visible: root.showAll
        columns: 3
        spacing: 6
        Repeater {
            model: root.showAll ? root.rest.slice(1) : []
            Tile {
                required property int index
                required modelData
                width: root.smallWidth
                height: Math.round(width * 9 / 16)
                radius: 12
                onClicked: root.openCapture(index + 2)
            }
        }
    }

    component Tile: ClippingRectangle { // A small one: a clip and its length, a screenshot and when
        id: tile
        property var modelData
        property bool tagged: true
        signal clicked()
        color: Appearance.ink(0.05)
        Image {
            anchors.fill: parent
            source: !tile.modelData ? "" : tile.modelData.kind === "shot" ? "file://" + tile.modelData.path
                : tile.modelData.thumb ? "file://" + tile.modelData.thumb : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 256
        }
        Rim {
            topLeftRadius: tile.topLeftRadius; topRightRadius: tile.topRightRadius
            bottomLeftRadius: tile.bottomLeftRadius; bottomRightRadius: tile.bottomRightRadius
            pointed: tileMouse.containsMouse
        }
        OverlayTag {
            anchors { left: parent.left; bottom: parent.bottom; margins: 5 }
            visible: tile.tagged && !!tile.modelData
            implicitHeight: 20
            symbol: tile.modelData?.kind === "clip" ? "play_arrow" : "photo_camera"
            text: !tile.modelData ? "" : tile.modelData.kind === "clip" ? root.lengthText(tile.modelData) : root.timeText(tile.modelData)
        }
        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }
    component Rim: Rectangle { // A picture's fine rim, in the accent while pointed at
        property bool pointed: false
        anchors.fill: parent
        color: "transparent"
        border { width: pointed ? 2 : 1; color: pointed ? Appearance.colors.colPrimary : Qt.rgba(1, 1, 1, 0.14) }
    }
    component Action: OverlayButton {
        Layout.fillWidth: true
        lastRow: true
    }
    component KeyRow: OverlayPiece {
        id: keyRow
        property string symbol
        property string text
        property string key
        Layout.fillWidth: true
        implicitHeight: 42
        firstCol: true
        lastCol: true
        MaterialSymbol {
            id: glyph
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            text: keyRow.symbol
            iconSize: 17
            fill: 1
            color: Appearance.colors.colPrimary
        }
        StyledText {
            anchors { left: glyph.right; leftMargin: 10; right: keyChip.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight
            text: keyRow.text
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnLayer0
        }
        RoundKey {
            id: keyChip
            visible: keyRow.key !== ""
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            key: keyRow.key
        }
    }
}
