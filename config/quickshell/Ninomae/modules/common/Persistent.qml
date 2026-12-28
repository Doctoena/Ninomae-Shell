pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
Singleton {
    id: root
    property alias states: persistentStatesJsonAdapter
    property string fileDir: Directories.state
    property string fileName: "states.json"
    property string filePath: `${root.fileDir}/${root.fileName}`
    property bool ready: false
    property string previousHyprlandInstanceSignature: ""
    property bool isNewHyprlandInstance: previousHyprlandInstanceSignature !== states.hyprlandInstanceSignature
    onReadyChanged: {
        root.previousHyprlandInstanceSignature = root.states.hyprlandInstanceSignature
        root.states.hyprlandInstanceSignature = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    }
    Timer {
        id: fileReloadTimer
        interval: 100
        repeat: false
        onTriggered: {
            persistentStatesFileView.reload()
        }
    }
    Timer {
        id: fileWriteTimer
        interval: 100
        repeat: false
        onTriggered: {
            persistentStatesFileView.writeAdapter()
        }
    }
    FileView {
        id: persistentStatesFileView
        path: root.filePath
        watchChanges: true
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: fileWriteTimer.restart()
        onLoaded: root.ready = true
        onLoadFailed: error => {
            console.warn("Failed to load persistent states file:", error);
            if (error == FileViewError.FileNotFound) {
                fileWriteTimer.restart();
            }
        }
        adapter: JsonAdapter {
            id: persistentStatesJsonAdapter
            property string hyprlandInstanceSignature: ""
            property JsonObject idle: JsonObject {
                property bool inhibit: false
            }
            property JsonObject notifications: JsonObject {
                property bool silent: false // Do not disturb: kept over a shell restart, not a reboot
            }
            property JsonObject clock: JsonObject {
                property string page: "today" // Its drawer's, as it was left: for Settings → Bar → Clock opens on, Last used
            }
            property JsonObject emoji: JsonObject {
                property list<string> recent: [] // The last copied first
            }
            property JsonObject recorder: JsonObject {
                property var areas: ({}) // Monitor name → [x, y, width, height], the area recorded last there
            }
            property JsonObject gameOverlay: JsonObject {
                property list<string> hidden: [] // Its panels that are put away: performance, sound, captures, messages, achievements
                property var pins: ({}) // Game → what stays on it while you play: { look, place, items, seeThrough, size }
                property var lastPin: ({}) // What the next game's starts as
            }
            property JsonObject sound: JsonObject {
                property bool equalizerOpen: false // The control centre's EQ graph, unfolded
                // Easy Effects' settings, put back when it starts afresh (it doesn't keep them over a reboot)
                property string outputPreset: ""
                property int suppression: 2
                property bool gate: true
                property real gateThreshold: -45
                property bool leveller: false
            }
        }
    }
}
