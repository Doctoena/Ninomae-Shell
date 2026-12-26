pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

/**
 * Editing a recording (the recorder window, in place of the recordings): the video big, its length as frames under it,
 * the tools in a dock at the foot (Cut, Crop, Speed, Sound, the chosen one named) with their choices rising above it,
 * and Save copy at the dock's end. Cut splits the length at the playhead into parts and takes parts out; Crop draws a
 * box on the video, free or to a shape; Speed and Sound go for the whole. Saving makes "… (edit).mp4" beside it
 * (scripts/clips/export_clip.py edit, through RecorderService.edit): the recording itself is never changed.
 * `finished` either way.
 */
Item {
    id: root
    required property RecorderService recorder
    property string file
    signal finished()

    // ── What it is (probed on open), and its frames as one strip picture ──
    property real length: 0 // ms
    property int srcW: 1920
    property int srcH: 1080
    property bool hasSound: true
    property string stripPic: ""
    readonly property int frames: 10
    readonly property int tileH: 120
    readonly property int tileW: Math.round(tileH * srcW / Math.max(1, srcH) / 2) * 2
    Component.onCompleted: if (file !== "") prober.running = true
    Process {
        id: prober
        command: ["sh", "-c", `
            info=$(ffprobe -v error -show_entries stream=codec_type,width,height:format=duration -of json "$1")
            printf '%s\\n' "$(printf '%s' "$info" | tr -d '\\n ')"
            dur=$(printf '%s' "$info" | sed -n 's/.*"duration": *"\\([0-9.]*\\)".*/\\1/p')
            strip="\${XDG_CACHE_HOME:-$HOME/.cache}/ninomae-recordings/$(basename "$1" .mp4).strip.jpg"
            mkdir -p "$(dirname "$strip")"
            [ -s "$strip" ] && [ "$strip" -nt "$1" ] || ffmpeg -v error -y -i "$1" -vf "fps=$2/\${dur:-1},scale=-2:$3,tile=$2x1" -frames:v 1 "$strip"
            printf '%s\\n' "$strip"`, "editor-probe", root.file, String(root.frames), String(root.tileH)]
        stdout: StdioCollector {
            onStreamFinished: {
                const [json, strip] = text.trim().split("\n");
                try {
                    const j = JSON.parse(json);
                    const v = (j.streams ?? []).find(s => s.codec_type === "video") ?? {};
                    root.srcW = v.width || 1920;
                    root.srcH = v.height || 1080;
                    root.hasSound = (j.streams ?? []).some(s => s.codec_type === "audio");
                    root.length = Math.max(1000, parseFloat(j.format?.duration ?? 0) * 1000);
                } catch (e) {}
                root.stripPic = strip ?? "";
            }
        }
    }

    // ── The edit ──
    property string tool: "cut" // cut, crop, speed, sound
    property list<real> cuts: [] // Where the length is split (ms), in order
    property list<bool> kept: [true] // Each part between the cuts: kept or taken out
    property real speed: 1
    property string sound: "keep" // keep, quieter, mute
    property string shape: "free" // free, 16:9, 1:1, 9:16
    property rect crop: Qt.rect(0, 0, 1, 1) // Of the frame, 0–1
    readonly property bool cropped: crop.x > 0.001 || crop.y > 0.001 || crop.width < 0.999 || crop.height < 0.999
    readonly property var parts: { // [{ from, to, kept }] in ms
        const edges = [0, ...cuts, length];
        return kept.map((k, i) => ({ from: edges[i], to: edges[i + 1], kept: k }));
    }
    readonly property real keptMs: parts.reduce((sum, p) => sum + (p.kept ? p.to - p.from : 0), 0)
    readonly property int partsOut: parts.filter(p => !p.kept).length
    readonly property int cropW: Math.round(crop.width * srcW / 2) * 2
    readonly property int cropH: Math.round(crop.height * srcH / 2) * 2
    function partAt(ms) { return Math.max(0, parts.findIndex(p => ms >= p.from && ms < p.to)); }
    function clock(ms) { return root.recorder.clock(Math.round(ms / 1000)); }
    function speedName(s) { return { 0.5: "½×", 1: "1×", 1.5: "1½×", 2: "2×", 4: "4×" }[s] ?? `${s}×`; }

    function split() { // At the playhead, the part there in two (each as it was)
        const at = video.position;
        const i = partAt(at);
        if (at - parts[i].from < 300 || parts[i].to - at < 300) return; // Too near an edge
        const c = Array.from(cuts), k = Array.from(kept);
        c.splice(i, 0, at);
        k.splice(i, 0, k[i]);
        cuts = c;
        kept = k;
    }
    function toggleHere() { // The part at the playhead out, or back in (one is always kept)
        const i = partAt(video.position);
        if (kept[i] && kept.filter(x => x).length === 1) return;
        const k = Array.from(kept);
        k[i] = !k[i];
        kept = k;
        if (!k[i]) skip();
    }
    function startOver() { cuts = []; kept = [true]; }
    // Playing only the parts kept: past a part taken out, on to the next kept one; past the last, round to the first
    function skip() {
        const at = video.position;
        const p = parts[partAt(at)];
        if (p.kept && at < length - 40) return;
        const next = parts.find(q => q.kept && q.from >= p.to) ?? parts.find(q => q.kept);
        if (next) video.seek(next.from + 1);
    }
    function setShape(s) { // The largest box of that shape in the middle of the frame
        shape = s;
        if (s === "free") return;
        const [a, b] = s.split(":").map(Number);
        const want = a / b, have = srcW / srcH;
        const w = want < have ? want / have : 1, h = want < have ? 1 : have / want;
        crop = Qt.rect((1 - w) / 2, (1 - h) / 2, w, h);
    }
    function save() {
        const spec = {
            parts: parts.filter(p => p.kept).map(p => [p.from / 1000, p.to / 1000]),
            crop: cropped ? [Math.round(crop.x * srcW), Math.round(crop.y * srcH), cropW, cropH] : null,
            speed, sound: hasSound ? sound : "keep"
        };
        root.recorder.edit(file, spec);
        finished();
    }
    focus: true
    Keys.onSpacePressed: video.playbackState === MediaPlayer.PlayingState ? video.pause() : video.play()

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ── The video, the crop box on it ──
        Item {
            id: stage
            Layout.fillWidth: true
            Layout.fillHeight: true
            // Where the picture is, fitted in the middle
            readonly property real fitW: Math.min(width, height * root.srcW / root.srcH)
            readonly property real fitH: fitW * root.srcH / root.srcW
            ClippingRectangle {
                id: frame
                anchors.centerIn: parent
                width: stage.fitW
                height: stage.fitH
                radius: 16
                color: Appearance.recess(0.3)
                Video {
                    id: video
                    anchors.fill: parent
                    source: root.file ? root.recorder.uri(root.file) : ""
                    fillMode: VideoOutput.PreserveAspectFit
                    autoPlay: true
                    loops: MediaPlayer.Infinite
                    playbackRate: root.speed
                    muted: root.sound === "mute"
                    volume: root.sound === "quieter" ? 0.4 : 1
                    onPositionChanged: root.skip()
                }
                MouseArea { // Click to pause or play
                    anchors.fill: parent
                    enabled: root.tool !== "crop"
                    onClicked: video.playbackState === MediaPlayer.PlayingState ? video.pause() : video.play()
                }

                // The crop: outside it dimmed; with Crop chosen, its corners and inside drag it
                Item {
                    id: cropLayer
                    anchors.fill: parent
                    visible: root.cropped || root.tool === "crop"
                    readonly property real bx: root.crop.x * width
                    readonly property real by: root.crop.y * height
                    readonly property real bw: root.crop.width * width
                    readonly property real bh: root.crop.height * height
                    Rectangle { x: 0; y: 0; width: parent.width; height: cropLayer.by; color: "#99000000" }
                    Rectangle { x: 0; y: cropLayer.by + cropLayer.bh; width: parent.width; height: parent.height - y; color: "#99000000" }
                    Rectangle { x: 0; y: cropLayer.by; width: cropLayer.bx; height: cropLayer.bh; color: "#99000000" }
                    Rectangle { x: cropLayer.bx + cropLayer.bw; y: cropLayer.by; width: parent.width - x; height: cropLayer.bh; color: "#99000000" }
                    Rectangle {
                        id: box
                        x: cropLayer.bx
                        y: cropLayer.by
                        width: cropLayer.bw
                        height: cropLayer.bh
                        color: "transparent"
                        border { width: 1.5; color: root.tool === "crop" ? "white" : Qt.rgba(1, 1, 1, 0.35) }
                        MouseArea { // Move it
                            anchors.fill: parent
                            enabled: root.tool === "crop"
                            cursorShape: Qt.SizeAllCursor
                            property point from
                            property rect start
                            onPressed: mouse => { from = mapToItem(cropLayer, mouse.x, mouse.y); start = root.crop; }
                            onPositionChanged: mouse => {
                                if (!pressed) return;
                                const p = mapToItem(cropLayer, mouse.x, mouse.y);
                                const nx = Math.max(0, Math.min(1 - start.width, start.x + (p.x - from.x) / cropLayer.width));
                                const ny = Math.max(0, Math.min(1 - start.height, start.y + (p.y - from.y) / cropLayer.height));
                                root.crop = Qt.rect(nx, ny, start.width, start.height);
                            }
                        }
                        Repeater { // The corners: the one dragged follows, the far one stays
                            model: 4
                            MouseArea {
                                id: corner
                                required property int index
                                readonly property bool atRight: index % 2 === 1
                                readonly property bool atBottom: index > 1
                                visible: root.tool === "crop"
                                x: atRight ? box.width - 20 : -6
                                y: atBottom ? box.height - 20 : -6
                                width: 26
                                height: 26
                                cursorShape: atRight === atBottom ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                                onPositionChanged: mouse => {
                                    if (!pressed) return;
                                    const p = mapToItem(cropLayer, mouse.x, mouse.y);
                                    const px = Math.max(0, Math.min(1, p.x / cropLayer.width)), py = Math.max(0, Math.min(1, p.y / cropLayer.height));
                                    const c = root.crop;
                                    const fx = atRight ? c.x : c.x + c.width, fy = atBottom ? c.y : c.y + c.height; // The far corner
                                    // 66 px at the least each way: export_clip.py leaves the crop out under 64
                                    const [a, b] = root.shape === "free" ? [1, 1] : root.shape.split(":").map(Number);
                                    let w = Math.max(0.08, 66 * Math.max(1, root.shape === "free" ? 1 : a / b) / root.srcW, Math.abs(px - fx));
                                    let h = Math.max(0.08, 66 / root.srcH, Math.abs(py - fy));
                                    if (root.shape !== "free") { // Held to its shape: the height follows the width
                                        h = w * root.srcW / root.srcH * b / a;
                                        const room = atBottom ? 1 - fy : fy;
                                        if (h > room) { h = room; w = h * root.srcH / root.srcW * a / b; }
                                    }
                                    w = Math.min(w, atRight ? 1 - fx : fx);
                                    h = Math.min(h, atBottom ? 1 - fy : fy);
                                    root.crop = Qt.rect(atRight ? fx : fx - w, atBottom ? fy : fy - h, w, h);
                                }
                                Rectangle { // The corner's two ticks
                                    x: corner.atRight ? 2 : 6; y: corner.atBottom ? 20 : 6
                                    width: 18; height: 4; radius: 2; color: "white"
                                }
                                Rectangle {
                                    x: corner.atRight ? 16 : 6; y: 6
                                    width: 4; height: 18; radius: 2; color: "white"
                                }
                            }
                        }
                        Rectangle { // Its shape and size
                            visible: root.tool === "crop"
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 }
                            width: sizeText.implicitWidth + 18
                            height: 24
                            radius: 12
                            color: "#b0000000"
                            StyledText {
                                id: sizeText
                                anchors.centerIn: parent
                                text: (root.shape === "free" ? "" : root.shape + " · ") + `${root.cropW} × ${root.cropH}`
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: Appearance.font.variableAxes.numbersMedium
                                color: "white"
                            }
                        }
                    }
                }

                // Playing or not, the speed, and where it is in what's kept
                RippleButton {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 }
                    implicitHeight: 30
                    implicitWidth: badgeRow.implicitWidth + 22
                    buttonRadius: 15
                    padding: 0
                    horizontalPadding: 0
                    colBackground: Qt.rgba(0, 0, 0, 0.62)
                    colBackgroundHover: Qt.rgba(0, 0, 0, 0.75)
                    onClicked: video.playbackState === MediaPlayer.PlayingState ? video.pause() : video.play()
                    contentItem: Item {
                        Row {
                            id: badgeRow
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: video.playbackState === MediaPlayer.PlayingState ? "pause" : "play_arrow"
                                iconSize: 16
                                fill: 1
                                color: "white"
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property real done: root.parts.reduce((sum, p) => sum + (p.kept ? Math.max(0, Math.min(video.position, p.to) - p.from) : 0), 0)
                                text: `${root.speedName(root.speed)} · ${root.clock(done / root.speed)} / ${root.clock(root.keptMs / root.speed)}`
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: Appearance.font.variableAxes.numbersMedium
                                color: "white"
                            }
                        }
                    }
                }
            }
        }

        // ── The length as frames: kept parts ringed in the accent, ones taken out dimmed with ✂, the playhead ──
        Item {
            id: strip
            Layout.fillWidth: true
            implicitHeight: 80
            function xOf(ms) { return ms / root.length * width; }
            function msAt(x) { return Math.max(0, Math.min(root.length - 1, x / width * root.length)); }
            Item {
                id: film
                width: parent.width
                height: 52
                y: 8
                Rectangle { anchors.fill: parent; radius: 8; color: Appearance.recess(0.3) }
                Row {
                    anchors.fill: parent
                    Repeater {
                        model: root.frames
                        Image {
                            required property int index
                            width: film.width / root.frames
                            height: film.height
                            source: root.stripPic ? root.recorder.uri(root.stripPic) : ""
                            sourceClipRect: Qt.rect(index * root.tileW, 0, root.tileW, root.tileH)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true // One picture, decoded once for all ten
                        }
                    }
                }
                MouseArea { // Click or drag to move the playhead
                    anchors.fill: parent
                    onPressed: mouse => video.seek(strip.msAt(mouse.x))
                    onPositionChanged: mouse => { if (pressed) video.seek(strip.msAt(mouse.x)); }
                }
                Repeater {
                    model: root.parts
                    Item {
                        id: partItem
                        required property var modelData
                        x: strip.xOf(modelData.from)
                        width: strip.xOf(modelData.to) - x
                        height: film.height
                        Rectangle { anchors.fill: parent; visible: !partItem.modelData.kept; color: "#c0100e16" }
                        Rectangle {
                            anchors.centerIn: parent
                            visible: !partItem.modelData.kept && partItem.width > 30
                            width: 26
                            height: 26
                            radius: 13
                            color: Appearance.colors.colError
                            MaterialSymbol { anchors.centerIn: parent; text: "content_cut"; iconSize: 15; fill: 1; color: Appearance.colors.colOnError }
                        }
                        Rectangle {
                            anchors { fill: parent; margins: -2 }
                            visible: partItem.modelData.kept
                            radius: 9
                            color: "transparent"
                            border { width: 2.5; color: Appearance.colors.colPrimary }
                        }
                    }
                }
                Repeater { // The cuts: drag one to move it
                    model: root.cuts.length // How many, not the times: a changed one would remake the handle being dragged
                    MouseArea {
                        id: cutHandle
                        required property int index
                        x: strip.xOf(root.cuts[index] ?? 0) - width / 2
                        y: -4
                        width: 16
                        height: film.height + 8
                        cursorShape: Qt.SizeHorCursor
                        hoverEnabled: true
                        onPositionChanged: mouse => {
                            if (!pressed) return;
                            const lo = (index > 0 ? root.cuts[index - 1] : 0) + 300;
                            const hi = (index < root.cuts.length - 1 ? root.cuts[index + 1] : root.length) - 300;
                            const c = Array.from(root.cuts);
                            c[index] = Math.max(lo, Math.min(hi, strip.msAt(mapToItem(film, mouse.x, 0).x)));
                            root.cuts = c;
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 6
                            height: parent.height
                            radius: 3
                            color: cutHandle.pressed || cutHandle.containsMouse ? Appearance.colors.colPrimary : "white"
                            border { width: 1.5; color: Appearance.colors.colPrimary }
                        }
                    }
                }
                Rectangle { // The playhead
                    x: strip.xOf(video.position) - 1.5
                    y: -6
                    width: 3
                    height: film.height + 12
                    radius: 1.5
                    color: "white"
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: -4; width: 12; height: 12; radius: 6; color: "white" }
                }
            }
            Repeater { // Times along it
                model: 5
                StyledText {
                    required property int index
                    x: index === 0 ? 0 : index === 4 ? strip.width - implicitWidth : strip.width * index / 4 - implicitWidth / 2
                    anchors.bottom: parent.bottom
                    text: root.clock(root.length * index / 4)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.family: Appearance.font.family.numbers
                    font.variableAxes: Appearance.font.variableAxes.numbersMedium
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }

        // ── The chosen tool's choices, over the dock ──
        Item {
            Layout.fillWidth: true
            implicitHeight: 40
            Rectangle {
                anchors.centerIn: parent
                width: choices.implicitWidth + 20
                height: 40
                radius: 20
                color: Appearance.ink(0.06)
                border { width: 1; color: Appearance.colors.colGlassFieldRim }
                Row {
                    id: choices
                    anchors.centerIn: parent
                    spacing: 8
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 4
                        text: ({ cut: Translation.tr("Cut"), crop: Translation.tr("Shape"), speed: Translation.tr("Speed"), sound: Translation.tr("Sound") })[root.tool]
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                    Row { // Cut: split here, this part out or back, start over
                        visible: root.tool === "cut"
                        spacing: 3
                        readonly property bool hereKept: root.parts[root.partAt(video.position)]?.kept ?? true
                        Choice { first: true; glyph: "vertical_split"; label: Translation.tr("Split here"); onPicked: root.split() }
                        Choice {
                            glyph: parent.hereKept ? "remove" : "add"
                            label: parent.hereKept ? Translation.tr("Cut this part") : Translation.tr("Keep this part")
                            enabled: root.cuts.length > 0
                            onPicked: root.toggleHere()
                        }
                        Choice { last: true; glyph: "restart_alt"; label: Translation.tr("Start over"); enabled: root.cuts.length > 0; onPicked: root.startOver() }
                    }
                    Row { // Crop: the shape, or the whole frame again
                        visible: root.tool === "crop"
                        spacing: 3
                        Repeater {
                            model: ["free", "16:9", "1:1", "9:16"]
                            Choice {
                                required property string modelData
                                required property int index
                                first: index === 0
                                label: modelData === "free" ? Translation.tr("Free") : modelData
                                lit: root.shape === modelData
                                onPicked: root.setShape(modelData)
                            }
                        }
                        Choice { last: true; glyph: "fullscreen"; label: Translation.tr("Whole frame"); enabled: root.cropped; onPicked: { root.shape = "free"; root.crop = Qt.rect(0, 0, 1, 1); } }
                    }
                    Row { // Speed
                        visible: root.tool === "speed"
                        spacing: 3
                        Repeater {
                            model: [0.5, 1, 1.5, 2, 4]
                            Choice {
                                required property real modelData
                                required property int index
                                first: index === 0
                                last: index === 4
                                label: root.speedName(modelData)
                                lit: root.speed === modelData
                                onPicked: root.speed = modelData
                            }
                        }
                    }
                    Row { // Sound
                        visible: root.tool === "sound"
                        spacing: 3
                        Repeater {
                            model: [["keep", Translation.tr("Keep")], ["quieter", Translation.tr("Quieter")], ["mute", Translation.tr("Mute")]]
                            Choice {
                                required property var modelData
                                required property int index
                                first: index === 0
                                last: index === 2
                                enabled: root.hasSound
                                label: modelData[1]
                                lit: root.sound === modelData[0]
                                onPicked: root.sound = modelData[0]
                            }
                        }
                    }
                }
            }
        }

        // ── The dock: back, the tools, Save copy; what it comes to at the left ──
        Item {
            Layout.fillWidth: true
            implicitHeight: 52
            Column {
                anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                StyledText {
                    text: Translation.tr("Keeping %1").arg(root.clock(root.keptMs / root.speed))
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    text: [root.partsOut === 1 ? Translation.tr("1 part out") : root.partsOut > 1 ? Translation.tr("%1 parts out").arg(root.partsOut) : "",
                        root.cropped ? `${root.cropW} × ${root.cropH}` : "", root.speed !== 1 ? root.speedName(root.speed) : "",
                        root.hasSound && root.sound !== "keep" ? (root.sound === "mute" ? Translation.tr("no sound") : Translation.tr("quieter")) : ""]
                        .filter(t => t !== "").join(" · ") || Translation.tr("As recorded")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: dock.implicitWidth + 14
                height: 52
                radius: 26
                color: Appearance.ink(0.07)
                border { width: 1; color: Appearance.colors.colGlassFieldRim }
                Row {
                    id: dock
                    anchors.centerIn: parent
                    spacing: 6
                    RippleButton { // Back to the recordings, nothing saved
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: 38
                        implicitHeight: 38
                        buttonRadius: 19
                        padding: 0
                        horizontalPadding: 0
                        colBackground: Appearance.ink(0.07)
                        colBackgroundHover: Appearance.ink(0.12)
                        onClicked: root.finished()
                        contentItem: Item {
                            Repeater { // Two crossed bars: exactly centred
                                model: [45, -45]
                                Rectangle {
                                    required property real modelData
                                    anchors.centerIn: parent
                                    width: 14
                                    height: 2
                                    radius: 1
                                    rotation: modelData
                                    antialiasing: true
                                    color: Appearance.colors.colSubtextGlass
                                }
                            }
                        }
                        StyledToolTip { text: Translation.tr("Back, without saving") }
                    }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 26; color: Appearance.ink(0.12) }
                    Repeater {
                        model: [["cut", "content_cut", Translation.tr("Cut")], ["crop", "crop", Translation.tr("Crop")],
                            ["speed", "speed", Translation.tr("Speed")], ["sound", "volume_up", Translation.tr("Sound")]]
                        RippleButton {
                            id: toolBtn
                            required property var modelData
                            readonly property bool chosen: root.tool === modelData[0]
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: chosen ? toolRow.implicitWidth + 28 : 38
                            implicitHeight: 38
                            buttonRadius: 19
                            padding: 0
                            horizontalPadding: 0
                            colBackground: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : "transparent"
                            colBackgroundHover: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.64) : Appearance.ink(0.1)
                            Behavior on implicitWidth { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                            onClicked: root.tool = modelData[0]
                            contentItem: Item {
                                clip: true
                                Row {
                                    id: toolRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: toolBtn.modelData[1]
                                        iconSize: 18
                                        fill: 1
                                        color: toolBtn.chosen ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: toolBtn.chosen
                                        text: toolBtn.modelData[2]
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        font.weight: Font.DemiBold
                                        color: Appearance.colors.colOnLayer0
                                    }
                                }
                            }
                            StyledToolTip { text: toolBtn.modelData[2]; extraVisibleCondition: !toolBtn.chosen }
                        }
                    }
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 26; color: Appearance.ink(0.12) }
                    RippleButton { // Save copy, lit
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: saveRow.implicitWidth + 22
                        implicitHeight: 38
                        buttonRadius: 19
                        padding: 0
                        horizontalPadding: 0
                        enabled: root.length > 0 && root.recorder.saveProgress < 0 && root.keptMs >= 500
                        opacity: enabled ? 1 : Appearance.fadeOff
                        colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
                        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
                        onClicked: root.save()
                        LitCapsule { anchors.fill: parent; strength: 1 }
                        contentItem: Item {
                            Row {
                                id: saveRow
                                anchors.centerIn: parent
                                spacing: 8
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 26
                                    height: 26
                                    radius: 13
                                    color: Appearance.colors.colPrimary
                                    MaterialSymbol { anchors.centerIn: parent; text: "save"; iconSize: 16; fill: 1; color: Appearance.colors.colOnPrimary }
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Translation.tr("Save copy")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer0
                                }
                            }
                        }
                        StyledToolTip { text: Translation.tr("A new file beside the recording") }
                    }
                }
            }
        }
    }

    // One of the choices over the dock, the chosen one lit; the ends of a row round
    component Choice: RippleButton {
        id: choice
        property string label
        property string glyph: ""
        property bool lit: false
        property bool first: false
        property bool last: false
        signal picked()
        implicitHeight: 28
        implicitWidth: choiceRow.implicitWidth + 22
        padding: 0
        horizontalPadding: 0
        buttonRadius: 6
        buttonRadiusLeft: first ? 14 : 6
        buttonRadiusRight: last ? 14 : 6
        opacity: enabled ? 1 : Appearance.fadeOff
        colBackground: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.07)
        colBackgroundHover: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.64) : Appearance.ink(0.12)
        onClicked: picked()
        contentItem: Item {
            Row {
                id: choiceRow
                anchors.centerIn: parent
                spacing: 5
                MaterialSymbol {
                    visible: choice.glyph !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: choice.glyph
                    iconSize: 15
                    color: choice.lit ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: choice.label
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: choice.lit ? Font.DemiBold : Font.Normal
                    color: choice.lit ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass
                }
            }
        }
    }
}
