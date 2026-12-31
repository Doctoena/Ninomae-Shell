pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.common

/**
 * How loud the bar's player is, in bands from bass to treble (the bar's visualizer, the media drawer's track), from
 * cava. It hears only that player's app: its streams are linked to a capture of our own (scripts/media/visualizer.sh),
 * so a game or a call doesn't show, nor does the output it plays on matter. It only runs while something shows the
 * bands (`watchers`), and a little after: starting it takes a second of the processor, so a short pause or a look at a
 * fullscreen window doesn't start it again.
 */
Singleton {
    id: root
    readonly property int count: 20 // As in its config
    property var levels: [] // 0 to 1 each; empty while it isn't running (a plain array: a list<real> is copied at every read)
    // The level at a place from the bass (0) to the treble (1), between the two bands round it
    function levelAt(place) {
        if (levels.length < count) return 0;
        const at = Math.max(0, Math.min(1, place)) * (count - 1), band = Math.floor(at);
        return levels[band] + ((levels[band + 1] ?? levels[band]) - levels[band]) * (at - band);
    }
    // The loudest of a group of bands: the `index`th of `groups`
    function groupLevel(index, groups) {
        const size = count / groups;
        return Math.max(0, ...levels.slice(index * size, (index + 1) * size));
    }
    property int watchers: 0 // SoundWatch.qml
    property bool available: true // Off once it won't run (cava isn't installed)
    property bool unheard: false // The player plays, but none of its streams are here (on another device, say)
    readonly property bool usable: available && !unheard
    onWatchersChanged: {
        if (watchers > 0) {
            stopLater.stop();
            if (available) cava.running = true;
        } else stopLater.restart();
    }
    Timer { id: stopLater; interval: 15000; onTriggered: cava.running = false }
    Process {
        id: cava
        command: [`${Directories.scriptPath}/media/visualizer.sh`]
        property string lastFrame: ""
        property bool worked: false // It has given a frame since the shell started: it's installed
        stdout: SplitParser {
            onRead: frame => {
                cava.worked = true;
                restart.interval = 3000;
                if (frame === cava.lastFrame) return; // Silence: the same zeros over and over
                cava.lastFrame = frame;
                root.levels = balance.even(frame.split(";", root.count).map(n => Number(n) / 1000));
            }
        }
        onRunningChanged: if (!running) {
            root.levels = [];
            lastFrame = "";
            if (root.watchers === 0) return;
            // Ended on its own (the sound server restarting): again until it's back. Or it never got going
            if (worked) restart.restart();
            else root.available = false;
        }
    }
    Timer { // Less and less often while it doesn't last
        id: restart
        interval: 3000
        onTriggered: {
            interval = Math.min(60000, interval * 2);
            cava.running = root.watchers > 0;
        }
    }

    // Each band between its own usual lows and highs of the last few seconds (part way: a loud band still stands out),
    // or the bass did all the moving and the treble hummed along at one height
    QtObject {
        id: balance
        property var lows: []
        property var highs: []
        function even(frame) {
            if (lows.length !== frame.length) {
                lows = frame.map(() => 0);
                highs = frame.map(() => 0.3);
            }
            const glide = 0.008; // Per frame: about four seconds, at visualizer.conf's 30 a second
            let top = 0;
            frame.forEach((level, i) => {
                highs[i] = Math.max(level, highs[i] + (level - highs[i]) * glide);
                lows[i] = Math.min(level, lows[i] + (level - lows[i]) * glide);
                top = Math.max(top, highs[i]);
            });
            return frame.map((level, i) => {
                const low = lows[i] * 0.6, high = Math.max(0.15, highs[i] * 0.7 + top * 0.3);
                return Math.max(0, Math.min(1, (level - low) / (high - low)));
            });
        }
    }

    // ── The player's streams, linked to the capture as they come and go. All are tracked: a stream's names only arrive
    // once it is (as the media drawer's) ──
    readonly property var appStreams: cava.running || unheard ? Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio) : []
    PwObjectTracker { objects: root.appStreams }
    readonly property PwNode capture: cava.running ? Pipewire.nodes.values.find(n => n.name === "ninomae-visualizer") ?? null : null
    readonly property string playerApp: AppSearch.playerName(MprisController.activePlayer)
    readonly property var wanted: playerApp === "" ? [] : appStreams.filter(n => AppSearch.streamAppName(n) === playerApp).map(n => n.id)
    // What's joined now, read from PipeWire rather than remembered: a stream made again can come back under the same id
    // (not with a PwNodeLinkTracker: for a capture it only has the links going out)
    readonly property var linked: capture ? Pipewire.linkGroups.values.filter(group => group.source && group.target?.id === capture.id)
        .map(group => group.source.id) : []
    readonly property var missing: wanted.filter(id => !linked.includes(id))
    readonly property var extra: linked.filter(id => !wanted.includes(id))
    onWantedChanged: {
        linker.interval = 100;
        if (wanted.length > 0) Qt.callLater(root.hearAgain);
    }
    onPlayerAppChanged: Qt.callLater(root.hearAgain)
    function hearAgain() { unheard = false; } // A turn later: the streams above are worked out from it
    Timer { // Not at once: a browser makes its stream again on every play
        interval: 4000
        running: root.watchers > 0 && root.wanted.length === 0
        onTriggered: root.unheard = true
    }
    Timer { // Until they match: a stream's ports come a moment after it does. Less and less often if they never do
        id: linker
        interval: 100
        repeat: true
        running: root.capture !== null && (root.missing.length > 0 || root.extra.length > 0)
        onRunningChanged: if (!running) interval = 100
        onTriggered: {
            const own = String(root.capture.id);
            root.missing.forEach(id => Quickshell.execDetached(["pw-link", String(id), own]));
            root.extra.forEach(id => Quickshell.execDetached(["pw-link", "-d", String(id), own]));
            interval = Math.min(5000, interval * 2);
        }
    }
}
