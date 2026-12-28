import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// The in-game overlay's sound: the output and its volume (with more than one, a button after its name unfolds
// them all under it: outputMenuOpen), then each app playing sound: the game first (its streams'
// processes are among gamePids, or for a Flatpak game its app id is gameFlatpak: inside the sandbox its process ids are
// its own), voice chat next, the rest after, and last the mic, for voice chat. Each icon mutes its row
EdgePanel {
    id: root
    signal putAway()
    property var gamePids: []
    property string gameFlatpak: ""
    property string gameName: ""
    property string gameArt: ""
    property bool outputMenuOpen: false
    onOutputsChanged: if (outputs.length < 2) outputMenuOpen = false // Nothing to choose from any more
    readonly property var outputs: Pipewire.nodes.values.filter(n => n.isSink && n.audio && !n.isStream && !EasyEffects.isOwnNode(n))
    // Every app's streams, tracked here so their names and processes are in before they're grouped
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isSink && n.audio && n.isStream)
    PwObjectTracker { objects: root.streams }
    // Each app's streams together, the game's apart from the rest: [{ nodes, game, voice }], game first, voice chat next
    readonly property var apps: {
        const groups = new Map();
        for (const n of root.streams) {
            const game = isGame(n);
            const key = game ? "\u0000game" : appKey(n);
            if (!groups.has(key)) groups.set(key, { nodes: [], game: game, voice: !game && isVoice(n), rank: game ? 2 : isVoice(n) ? 1 : 0 });
            groups.get(key).nodes.push(n);
        }
        return [...groups.values()].sort((a, b) => b.rank - a.rank);
    }
    function appKey(node) {
        const p = node.properties;
        return p["pipewire.access.portal.app_id"] || p["application.name"] || p["application.process.binary"] || node.name;
    }
    function isGame(node) {
        if (root.gameFlatpak !== "" && node.properties["pipewire.access.portal.app_id"] === root.gameFlatpak) return true;
        const pid = Number(node.properties["application.process.id"] ?? 0);
        return pid > 0 && root.gamePids.includes(pid);
    }
    function isVoice(node) {
        return /discord|vesktop|webcord|teamspeak|mumble/i.test(`${node.properties["application.name"] ?? ""} ${node.properties["application.process.binary"] ?? ""}`);
    }
    function outputIcon(node) {
        return /hdmi|displayport/i.test(node.name) ? "tv"
            : /bluez|headphone|headset/i.test(`${node.name} ${node.description}`) ? "headphones" : "speaker";
    }
    readonly property bool hasMic: Audio.source?.audio !== undefined
    PanelHead {
        Layout.fillWidth: true
        icon: "volume_up"
        title: Translation.tr("Sound")
        onPutAway: root.putAway()
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3
        DeviceRow { // The output
            firstRow: true
            lastRow: root.apps.length === 0 && !root.hasMic
            muted: Audio.sink?.audio?.muted ?? false
            icon: muted ? "volume_off" : Audio.sink ? root.outputIcon(Audio.sink) : "volume_up"
            name: Audio.sink?.description || Audio.sink?.name || Translation.tr("Output")
            subtitle: Translation.tr("Output")
            value: Audio.sink?.audio?.volume ?? 0
            onToggleMute: if (Audio.sink?.audio) Audio.sink.audio.muted = !Audio.sink.audio.muted
            onMoved: value => { if (Audio.sink?.audio) Audio.sink.audio.volume = value; }
            HeadButton { // Where the sound goes, when there's a choice
                visible: root.outputs.length > 1
                implicitWidth: 22
                implicitHeight: 22
                symbol: root.outputMenuOpen ? "expand_less" : "expand_more"
                tip: Translation.tr("Choose the output")
                onClicked: root.outputMenuOpen = !root.outputMenuOpen
            }
        }
        Repeater { // The outputs, the one in use lit with a check: a click moves the sound there
            model: root.outputMenuOpen ? root.outputs : []
            OverlayPiece {
                id: output
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 34
                firstCol: true
                lastCol: true
                lit: modelData === Pipewire.defaultAudioSink
                pointed: outputMouse.containsMouse
                MaterialSymbol {
                    id: outputGlyph
                    anchors { left: parent.left; leftMargin: 45; verticalCenter: parent.verticalCenter } // Under the name
                    text: output.lit ? "check" : root.outputIcon(output.modelData)
                    iconSize: 16
                    fill: 1
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    anchors { left: outputGlyph.right; leftMargin: 8; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight
                    text: output.modelData.description || output.modelData.name
                    textFormat: Text.PlainText
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colInk
                }
                MouseArea {
                    id: outputMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Pipewire.preferredDefaultAudioSink = output.modelData;
                        root.outputMenuOpen = false;
                    }
                }
            }
        }
        Repeater {
            model: ScriptModel { values: root.apps }
            AppVolume {
                required property var modelData
                required property int index
                lastRow: index === root.apps.length - 1 && !root.hasMic
                nodes: modelData.nodes
                game: modelData.game
                subtitle: modelData.game ? Translation.tr("The game") : modelData.voice ? Translation.tr("Voice chat") : ""
                gameName: root.gameName
                gameArt: root.gameArt
            }
        }
        DeviceRow { // The mic
            visible: root.hasMic
            lastRow: true
            muted: Audio.source?.audio?.muted ?? false
            icon: muted ? "mic_off" : "mic"
            warnWhenMuted: true
            name: Translation.tr("Microphone")
            subtitle: muted ? Translation.tr("Muted") : (Audio.source?.description ?? "")
            value: Audio.source?.audio?.volume ?? 0
            onToggleMute: if (Audio.source?.audio) Audio.source.audio.muted = !Audio.source.audio.muted
            onMoved: value => { if (Audio.source?.audio) Audio.source.audio.volume = value; }
        }
    }

    // A device's volume: its icon on a solid round
    component DeviceRow: OverlayVolume {
        id: row
        property string icon
        face: Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: ColorUtils.transparentize(row.colour, 0.84)
            MaterialSymbol {
                anchors.centerIn: parent
                text: row.icon
                iconSize: 16
                fill: 1
                color: row.colour
            }
        }
    }
}
