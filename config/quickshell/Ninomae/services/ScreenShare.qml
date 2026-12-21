pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

/**
 * What's capturing your screen (Discord, OBS, a browser call), for the bar's capsule and its drawer. Hyprland's
 * screencast events say a share started (and on what: the screen or a window, its title), then the portal's PipeWire
 * nodes say what's sharing now (scripts/screenshare/shares.py): asked at once, then every few seconds while anything
 * is, and not at all otherwise. Stop ends a share (the app sees its stream end).
 */
Singleton {
    id: root
    // [{ node, app, binary, class, pid, name, icon, since }]: name and icon from the app's desktop entry
    property var shares: []
    readonly property bool active: shares.length > 0
    // The last share Hyprland told of: "monitor" or "window", and the window's title
    property string kind: ""
    property string target: ""
    property var started: ({}) // When each share (by node) was first seen, ms
    property string lastAnswer: "" // The script's last list: the same again changes nothing (the drawer's cards stay)

    function refresh() {
        if (!lister.running) lister.running = true;
    }
    function stop(node) {
        Quickshell.execDetached(["python3", "-I", Quickshell.shellPath("scripts/screenshare/shares.py"), "stop", String(node)]);
        soon.restart();
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "screencastv2") return;
            const [state, owner, ...title] = event.data.split(",");
            if (state === "1") {
                root.kind = owner;
                root.target = title.join(",");
            }
            soon.restart(); // The portal's node is up a moment after
        }
    }
    Timer {
        id: soon
        interval: 400
        onTriggered: root.refresh()
    }
    Timer { // While something's sharing: whether it still is
        interval: 3000
        repeat: true
        running: root.active
        onTriggered: root.refresh()
    }
    Process {
        id: lister
        command: ["python3", "-I", Quickshell.shellPath("scripts/screenshare/shares.py"), "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root.lastAnswer) return;
                let list = [];
                try { list = JSON.parse(text); } catch (e) { return; }
                root.lastAnswer = text;
                const now = Date.now();
                const started = {};
                root.shares = list.map(s => {
                    const entry = DesktopEntries.heuristicLookup(s.class || s.binary || s.app);
                    started[s.node] = root.started[s.node] ?? now;
                    return Object.assign(s, {
                        name: entry?.name || s.class || s.app || Translation.tr("An app"),
                        icon: entry?.icon ?? "",
                        since: started[s.node]
                    });
                });
                root.started = started;
            }
        }
    }
    Component.onCompleted: refresh() // A share already going when the shell starts
}
