pragma Singleton

import qs.modules.common
import qs.modules.screenRecorder // Not used by name (that would load it): so live reload watches its files
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * The way in to the screen recorder: its shortcut (Super+Shift+R) and IPC. The recorder itself (modules/screenRecorder:
 * the window, the editor, what records) is loaded when one of them wants it, and dropped a few seconds after it was
 * last in use. The shell only: Settings runs apart, and a second recorder there would take over a recording going on.
 * IPC: `qs -c Ninomae ipc call recorder open|toggle|stop|pause|screen|dismiss|edit <file>` (screen: the screen in focus at
 * once, without the window. edit: the window open on that recording, editing it)
 */
Singleton {
    id: root
    readonly property var service: loader.item?.service ?? null // null while it isn't loaded
    readonly property string state: service?.state ?? "idle" // As its own: idle, counting, recording, saved
    // The box last used on a monitor, by its name (kept over a restart), or null
    function lastArea(name) {
        const b = Persistent.states.recorder.areas[name];
        return b ? Qt.rect(b[0], b[1], b[2], b[3]) : null;
    }
    function keepArea(name, box) {
        Persistent.states.recorder.areas = Object.assign({}, Persistent.states.recorder.areas, { [name]: [box.x, box.y, box.width, box.height] });
    }

    function load() {} // Called from shell.qml: the shortcut works without a bar too
    function wanted() { // The recorder, loaded if it isn't
        loader.active = true;
        idle.restart(); // Dropped again if nothing came of it
        return root.service;
    }
    function open() { wanted()?.open(); }

    LazyLoader {
        id: loader
        source: Qt.resolvedUrl("../modules/screenRecorder/Recorder.qml")
    }
    Timer { // A little after it was last in use, so opening it again right away is instant
        id: idle
        interval: 5000
        running: loader.active && !(root.service?.inUse ?? false)
        onTriggered: if (!(root.service?.inUse ?? false)) loader.active = false
    }
    FileView { // A recording from before a restart of the shell, still going or ended meanwhile: the recorder takes it back
        path: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/ninomae-recording.json`
        printErrors: false // Mostly there's none
        onLoaded: root.wanted()?.adopt()
    }

    IpcHandler {
        target: "recorder"
        function open(): void { root.open(); }
        function toggle(): void { root.wanted()?.toggle(); }
        function stop(): void { root.service?.stop(); }
        function pause(): void { root.service?.togglePause(); }
        function screen(): void { root.wanted()?.recordScreen(); }
        function dismiss(): void { root.service?.dismiss(); }
        function edit(path: string): void { root.wanted()?.openEdit(path); }
    }
    GlobalShortcut {
        name: "screenRecord"
        description: "Opens the screen recorder, or stops a recording"
        onPressed: root.wanted()?.toggle()
    }
}
