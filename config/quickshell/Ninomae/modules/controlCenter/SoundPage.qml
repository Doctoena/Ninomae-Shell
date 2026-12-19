pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQml.Models
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import qs.modules.common.functions

// Sound, by where it goes (Sonar's): a card for the output, its sound preset and the apps playing, then one for the
// mic, its effects and the apps recording. Volumes are rows on one line with a menu of devices when there's more than one: the default
// output and mic, or where an app plays. The effects are Easy Effects' (services/EasyEffects.qml)
ColumnLayout {
    id: page
    spacing: 14
    // Where it stands: the output and its volume (or Muted), then what's playing
    readonly property string subtitle: [
        Audio.sink?.audio?.muted ? Translation.tr("%1, muted").arg(deviceName(Audio.sink))
            : `${deviceName(Audio.sink)} · ${Math.round((Audio.sink?.audio?.volume ?? 0) * 100)} %`,
        playing.length === 1 ? Translation.tr("%1 playing").arg(AppSearch.streamAppName(playing[0]))
            : playing.length > 1 ? Translation.tr("%1 apps playing").arg(playing.length) : ""
    ].filter(s => s).join(" · ")

    // Easy Effects' own sink and mic are where the effects happen, not devices to pick: apps play into its sink, and
    // it plays into the default output, so an app in it plays there
    // A level meter's stream (the gate's, below, pavucontrol's) isn't an app recording
    // nor is Listen's loopback (below)
    readonly property var audioNodes: Pipewire.nodes.values.filter(node => node.audio && !EasyEffects.isOwnNode(node)
        && !(node.isStream && (node.name === "quickshell" || node.name.startsWith("ninomae-listen")
            || node.properties["media.category"] === "Monitor")))
    readonly property PwNode effectsSink: Pipewire.nodes.values.find(node => node.name === "easyeffects_sink") ?? null
    readonly property var outputs: audioNodes.filter(node => node.isSink && !node.isStream)
    readonly property var inputs: audioNodes.filter(node => !node.isSink && !node.isStream)
    readonly property var playing: audioNodes.filter(node => node.isSink && node.isStream)
    readonly property var recording: audioNodes.filter(node => !node.isSink && node.isStream)

    // Devices to pick from: a menu (Settings' dropdown) at the end of the rows, all one width so a section's sliders line
    // up. Only where there's a choice: one mic, and the mic's section has its sliders out to the edge
    readonly property bool pickOutput: outputs.length > 1
    readonly property bool pickInput: inputs.length > 1
    readonly property real menuWidth: 196
    // A short name: "Speakers", "Built-in mic", "HDMI" for the laptop's own ("Built-in Audio Analog Stereo"), else its own
    function deviceName(node) {
        const name = node?.description || node?.nickname || node?.name || "";
        if (/^Built-in Audio/i.test(name))
            return /hdmi|displayport/i.test(name) ? "HDMI" : node?.isSink ? Translation.tr("Speakers") : Translation.tr("Built-in mic");
        return StringUtils.quietCaps(name.replace(/\s+((Analog|Digital)\s+)?(Stereo|Mono)\b.*$/i, "") // "… Analog Stereo", "… Mono"
            .replace(/(\s+(Wireless|Gaming|USB|Receiver|Dongle|Adapter|Audio))+\s*$/i, "")); // "… Wireless Gaming Receiver"
    }
    // Where each app plays: the streams linked into each output (a tracker on the output sees them, one on the stream
    // doesn't: a playback stream counts as a sink too). { stream id: output node }
    Instantiator {
        id: outputLinks
        model: page.pickOutput ? page.outputs.concat(page.effectsSink ? [page.effectsSink] : []) : []
        delegate: PwNodeLinkTracker {
            required property var modelData
            node: modelData
        }
    }
    readonly property var routes: {
        const found = {};
        for (let i = 0; i < outputLinks.count; i++) {
            const tracker = outputLinks.objectAt(i);
            const output = tracker?.node === page.effectsSink ? Pipewire.defaultAudioSink : tracker?.node;
            for (const group of tracker?.linkGroups ?? []) if (group.source) found[group.source.id] = output;
        }
        return found;
    }
    function deviceSymbol(node, isOutput) {
        if (!isOutput) return /blue/i.test(node?.name ?? "") ? "headset_mic" : "mic";
        return /blue/i.test(node?.name ?? "") ? "headphones" : /hdmi/i.test(node?.name ?? "") ? "tv" : "speaker";
    }

    // Three cards, one under the other: where sound goes (the output and the apps playing), how it sounds (the preset,
    // its EQ graph unfolded under it across the card), then the mic. Every row is one line in the same columns (the
    // circle, the name, the control, the end: a device menu, a switch), so the sliders and steps line up
    ContentSection { // The output: its volume and device, then the apps
        title: Translation.tr("Output and apps")
        VolumeRow { node: Audio.sink; isOutput: true }
        Repeater {
            model: ScriptModel { values: page.playing }
            delegate: AppRow { isOutput: true }
        }
    }
    ContentSection { // How it sounds: the preset over everything playing (ours, or one from Easy Effects' window), and its curve
        title: Translation.tr("How it sounds")
        visible: EasyEffects.running
        ControlRow {
            id: presetRow
            isOutput: true
            symbol: "graphic_eq"
            endFits: true
            readonly property var preset: EasyEffects.outputPresets.find(p => p.value === EasyEffects.outputPreset) ?? null
            text: Translation.tr("Sound preset")
            tip: Translation.tr("Tunes everything you hear")
            description: preset?.description ?? Translation.tr("%1, from Easy Effects").arg(EasyEffects.outputPreset || Translation.tr("None"))
            control: ConfigSelectionArray {
                Layout.fillWidth: false // Its own width (given the row's, it came out a hair short and wrapped)
                fitWidth: Math.max(0, presetRow.controlWidth) // Narrow: tighter, then it scrolls
                options: EasyEffects.outputPresets.map(p => ({ displayName: p.displayName, value: p.value, tip: p.description }))
                currentValue: EasyEffects.outputPreset
                onSelected: value => EasyEffects.setOutputPreset(value)
            }
            end: IconButton {
                visible: EasyEffects.bands.length > 0
                round: true
                size: 34
                // Its arrow swapped, not the button turned: its tip turned with it, under and off to the side
                symbol: Persistent.states.sound.equalizerOpen ? "expand_less" : "expand_more"
                toggled: Persistent.states.sound.equalizerOpen
                // No tip once clicked till the pointer's left: the row moves under it as the graph folds, and the
                // tip stayed up where the button had been
                property bool clicked: false
                onHoveredChanged: if (!hovered) clicked = false
                tip: clicked ? "" : Persistent.states.sound.equalizerOpen ? Translation.tr("Hide the equalizer")
                    : Translation.tr("Equalizer: shape the sound by hand")
                onClicked: {
                    clicked = true;
                    Persistent.states.sound.equalizerOpen = !Persistent.states.sound.equalizerOpen;
                }
            }
        }
        Item { // The curve, across the card: drag its points. What's made is kept as Custom. It unfolds: its room grows
            // from nothing as it fades in and settles down into it, and folds back the same way, quicker
            id: eqFold
            readonly property bool open: Persistent.states.sound.equalizerOpen && EasyEffects.bands.length > 0
            Layout.fillWidth: true
            implicitHeight: open ? eqCard.implicitHeight : 0
            visible: implicitHeight > 0.5
            clip: true
            Behavior on implicitHeight {
                NumberAnimation {
                    duration: eqFold.open ? 380 : 260
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: eqFold.open ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel
                }
            }
            SettingsCard {
                id: eqCard
                width: parent.width
                y: eqFold.open ? 0 : -16
                opacity: eqFold.open ? 1 : 0
                scale: eqFold.open ? 1 : 0.985
                transformOrigin: Item.Top
                Behavior on y { NumberAnimation { duration: eqFold.open ? 380 : 220; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: eqFold.open ? 300 : 160; easing.type: Easing.OutQuad } }
                Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                verticalPadding: 10
                leftPadding: 12
                rightPadding: 12
                EqGraph { Layout.fillWidth: true }
            }
        }
    }
    ContentSection { // The mic: its volume and device, its effects in the order they're applied, then the apps listening
        title: Translation.tr("Mic and effects")
        VolumeRow { node: Audio.source; isOutput: false }
        RowButton { // Easy Effects isn't running: no effects at all
            visible: !EasyEffects.running
            text: Translation.tr("Effects are off")
            description: Translation.tr("Start Easy Effects for noise suppression, the gate and sound presets")
            onClicked: EasyEffects.start()
            leading: RowSquircle { symbol: "graphic_eq"; opacity: 0.7 }
            MaterialSymbol {
                text: "play_arrow"
                iconSize: 20
                color: Appearance.colors.colSubtext
            }
        }
        RowButton { // Another preset on the mic (chosen in Easy Effects' window): ours puts the rows below back
            visible: EasyEffects.running && !EasyEffects.micReady
            text: Translation.tr("Easy Effects has its own mic preset")
            description: EasyEffects.inputPreset !== "" ? Translation.tr("%1 is loaded. Use Ninomae's instead").arg(EasyEffects.inputPreset)
                : Translation.tr("Use Ninomae's: noise suppression, a gate and a leveller")
            onClicked: EasyEffects.useMicPreset()
            leading: RowSquircle { symbol: "mic_external_on" }
            MaterialSymbol {
                text: "restart_alt"
                iconSize: 20
                color: Appearance.colors.colSubtext
            }
        }
        ControlRow { // Noise suppression: Sonar's steps
            id: suppressionRow
            visible: EasyEffects.micReady
            symbol: "noise_aware"
            lit: EasyEffects.suppression > 0
            text: Translation.tr("Noise suppression")
            tip: Translation.tr("Takes the noise around you out of your mic")
            control: ConfigSelectionArray {
                Layout.fillWidth: false
                fitWidth: Math.max(0, suppressionRow.controlWidth) // Narrow: tighter, then it scrolls
                options: [
                    { displayName: Translation.tr("Off"), value: 0, tip: Translation.tr("Your mic as it is") },
                    { displayName: Translation.tr("Minimal"), value: 1, tip: Translation.tr("Steady noise, a little") },
                    { displayName: Translation.tr("Medium"), value: 2, tip: Translation.tr("Fans, hum and keys") },
                    { displayName: Translation.tr("Maximum"), value: 3, tip: Translation.tr("All but your voice") },
                ]
                currentValue: EasyEffects.suppression
                onSelected: value => EasyEffects.setSuppression(value)
            }
        }
        ControlRow { // The gate: its threshold on the mic's level (the knob; the level lights up past it, let through)
            visible: EasyEffects.micReady
            text: Translation.tr("Noise gate")
            symbol: "sensors"
            lit: EasyEffects.gate
            // Open or shut shows in the slider: your level lights up past the knob
            tip: Translation.tr("Mutes your mic while you're quieter than the knob")
            control: CapsuleSlider {
                enabled: EasyEffects.gate
                opacity: enabled ? 1 : 0.4
                readonly property real span: EasyEffects.gateTo - EasyEffects.gateFrom
                level: (EasyEffects.gateThreshold - EasyEffects.gateFrom) / span
                meter: micLevel.active && EasyEffects.gate ? Math.max(0, (micLevel.db - EasyEffects.gateFrom) / span) : -1
                unit: "dB"
                figureValue: Math.round(EasyEffects.gateThreshold)
                figureFrom: EasyEffects.gateFrom
                figureTo: EasyEffects.gateTo
                figureStep: 1
                onMoved: value => EasyEffects.setGateThreshold(EasyEffects.gateFrom + value * span)
                onAccepted: figure => EasyEffects.setGateThreshold(figure)
            }
            end: StyledSwitch {
                sizeScale: 0.6
                checked: EasyEffects.gate
                onClicked: EasyEffects.setGate(checked)
            }
        }
        ControlRow {
            id: levellerRow
            visible: EasyEffects.micReady
            text: Translation.tr("Volume leveller")
            symbol: "equalizer"
            lit: EasyEffects.leveller
            description: Translation.tr("Evens out speech")
            tip: Translation.tr("Evens out loud and quiet speech, so you're heard at one level")
            control: Item { Layout.fillWidth: true } // Its switch at the end
            end: StyledSwitch {
                sizeScale: 0.6
                checked: EasyEffects.leveller
                onClicked: EasyEffects.setLeveller(checked)
            }
        }
        ControlRow { // Hear yourself as others do: the mic after the effects, into the output, while the page is open
            visible: Audio.source?.audio !== undefined
            text: Translation.tr("Listen")
            symbol: page.listening ? "hearing" : "hearing_disabled"
            lit: page.listening
            // Speakers pick it up again and howl
            description: page.deviceName(Audio.sink) === Translation.tr("Speakers") ? Translation.tr("Use headphones")
                : EasyEffects.running ? Translation.tr("With the effects") : Translation.tr("Your mic as it is")
            tip: Translation.tr("Plays your mic back to you, as apps hear it. Stops when you leave this page")
            control: Item { Layout.fillWidth: true } // Its switch at the end
            end: StyledSwitch {
                sizeScale: 0.6
                checked: page.listening
                onClicked: page.listening = checked
            }
        }
        Repeater {
            model: ScriptModel { values: page.recording }
            delegate: AppRow { isOutput: false }
        }
    }
    // Listen: a loopback from the mic apps get (Easy Effects' own once it runs) to the default output. Only while
    // this page exists, so it can't be left on with the window shut
    property bool listening: false
    Process {
        running: page.listening
        command: ["pw-loopback", "-n", "ninomae-listen", "-l", "30",
            "-i", "node.name=ninomae-listen-in node.description=Listen",
            "-o", "node.name=ninomae-listen-out node.description=Listen"]
            .concat(EasyEffects.running ? ["-C", "easyeffects_source"] : [])
        onExited: page.listening = false
    }
    PageLinks { // Out to the full apps
        links: [
            { symbol: "graphic_eq", label: Translation.tr("Easy Effects"), shown: EasyEffects.running, run: () => EasyEffects.showWindow() },
            { symbol: "tune", label: Translation.tr("Advanced mixer"),
                run: () => Quickshell.execDetached(["bash", "-c", `${Config.options.apps.volumeMixer}`]) }
        ].filter(link => link.shown ?? true)
    }
    // The mic's level on the gate's slider, while the page is open and the gate on. Its peak in dB, falling back
    // slowly (a meter that jumps with every word can't be read); `active` while there's a level to show.
    // It moves 30 times a second, the loudest peak since: each move redraws the window, and at the peaks' own rate
    // (and a glide on each) it was redrawn at the screen's 240 Hz, ~18 % CPU while the page was open
    PwNodePeakMonitor {
        id: micLevel
        enabled: GlobalStates.controlCenterOpen && page.visible && EasyEffects.micReady && EasyEffects.gate
            && !(Audio.source?.audio?.muted ?? true)
        readonly property bool active: enabled && node !== null
        node: Audio.source
        property real db: -100
        property real loudest: -100
        onPeakChanged: loudest = Math.max(loudest, peak > 0 ? 20 * Math.log10(peak) : -100)
        onEnabledChanged: { db = -100; loudest = -100; }
    }
    Timer {
        interval: 33
        repeat: true
        running: micLevel.enabled
        onTriggered: {
            micLevel.db = Math.max(micLevel.loudest, micLevel.db - 3);
            micLevel.loudest = -100;
        }
    }

    // The end of a row: a device menu, or the room for one, so the rows' controls line up (the output's rows while
    // there's an output to pick; the mic's a narrower end for the effects' switches while there's one mic). `extra`
    // goes in it where there's no menu (a switch); with neither, the row's control goes out to the edge
    readonly property real micEnd: pickInput ? menuWidth : EasyEffects.micReady ? 64 : 0
    // The apps': their round button, wider when one plays somewhere else (that output's name, the menu)
    readonly property bool anyRouted: playing.some(node => routes[node.id] && routes[node.id].id !== Pipewire.defaultAudioSink?.id)
    readonly property real appEnd: anyRouted ? 150 : 36
    component DeviceMenu: Item {
        id: deviceMenu
        property var devices: []
        property var current: null
        property bool isOutput: true
        property bool shown: true
        property bool glow: true
        property bool routed: false // Somewhere other than the default: its name in the accent
        property bool compact: false // An app's: a round button, or just the name when it's routed; a narrower end
        property bool fits: false // Only as wide as what's in it (the sound card's button: no other rows to line up with)
        default property alias extra: extraRow.data
        readonly property bool hasExtra: extraRow.children.length > 0
        signal chosen(var node)
        // Nothing in it (no menu, nothing at its end): no room either, the row's control out to the edge
        // `fits`: from what's in it, not the row's own width: hidden (its button not there yet), it'd measure nothing
        // and never come back
        implicitWidth: fits ? Math.max(0, ...extraRow.children.map(child => child.implicitWidth)) : compact && isOutput ? (page.pickOutput ? page.appEnd : 0)
            : !shown && !hasExtra ? 0 : isOutput ? (page.pickOutput ? page.menuWidth : 0) : page.micEnd
        visible: implicitWidth > 0
        implicitHeight: 36
        StyledComboBox {
            visible: deviceMenu.shown
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: !deviceMenu.compact ? parent.width : deviceMenu.routed ? Math.min(implicitWidth, parent.width) : implicitHeight
            height: parent.height
            minimumWidth: deviceMenu.compact ? 0 : page.menuWidth
            iconOnly: deviceMenu.compact && !deviceMenu.routed
            lit: true
            glow: deviceMenu.glow
            accentText: deviceMenu.routed
            icon: page.deviceSymbol(deviceMenu.current, deviceMenu.isOutput)
            options: deviceMenu.devices.map(n => ({ displayName: page.deviceName(n), value: n.id }))
            value: deviceMenu.current?.id ?? -1
            onSelected: id => deviceMenu.chosen(deviceMenu.devices.find(n => n.id === id))
        }
        RowLayout {
            id: extraRow
            visible: !deviceMenu.shown
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        }
    }

    // A setting on one line in the volume rows' columns: the circle's room, the name (and what it's doing), `control`
    // where their sliders are (`controlWidth` for one with a width of its own, out to the edge with no `end`), `end` in
    // the end column
    component ControlRow: SettingsCard {
        id: controlRow
        property string text
        property string description
        property string tip // What it does, on hovering its name
        property string symbol // Its own circle (a card's first row), else the room for the volume rows'
        property bool lit: false // What it does is on: its circle lit
        property bool endFits: false // Its end only as wide as what's in it
        property bool isOutput: false
        property alias control: controlSlot.data
        property alias end: endSlot.extra
        readonly property real controlWidth: Math.floor(width - leftPadding - rightPadding - 34 - 12 - 160 - 12 - 2
            - (endSlot.visible ? endSlot.implicitWidth + 12 : 0))
        verticalPadding: 9
        leftPadding: 12
        rightPadding: 12
        minHeight: 52
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Item { // The volume rows' circle
                implicitWidth: 34
                implicitHeight: 34
                RowSquircle {
                    visible: controlRow.symbol !== ""
                    anchors.fill: parent
                    symbol: controlRow.symbol
                    accent: controlRow.lit
                }
            }
            RowText {
                Layout.fillWidth: false
                Layout.preferredWidth: 160
                Layout.maximumWidth: 160
                text: controlRow.text
                description: controlRow.description
                oneLine: true
                HoverHandler { id: nameHover }
                StyledToolTip {
                    text: controlRow.tip
                    extraVisibleCondition: text !== "" && nameHover.hovered
                }
                descriptionColor: controlRow.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
            }
            RowLayout {
                id: controlSlot
                Layout.fillWidth: true
                Layout.leftMargin: 2
                spacing: 12
            }
            DeviceMenu {
                id: endSlot
                isOutput: controlRow.isOutput
                fits: controlRow.endFits
                shown: false
            }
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
        oneLine: true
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
        oneLine: true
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
        DeviceMenu { // Recording apps: only the room, so their sliders line up with the mic's
            isOutput: appRow.isOutput
            shown: appRow.isOutput && page.pickOutput && appRow.playsOn !== null
            devices: page.outputs
            current: appRow.playsOn
            compact: true
            routed: appRow.playsOn !== null && appRow.playsOn.id !== Pipewire.defaultAudioSink?.id
            glow: routed
            onChosen: node => Audio.sendToOutput(appRow.node, node)
        }
    }
}
