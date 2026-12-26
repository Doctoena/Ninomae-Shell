import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Something the shell itself holds (the night light, Stay awake), for Settings, a program of its own. The shell's
 * IpcHandler for `target` answers state() in JSON and sends changed(state) each time it changes.
 *   ShellState { id: idle; target: "idle" }   idle.value.awake   idle.tell("setAwake", true)
 */
Scope {
    id: root
    required property string target
    property var value: ({}) // Empty until the shell has answered
    function tell(...args) { Quickshell.execDetached(["qs", "-c", "Ninomae", "ipc", "call", root.target, ...args.map(String)]); }
    function read(text) { try { root.value = JSON.parse(text); } catch (e) {} }
    Process {
        id: ask
        running: true
        command: ["qs", "-c", "Ninomae", "ipc", "call", root.target, "state"]
        stdout: StdioCollector { onStreamFinished: root.read(text) }
    }
    Process {
        id: listen
        running: true
        command: ["qs", "-c", "Ninomae", "ipc", "listen", root.target, "changed"]
        stdout: SplitParser { onRead: line => root.read(line) }
        onExited: again.start() // The shell restarted
    }
    Timer { id: again; interval: 2000; onTriggered: listen.running = ask.running = true }
}
