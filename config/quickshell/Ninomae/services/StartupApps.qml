pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

/**
 * The apps that start when you log in (Settings → Startup). scripts/startup/startup.py starts them, once per Hyprland
 * session, and says how each start went. The list is ~/.config/ninomae-shell/startup.json. Steam's switch is
 * gameLauncher.steamAtLogin, which Settings → Games has too.
 */
Singleton {
    id: root
    readonly property string script: Quickshell.shellPath("scripts/startup/startup.py")
    function load() { Quickshell.execDetached(["python3", "-I", root.script, "run"]); } // From shell.qml, not from Settings

    // ── The list, for the page ──
    property bool watching: false // The page is open: keep how they're doing up to date
    property var found: ({ apps: {}, asked: [], trayApps: [] }) // startup.py status
    readonly property var stored: store.value.apps ?? []
    readonly property bool steamOn: Config.ready && Config.options.gameLauncher.steamAtLogin
    // { id, on, how, workspace, offered (an app's own wish, nothing you've set), tray, running, went, installed }
    readonly property var apps: {
        const list = root.stored.map(a => Object.assign({}, a, a.id === "steam" ? { on: root.steamOn } : {}));
        if (root.steamOn && !list.some(a => a.id === "steam")) list.push({ id: "steam", on: true, how: "tray" });
        for (const id of root.found.asked)
            if (!list.some(a => a.id === id) && !(store.value.forgotten ?? []).includes(id)) list.push({ id: id, on: false, offered: true });
        return list.map(a => {
            const now = root.found.apps[a.id] ?? { installed: true, tray: root.found.trayApps.includes(a.id), running: false, went: "" };
            const how = a.how === "workspace" || (a.how === "tray" && now.tray) ? a.how : a.offered && now.tray ? "tray" : "window";
            return Object.assign({ workspace: 1, offered: false }, a, now, { how: how });
        });
    }

    function save(apps, forgotten) { store.commit({ apps: apps, forgotten: forgotten ?? store.value.forgotten ?? [] }); }
    // Changes one of them, putting it on the list first when it isn't yet
    function change(id, changes) {
        const now = root.apps.find(a => a.id === id) ?? { on: true, how: root.found.trayApps.includes(id) ? "tray" : "window", workspace: 1 };
        const next = Object.assign({ id: id, on: now.on, how: now.how, workspace: now.workspace }, changes);
        if (id === "steam") Config.set("gameLauncher.steamAtLogin", next.on);
        const at = root.stored.findIndex(a => a.id === id);
        root.save(at < 0 ? root.stored.concat([next]) : root.stored.map((a, i) => i === at ? next : a), (store.value.forgotten ?? []).filter(f => f !== id));
        root.refresh();
    }
    function add(id) { root.change(id, { on: true }); }
    function remove(id) { // One an app asked for isn't offered again either
        if (id === "steam") Config.set("gameLauncher.steamAtLogin", false);
        const forgotten = store.value.forgotten ?? [];
        root.save(root.stored.filter(a => a.id !== id), root.found.asked.includes(id) && !forgotten.includes(id) ? forgotten.concat([id]) : forgotten);
        root.refresh();
    }
    function start(id) {
        Quickshell.execDetached(["python3", "-I", root.script, "start", id]);
        soon.restart();
    }
    function refresh() { if (root.watching) statusProc.running = true; }
    onWatchingChanged: {
        if (!watching) return;
        store.load();
        root.refresh();
    }

    JsonStore {
        id: store
        filePath: `${Directories.shellConfig}/startup.json`
        defaultValue: ({ apps: [], forgotten: [] })
        autoLoad: false
        ensureDir: false
    }
    Process {
        id: statusProc
        property string last: ""
        command: ["python3", "-I", root.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === statusProc.last) return; // Nothing new: the page needn't work itself out again
                try { root.found = JSON.parse(text); } catch (e) { return; }
                statusProc.last = text;
            }
        }
    }
    Timer { id: soon; interval: 700; onTriggered: root.refresh() }
    Timer { running: root.watching; interval: 4000; repeat: true; onTriggered: root.refresh() }
}
