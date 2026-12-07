pragma Singleton
pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Easy Effects, the mic's and the output's effects (started with Hyprland, execs.lua), over its local socket
 * ($XDG_RUNTIME_DIR/EasyEffectsServer): a line a command, a line back for each get_*, in order (`pending`).
 * The mic's chain is Ninomae's preset (assets/easyeffects/input/ninomae-mic.json): RNNoise, a gate, a compressor (the
 * leveller); the output's is one of the EQ presets (`outputPresets`), for everything playing. Both are copied into
 * Easy Effects' own folder at each connection (they're only ours, ninomae-*), and loaded the first time (it had none).
 * The state is read back from Easy Effects: on connecting and when the control centre opens (the Easy Effects window
 * may have changed it). It forgets it all over a reboot, so what's read is kept too (Persistent's sound) and put back
 * when it starts afresh (no preset loaded).
 * The output presets are all the same five EQ points (`bands`: a low shelf, three bells, a high shelf), the graph's
 * (SoundPage's EqGraph): moved there, they're set live, and on letting go saved as ninomae-custom (written straight into
 * Easy Effects' folder, never copied over) and loaded, so it's what Easy Effects says is loaded.
 */
Singleton {
    id: root
    readonly property bool running: socket.connected
    readonly property string micPreset: "ninomae-mic"
    property string inputPreset: ""
    property string outputPreset: ""
    readonly property bool micReady: running && inputPreset === micPreset // Another preset loaded: our rows can't set it

    // Noise suppression, as Sonar's steps: 0 off, 1 minimal (half the cleaned signal: −6 dB), 2 medium (all of it),
    // 3 maximum (and its voice detection: what isn't a voice goes quiet)
    property int suppression: 2
    property bool gate: true
    property real gateThreshold: -45 // dB: quieter than this is cut
    readonly property real gateFrom: -70
    readonly property real gateTo: -10 // Its slider is the mic's meter too (SoundPage): room above for a voice
    property bool leveller: false

    readonly property list<var> outputPresets: [
        { value: "ninomae-flat", displayName: Translation.tr("Flat"), icon: "horizontal_rule", description: Translation.tr("As it is") },
        { value: "ninomae-music", displayName: Translation.tr("Music"), icon: "music_note",
            description: Translation.tr("Fuller lows, more sparkle") },
        { value: "ninomae-bass", displayName: Translation.tr("Bass"), icon: "speaker", description: Translation.tr("Heavier lows") },
        { value: "ninomae-movie", displayName: Translation.tr("Movie"), icon: "movie", description: Translation.tr("Deeper lows and clearer dialogue") },
        { value: "ninomae-game", displayName: Translation.tr("Game"), icon: "stadia_controller",
            description: Translation.tr("Footsteps forward, explosions back") },
        { value: "ninomae-voice", displayName: Translation.tr("Voice"), icon: "record_voice_over",
            description: Translation.tr("Clearer voices in calls and videos") },
        { value: root.customPreset, displayName: Translation.tr("Custom"), icon: "tune",
            description: Translation.tr("Your own curve, from the graph") },
    ]
    readonly property string customPreset: "ninomae-custom"

    // The output's EQ: [{ type: "Lo-shelf" | "Bell" | "Hi-shelf" | …, frequency: Hz, gain: dB, q }], as Easy Effects
    // has it (its left channel: the presets don't split them, so both are set alike)
    property var bands: []
    readonly property int bandCount: 5 // As many as the presets have (assets/easyeffects/output)
    readonly property real eqFrom: 20 // Hz, the graph's ends
    readonly property real eqTo: 20000
    readonly property real eqRange: 12 // ± dB
    readonly property var eqTypes: ["Off", "Bell", "Hi-pass", "Hi-shelf", "Lo-pass", "Lo-shelf", "Notch", "Resonance"]
    readonly property string presetFolder: `${Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share"}/easyeffects`

    // Its own sink and mic: where apps go to get the effects, not devices of their own
    function load() {} // Referenced from shell.qml: connected from the start, so a fresh start's settings go back at once
    function isOwnNode(node) {
        return node?.name === "easyeffects_sink" || node?.name === "easyeffects_source";
    }
    function start() {
        Quickshell.execDetached(["easyeffects", "--service-mode", "--hide-window"]);
        retry.restart();
    }
    function showWindow() {
        if (root.running) send("show_window");
        else Quickshell.execDetached(["easyeffects"]);
    }
    function useMicPreset() {
        send(`load_preset:input:${root.micPreset}`);
        root.refresh();
    }
    function setOutputPreset(name) {
        if (name === root.outputPreset) return;
        if (name === root.customPreset && customFile.text().trim() === "") { // None yet: the curve as it is, as yours
            saveCurve();
            return;
        }
        root.outputPreset = name;
        send(`load_preset:output:${name}`);
        readBands();
        remember();
    }
    // A point moved on the graph: set live (rounded, so a drag doesn't send every pixel's worth)
    function setBand(index, frequency, gain, q) {
        const band = root.bands[index];
        if (!band) return;
        const f = Math.max(root.eqFrom, Math.min(root.eqTo, frequency ?? band.frequency));
        const next = {
            type: band.type,
            frequency: Number(f.toPrecision(f < 1000 ? 2 : 3)), // 110 Hz, 2.45 kHz: finer steps than a drag needs
            gain: Math.round(Math.max(-root.eqRange, Math.min(root.eqRange, gain ?? band.gain)) * 2) / 2,
            q: Math.round(Math.max(0.3, Math.min(6, q ?? band.q)) * 10) / 10,
        };
        if (next.frequency === band.frequency && next.gain === band.gain && next.q === band.q) return;
        const copy = root.bands.slice();
        copy[index] = next;
        root.bands = copy;
        for (const side of ["left", "right"]) {
            if (next.frequency !== band.frequency) setOutput(`${side}:band${index}Frequency`, next.frequency);
            if (next.gain !== band.gain) setOutput(`${side}:band${index}Gain`, next.gain);
            if (next.q !== band.q) setOutput(`${side}:band${index}Q`, next.q);
        }
    }
    // Let go: headroom for the biggest boost (it can't clip), and the curve kept as Custom
    function saveCurve() {
        if (root.bands.length === 0) return;
        const headroom = -Math.max(0, ...root.bands.map(band => band.gain));
        setOutput("inputGain", headroom);
        const channel = {};
        root.bands.forEach((band, i) => channel[`band${i}`] = { type: band.type, mode: "RLC (BT)", slope: "x1", solo: false,
            mute: false, gain: band.gain, frequency: band.frequency, q: band.q });
        customFile.setText(JSON.stringify({ output: { blocklist: [], plugins_order: ["equalizer#0"], "equalizer#0": {
            bypass: false, "input-gain": headroom, "output-gain": 0, mode: "IIR", "split-channels": false,
            "num-bands": root.bands.length, left: channel, right: channel } } }, null, 4));
    }
    function setOutput(property, value) {
        send(`set_property:output:equalizer:0:${property}:${value}`);
    }
    function readBands() {
        const read = [];
        for (let i = 0; i < root.bandCount; i++) {
            const band = read[i] = { type: "Off", frequency: 1000, gain: 0, q: 1 };
            const prefix = `get_property:output:equalizer:0:left:band${i}`;
            ask(`${prefix}Type`, value => band.type = root.eqTypes[Number(value)] ?? "Off");
            ask(`${prefix}Frequency`, value => band.frequency = Number(value) || 1000);
            ask(`${prefix}Gain`, value => band.gain = Number(value) || 0);
            ask(`${prefix}Q`, value => {
                band.q = Number(value) || 1;
                if (i === root.bandCount - 1) root.bands = read;
            });
        }
    }
    function setSuppression(level) {
        root.suppression = level;
        set("rnnoise", "bypass", level === 0);
        if (level !== 0) {
            set("rnnoise", "wet", level === 1 ? -6 : 0);
            set("rnnoise", "enableVad", level === 3);
        }
        remember();
    }
    function setGate(on) {
        root.gate = on;
        set("gate", "bypass", !on);
        remember();
    }
    function setGateThreshold(db) { // Whole dB: a drag sends each one once, not every pixel
        const rounded = Math.round(Math.max(root.gateFrom, Math.min(root.gateTo, db)));
        if (rounded === root.gateThreshold) return;
        root.gateThreshold = rounded;
        set("gate", "curveThreshold", rounded);
        remember();
    }
    function setLeveller(on) {
        root.leveller = on;
        set("compressor", "bypass", !on);
        remember();
    }

    // Kept for the next start (the mic's only while it's our preset: another's settings aren't these rows')
    property bool restorePending: false
    function remember() {
        if (!Persistent.ready || root.restorePending) return;
        const kept = Persistent.states.sound;
        if (root.outputPreset !== "") kept.outputPreset = root.outputPreset;
        if (!root.micReady) return;
        kept.suppression = root.suppression;
        kept.gate = root.gate;
        kept.gateThreshold = root.gateThreshold;
        kept.leveller = root.leveller;
    }
    // Started afresh: our presets loaded and what was set put back (the socket takes them in order), then read back
    function restore() {
        root.restorePending = false;
        const sound = Persistent.states.sound; // Read whole first: each setter keeps them all again
        const kept = { output: sound.outputPreset, suppression: sound.suppression, gate: sound.gate,
            threshold: sound.gateThreshold, leveller: sound.leveller };
        send(`load_preset:input:${root.micPreset}`);
        root.outputPreset = kept.output || "ninomae-flat";
        send(`load_preset:output:${root.outputPreset}`);
        setSuppression(kept.suppression);
        setGate(kept.gate);
        root.gateThreshold = kept.threshold;
        set("gate", "curveThreshold", kept.threshold); // Not setGateThreshold: it skips the value it thinks is set
        setLeveller(kept.leveller);
        refresh();
    }

    // Reads everything back from Easy Effects
    function refresh() {
        if (!root.running) return;
        ask("get_last_loaded_preset:input", value => root.inputPreset = value);
        ask("get_last_loaded_preset:output", value => root.outputPreset = value);
        let bypassed = false, wet = 0;
        ask("get_property:input:rnnoise:0:bypass", value => bypassed = value === "true");
        ask("get_property:input:rnnoise:0:wet", value => wet = Number(value));
        ask("get_property:input:rnnoise:0:enableVad", value => {
            root.suppression = bypassed ? 0 : value === "true" ? 3 : wet < -0.5 ? 1 : 2;
        });
        ask("get_property:input:gate:0:bypass", value => root.gate = value === "false");
        ask("get_property:input:gate:0:curveThreshold", value => { if (!isNaN(Number(value))) root.gateThreshold = Number(value); });
        ask("get_property:input:compressor:0:bypass", value => {
            root.leveller = value === "false";
            root.remember();
        });
        readBands();
    }

    function set(plugin, property, value) {
        send(`set_property:input:${plugin}:0:${property}:${value}`);
    }
    function send(line) {
        if (!socket.connected) return;
        socket.write(line + "\n");
        socket.flush();
    }
    property var pending: [] // Handlers for the replies to come, first first
    // A preset's name comes back as an empty line when none is loaded, and SplitParser holds an empty line back until
    // the next one (it reads "\nnext"): a question after it, whose answer is never empty, brings it out
    function ask(line, handler) {
        if (!socket.connected) return;
        root.pending.push(handler);
        send(line);
        if (line.startsWith("get_last_loaded_preset")) {
            root.pending.push(null);
            send("get_property:input:rnnoise:0:bypass");
        }
    }

    Socket {
        id: socket
        path: `${Directories.runtime}/EasyEffectsServer`
        connected: true
        parser: SplitParser {
            onRead: data => data.split("\n").forEach(line => { // An empty answer comes stuck to the next (above)
                const handler = root.pending.shift();
                if (handler && line !== "error_plugin_not_found") handler(line.trim());
            })
        }
        onConnectedChanged: {
            root.pending = [];
            if (connected) presetCopier.running = true;
            else retry.restart();
        }
    }
    // Easy Effects not up yet (it starts with Hyprland, as the shell does), or restarted: try again now and then
    Timer {
        id: retry
        interval: 3000
        repeat: true
        running: !socket.connected
        onTriggered: socket.connected = true
    }
    // Our presets into Easy Effects' folder, then the first time (none loaded yet) they're loaded
    Process {
        id: presetCopier
        command: ["sh", "-c", `d="\${XDG_DATA_HOME:-$HOME/.local/share}/easyeffects"
            mkdir -p "$d/input" "$d/output" && cp -f "$1"/input/*.json "$d/input/" && cp -f "$1"/output/*.json "$d/output/"`,
            "copy-presets", FileUtils.trimFileProtocol(`${Directories.assetsPath}/easyeffects`)]
        onExited: {
            root.ask("get_last_loaded_preset:input", value => {
                if (value !== "") root.refresh();
                else if (Persistent.ready) root.restore();
                else root.restorePending = true; // Put back once the shell's state is read
            });
        }
    }
    FileView { // The Custom preset: there once a curve's been made on the graph
        id: customFile
        path: `${root.presetFolder}/output/${root.customPreset}.json`
        atomicWrites: true
        printErrors: false
        onSaved: {
            root.outputPreset = root.customPreset;
            root.send(`load_preset:output:${root.customPreset}`);
            root.remember();
        }
    }
    Connections {
        target: Persistent
        function onReadyChanged() {
            if (Persistent.ready && root.restorePending && root.running) root.restore();
        }
    }
    Connections {
        target: GlobalStates
        function onControlCenterOpenChanged() {
            if (GlobalStates.controlCenterOpen) root.refresh();
        }
    }
}
