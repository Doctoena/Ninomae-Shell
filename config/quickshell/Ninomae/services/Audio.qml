pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
/**
 * A nice wrapper for default Pipewire audio sink and source, and apps' volumes.
 */
Singleton {
    id: root
    property bool ready: Pipewire.defaultAudioSink?.ready ?? false
    property PwNode sink: Pipewire.defaultAudioSink
    property PwNode source: Pipewire.defaultAudioSource
    readonly property real hardMaxValue: 2.00 // People keep joking about setting volume to 5172% so...
    property string audioTheme: Config.options.sounds.theme
    signal sinkProtectionTriggered(string reason);
    PwObjectTracker {
        objects: [sink, source]
    }
    Connections { // Protection against sudden volume changes
        target: sink?.audio ?? null
        property bool lastReady: false
        property real lastVolume: 0
        function onVolumeChanged() {
            if (!Config.options.audio.protection.enable) return;
            const newVolume = sink.audio.volume;
            // when resuming from suspend, we should not write volume to avoid pipewire volume reset issues
            if (isNaN(newVolume) || newVolume === undefined || newVolume === null) {
                lastReady = false;
                lastVolume = 0;
                return;
            }
            if (!lastReady) {
                lastVolume = newVolume;
                lastReady = true;
                return;
            }
            const maxAllowedIncrease = Config.options.audio.protection.maxAllowedIncrease / 100;
            const maxAllowed = Config.options.audio.protection.maxAllowed / 100;
            if (newVolume - lastVolume > maxAllowedIncrease) {
                sink.audio.volume = lastVolume;
                root.sinkProtectionTriggered(Translation.tr("Illegal increment"));
            } else if (newVolume > maxAllowed || newVolume > root.hardMaxValue) {
                root.sinkProtectionTriggered(Translation.tr("Exceeded max allowed"));
                sink.audio.volume = Math.min(lastVolume, maxAllowed);
            }
            lastVolume = sink.audio.volume;
        }
    }
    // An app's volume, on all its streams. Spotify puts its own volume back on its stream at every song, so it's told
    // too, over MPRIS, on the same scale as the stream's: without that the next song undid the change. Only apps whose
    // MPRIS volume is their stream's: a browser's is likely the page's player, and setting both would turn it down twice
    readonly property list<string> streamVolumePlayers: ["spotify"]
    function setAppVolume(nodes, value) {
        nodes.forEach(n => { if (n?.audio) n.audio.volume = value; });
        const players = Mpris.players.values.filter(p => p.volumeSupported && p.canControl
            && root.streamVolumePlayers.includes(p.desktopEntry.toLowerCase()));
        if (players.length === 0)
            return;
        const name = AppSearch.streamAppName(nodes[0]);
        players.forEach(p => { if (AppSearch.playerName(p) === name) p.volume = value; });
    }
    // Where an app plays: a stream's target in PipeWire's metadata (WirePlumber moves it). The default output clears
    // it, so the app follows the default again when that changes; with Easy Effects running, the default is its sink
    // (it plays into the default output), else the app would skip the effects. Another output skips them
    function sendToOutput(stream, sink) {
        if (!stream || !sink) return;
        const toDefault = sink.id === Pipewire.defaultAudioSink?.id;
        Quickshell.execDetached(toDefault && EasyEffects.running
            ? ["pw-metadata", String(stream.id), "target.object", "easyeffects_sink"]
            : toDefault ? ["pw-metadata", "-d", String(stream.id), "target.object"]
            : ["pw-metadata", String(stream.id), "target.object", sink.name]);
    }
    // One scroll notch on a volume area: finer steps under 10%. Does nothing while there's
    // no output (e.g. Bluetooth earbuds switching to headset mode for a call)
    function stepVolume(up) {
        const a = root.sink?.audio;
        if (!a) return;
        const step = a.volume < 0.1 ? 0.01 : 0.02;
        a.volume = up ? Math.min(1, a.volume + step) : Math.max(0, a.volume - step);
    }
    // Plays /usr/share/sounds/<theme>/stereo/<name>.oga (or .ogg) with the lightest player installed:
    // pw-play or canberra-gtk-play, ffplay (all of FFmpeg) only as a last resort. The path is an argument
    function playSystemSound(soundName) {
        Quickshell.execDetached(["sh", "-c", `
            for f in "$1.oga" "$1.ogg"; do
                [ -f "$f" ] || continue
                if command -v pw-play >/dev/null; then exec pw-play "$f"
                elif command -v canberra-gtk-play >/dev/null; then exec canberra-gtk-play -f "$f"
                else exec ffplay -nodisp -autoexit -loglevel quiet "$f"; fi
            done`, "play-sound", `/usr/share/sounds/${root.audioTheme}/stereo/${soundName}`]);
    }
}
