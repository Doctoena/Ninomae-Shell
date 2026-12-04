pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQml.Models
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import qs.modules.common.functions

// Sound: the output and the mic, the apps playing or recording, each a row on one line (P1b) with a menu of devices
// when there's more than one: the default output and mic, or where an app plays
ColumnLayout {
    id: page
    spacing: 14
    readonly property string subtitle: Translation.tr("Speakers, mic and app volumes")

    readonly property var audioNodes: Pipewire.nodes.values.filter(node => node.audio)
    readonly property var outputs: audioNodes.filter(node => node.isSink && !node.isStream)
    readonly property var inputs: audioNodes.filter(node => !node.isSink && !node.isStream)
    readonly property var playing: audioNodes.filter(node => node.isSink && node.isStream)
    readonly property var recording: audioNodes.filter(node => !node.isSink && node.isStream)

    // Devices to pick from: a menu (Settings' dropdown) at the end of the rows, all one width so the sliders line up
    readonly property bool pickOutput: outputs.length > 1
    readonly property bool pickInput: inputs.length > 1
    readonly property real menuWidth: pickOutput || pickInput ? 196 : 0
    // A short name: "Speakers", "Built-in mic", "HDMI" for the laptop's own ("Built-in Audio Analog Stereo"), else its own
    function deviceName(node) {
        const name = node?.description || node?.nickname || node?.name || "";
        if (/^Built-in Audio/i.test(name))
            return /hdmi|displayport/i.test(name) ? "HDMI" : node?.isSink ? Translation.tr("Speakers") : Translation.tr("Built-in mic");
        return name.replace(/\s+(Analog|Digital) Stereo.*$/i, "");
    }
    // Where each app plays: the streams linked into each output (a tracker on the output sees them, one on the stream
    // doesn't: a playback stream counts as a sink too). { stream id: output node }
    Instantiator {
        id: outputLinks
        model: page.pickOutput ? page.outputs : []
        delegate: PwNodeLinkTracker {
            required property var modelData
            node: modelData
        }
    }
    readonly property var routes: {
        const found = {};
        for (let i = 0; i < outputLinks.count; i++) {
            const tracker = outputLinks.objectAt(i);
            for (const group of tracker?.linkGroups ?? []) if (group.source) found[group.source.id] = tracker.node;
        }
        return found;
    }
    function deviceSymbol(node, isOutput) {
        if (!isOutput) return /blue/i.test(node?.name ?? "") ? "headset_mic" : "mic";
        return /blue/i.test(node?.name ?? "") ? "headphones" : /hdmi/i.test(node?.name ?? "") ? "tv" : "speaker";
    }

    ContentSection {
        title: Translation.tr("Volume")
        VolumeRow { node: Audio.sink; isOutput: true }
        VolumeRow { node: Audio.source; isOutput: false }
    }
    ContentSection { // Always there (the page says it has app volumes): a quiet note while nothing plays
        title: Translation.tr("Apps")
        Repeater {
            model: ScriptModel { values: page.playing }
            delegate: AppRow { isOutput: true }
        }
        SettingRow {
            visible: page.playing.length === 0
            text: Translation.tr("No apps are playing")
            description: Translation.tr("Their volumes show up here while they play")
            leading: RowSquircle { symbol: "music_off"; opacity: 0.7 }
        }
    }
    ContentSection {
        visible: page.recording.length > 0
        title: Translation.tr("Apps using the mic")
        Repeater {
            model: ScriptModel { values: page.recording }
            delegate: AppRow { isOutput: false }
        }
    }
    ContentSection {
        RowButton {
            text: Translation.tr("Advanced mixer")
            description: Translation.tr("Every app and device, with more options")
            onClicked: {
                Quickshell.execDetached(["bash", "-c", `${Config.options.apps.volumeMixer}`]);
                GlobalStates.controlCenterOpen = false;
            }
            leading: RowSquircle { symbol: "tune" }
            MaterialSymbol {
                text: "open_in_new"
                iconSize: 18
                color: Appearance.colors.colSubtext
            }
        }
    }

    // A device menu, or the room for one so the sliders line up. `current` is shown; a quiet one (glow: false) until
    // it's somewhere other than the default
    component DeviceMenu: Item {
        id: deviceMenu
        property var devices: []
        property var current: null
        property bool isOutput: true
        property bool shown: true
        property bool glow: true
        property bool routed: false // Somewhere other than the default: its name in the accent
        signal chosen(var node)
        visible: page.menuWidth > 0
        implicitWidth: page.menuWidth
        implicitHeight: 36
        StyledComboBox {
            visible: deviceMenu.shown
            anchors.fill: parent
            minimumWidth: page.menuWidth
            lit: true
            glow: deviceMenu.glow
            accentText: deviceMenu.routed
            icon: page.deviceSymbol(deviceMenu.current, deviceMenu.isOutput)
            options: deviceMenu.devices.map(n => ({ displayName: page.deviceName(n), value: n.id }))
            value: deviceMenu.current?.id ?? -1
            onSelected: id => deviceMenu.chosen(deviceMenu.devices.find(n => n.id === id))
        }
    }

    // The device in use: its squircle is Mute, the menu picks the default device
    component VolumeRow: LevelRow {
        id: volumeRow
        required property var node
        required property bool isOutput
        readonly property bool picks: isOutput ? page.pickOutput : page.pickInput
        visible: node?.audio !== undefined
        text: isOutput ? Translation.tr("Output") : Translation.tr("Mic")
        description: picks ? "" : page.deviceName(node) // Else the menu names it
        level: node?.audio?.volume ?? 0
        muted: node?.audio?.muted ?? false
        symbol: muted ? (isOutput ? "volume_off" : "mic_off") : (isOutput ? "volume_up" : "mic")
        accent: true
        canMute: true
        tip: muted ? Translation.tr("Unmute") : Translation.tr("Mute")
        onMoved: value => { if (volumeRow.node?.audio) volumeRow.node.audio.volume = value; }
        onMuteClicked: if (volumeRow.node?.audio) volumeRow.node.audio.muted = !volumeRow.node.audio.muted
        DeviceMenu {
            shown: volumeRow.picks
            isOutput: volumeRow.isOutput
            devices: volumeRow.isOutput ? page.outputs : page.inputs
            current: volumeRow.isOutput ? Pipewire.defaultAudioSink : Pipewire.defaultAudioSource
            onChosen: node => {
                if (volumeRow.isOutput) Pipewire.preferredDefaultAudioSink = node;
                else Pipewire.preferredDefaultAudioSource = node;
            }
        }
    }

    // An app: its icon (Mute), name and what it's playing (its media player's track and artist in the accent, when one
    // has the same app name, else the stream's own title unless it's a stock one), its volume, and where it plays (the
    // menu lights up when that isn't the default output). Its node goes null for a moment as the app stops (the row is
    // on its way out): everything reads it with ?.
    component AppRow: LevelRow {
        id: appRow
        required property PwNode modelData
        required property bool isOutput
        readonly property PwNode node: modelData
        text: AppSearch.streamAppName(node)
        readonly property MprisPlayer player: Mpris.players.values.find(p => p.trackTitle && AppSearch.playerName(p) === appRow.text) ?? null
        readonly property string track: !player ? ""
            : [StringUtils.cleanMusicTitle(player.trackTitle, player.trackArtist), player.trackArtist].filter(s => s).join(" · ")
        readonly property string streamTitle: node?.properties["media.name"] ?? ""
        description: track !== "" ? track
            : /^(playback|audiostream|audio stream|recordstream|record stream|playstream)$/i.test(streamTitle) ? "" : streamTitle
        descriptionSymbol: track === "" ? "" : player.isPlaying ? "graphic_eq" : "pause"
        descriptionColor: track !== "" ? Appearance.colors.colPrimary : undefined
        level: node?.audio?.volume ?? 0
        muted: node?.audio?.muted ?? false
        onMoved: value => Audio.setAppVolume([appRow.node], value)
        canMute: true
        tip: muted ? Translation.tr("Unmute") : Translation.tr("Mute")
        onMuteClicked: if (appRow.node?.audio) appRow.node.audio.muted = !appRow.node.audio.muted
        PwObjectTracker { objects: [appRow.node] }
        readonly property var playsOn: appRow.isOutput ? page.routes[appRow.node?.id] ?? null : null
        iconSource: {
            if (!appRow.node) return "";
            const entryIcon = AppSearch.appEntry(AppSearch.streamNames(appRow.node))?.icon ?? ""; // Its launcher entry's
            if (AppSearch.iconExists(entryIcon)) return Quickshell.iconPath(entryIcon, "image-missing");
            const named = AppSearch.guessIcon(appRow.node.properties["application.icon-name"]);
            if (AppSearch.iconExists(named)) return Quickshell.iconPath(named, "image-missing");
            return Quickshell.iconPath(AppSearch.guessIcon(appRow.node.properties["node.name"]), "image-missing");
        }
        DeviceMenu { // Recording apps: only the room, so their sliders line up
            shown: appRow.isOutput && page.pickOutput && appRow.playsOn !== null
            devices: page.outputs
            current: appRow.playsOn
            routed: appRow.playsOn !== null && appRow.playsOn.id !== Pipewire.defaultAudioSink?.id
            glow: routed
            onChosen: node => Audio.sendToOutput(appRow.node, node)
        }
    }
}
