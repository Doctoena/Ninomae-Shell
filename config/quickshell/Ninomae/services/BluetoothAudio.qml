pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * A Bluetooth headset's audio mode, from its PipeWire device: "hq" (A2DP: the best sound, no mic) or "mic" (the
 * headset profile: the mic on, lower quality). Each mode picks the device's best codec for it (the highest priority).
 * The control centre's Bluetooth page refreshes it while open.
 *   modes["80:7B:1E:04:6A:57"]: { id, mode: "hq" | "mic" | "", hq: profile index | null, mic: … }
 *   set(address, "mic")
 */
Singleton {
    id: root
    property var modes: ({})

    function refresh() { dumpProc.running = true; }
    function set(address, mode) {
        const d = modes[address];
        const index = d?.[mode];
        if (index === null || index === undefined) return;
        Quickshell.execDetached(["wpctl", "set-profile", String(d.id), String(index)]);
        refreshLater.restart();
    }

    Process {
        id: dumpProc
        command: ["bash", "-c", `pw-dump | jq -c '[.[] | select(.info.props["device.api"] == "bluez5" and .info.props["media.class"] == "Audio/Device")
            | (.info.params.EnumProfile // []) as $p
            | def best(prefix): [$p[] | select((.name | startswith(prefix)) and .available != "no")] | max_by(.priority) | .index;
            { address: .info.props["api.bluez5.address"], id, active: (.info.params.Profile[0].name // ""),
              hq: best("a2dp-sink"), mic: best("headset-head-unit") }]'`]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {};
                try {
                    for (const d of JSON.parse(text || "[]")) {
                        const mode = d.active.startsWith("a2dp-sink") ? "hq" : d.active.startsWith("headset-head-unit") ? "mic" : "";
                        found[d.address] = { id: d.id, mode, hq: d.hq, mic: d.mic };
                    }
                } catch (e) {}
                root.modes = found;
            }
        }
    }
    Timer { // After a switch: the profile takes a moment
        id: refreshLater
        interval: 800
        onTriggered: root.refresh()
    }
}
