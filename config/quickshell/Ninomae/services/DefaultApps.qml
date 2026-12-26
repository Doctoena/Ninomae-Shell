pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

/**
 * The apps that things open in (Settings → Advanced), through scripts/apps/default_apps.py. Files, pictures, links and
 * so on are the system's defaults; the terminal, code editor and the shell's own buttons are commands in Config's apps.
 */
Singleton {
    id: root
    property var kinds: ({}) // { kind: { id, command, options: [{ id, command }], get: [{ package, name }] } }
    property string installing: "" // The kind an app's being installed for
    readonly property var script: ["python3", "-IS", Quickshell.shellPath("scripts/apps/default_apps.py")]
    readonly property var options: ({ terminal: "terminal", code: "codeEditor", taskManager: "taskManager",
        volumeMixer: "volumeMixer", network: "network", bluetooth: "bluetooth" }) // Kinds that are a command, and where

    function entry(id) { return id ? DesktopEntries.byId(id) : null; }
    // The app's name, else the program ("nm-connection-editor"), "" for none
    function nameOf(kind) {
        const now = root.kinds[kind];
        return root.entry(now?.id)?.name || (now?.id || now?.command.split(" ")[0].split("/").pop()) || "";
    }
    function refresh() { reader.running = true; }
    function choose(kind, id, command) {
        const option = root.options[kind];
        if (option) {
            const apps = Config.options.apps;
            if (kind === "terminal") { // The apps that run in it move along
                const before = apps.terminal + " ";
                for (const key of Object.values(root.options))
                    if (key !== "terminal" && apps[key].startsWith(before)) apps[key] = command + " " + apps[key].slice(before.length);
            }
            apps[option] = command;
            if (kind === "network") apps.networkEthernet = command; // The same button on a wired connection
        } else {
            Quickshell.execDetached([...root.script, "set", kind, id]);
        }
        const kinds = Object.assign({}, root.kinds); // Shown at once, read again when it's written
        kinds[kind] = Object.assign({}, kinds[kind], { id: id, command: command });
        root.kinds = kinds;
        soon.restart();
    }
    // In a terminal, where dnf asks you
    function install(kind, name) {
        Quickshell.execDetached([...Config.options.apps.terminal.split(" "), ...root.script, "get", kind, name]);
        root.installing = kind;
        gaveUp.restart();
    }

    Timer { id: soon; interval: 1500; onTriggered: root.refresh() }
    // An installed app is noticed below. This is for one with no menu entry: seldom, as each look reads every app
    Timer { interval: 15000; repeat: true; running: root.installing !== ""; onTriggered: root.refresh() }
    Timer { id: gaveUp; interval: 600000; onTriggered: root.installing = "" }
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() { soon.restart(); }
    }
    Process {
        id: reader
        running: true
        command: [...root.script, "state"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const now = JSON.parse(text), kind = root.installing;
                    if (kind && now[kind].get.length < root.kinds[kind].get.length) root.installing = "";
                    root.kinds = now;
                } catch (e) { console.warn("[DefaultApps]", e); }
            }
        }
    }
}
