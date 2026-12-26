import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/** A copy of everything you've set, saved to one file or put back from one (Settings → Advanced, scripts/settings/backup.py). */
SettingRow {
    id: root
    property var last: ({}) // { path, time } of the last one saved
    property string chosen: "" // The copy to put back, once you've said so
    property string problem: ""
    property bool saved: false // Just now
    readonly property var script: ["python3", "-I", Quickshell.shellPath("scripts/settings/backup.py")]
    text: Translation.tr("Backup")
    tooltip: Translation.tr("Your settings, shortcuts, window rules and default apps. API keys and Immich's address stay in this computer's keyring, so on a new PC you enter those again")
    descriptionColor: problem !== "" ? Appearance.colors.colError : undefined
    description: problem !== "" ? problem
        : chosen !== "" ? Translation.tr("Put back “%1”? What you have now is saved first, then the shell restarts").arg(chosen.split("/").pop())
        : last.path ? Translation.tr("Last saved %1, in %2").arg(new Date(last.time * 1000).toLocaleDateString(Qt.locale(), "d MMMM yyyy")).arg(last.path.split("/").slice(-2)[0])
        : Translation.tr("Everything you've set, in one file. For a new PC, or to go back")

    Process {
        running: true
        command: [...root.script, "last"]
        stdout: StdioCollector { onStreamFinished: { try { root.last = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: saver
        command: [...root.script, "save"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.last = JSON.parse(text);
                    root.saved = true;
                    savedTimer.restart();
                } catch (e) { root.problem = Translation.tr("It couldn't be saved"); }
            }
        }
    }
    Timer { id: savedTimer; interval: 2000; onTriggered: root.saved = false }
    Process {
        id: picker
        command: ["bash", "-c", 'zenity --file-selection --title="Open File · Ninomae settings" --filename="${1:-$(xdg-user-dir DOCUMENTS)/}" --file-filter="Ninomae settings | *.tar.gz"', "pick", root.last.path ?? ""]
        stdout: StdioCollector { onStreamFinished: root.chosen = text.trim() }
    }
    Process { // Ends with the shell, and this window with it, starting again
        id: restorer
        command: [...root.script, "restore", root.chosen]
        stderr: StdioCollector { id: restoreErrors }
        onExited: code => {
            if (code === 0) return;
            root.problem = restoreErrors.text.trim().split("\n").pop();
            root.chosen = "";
        }
    }
    RippleButtonWithIcon {
        visible: root.chosen === ""
        materialIcon: root.saved ? "check" : "download"
        mainText: root.saved ? Translation.tr("Saved") : Translation.tr("Save a copy")
        onClicked: {
            root.problem = "";
            saver.running = true;
        }
    }
    RippleButtonWithIcon {
        visible: root.chosen === ""
        materialIcon: "upload"
        mainText: Translation.tr("Bring one back")
        onClicked: {
            root.problem = "";
            picker.running = true;
        }
    }
    RippleButtonWithIcon {
        visible: root.chosen !== ""
        enabled: !restorer.running
        materialIcon: "check"
        mainText: Translation.tr("Put it back")
        onClicked: restorer.running = true
    }
    RippleButtonWithIcon {
        visible: root.chosen !== "" && !restorer.running
        materialIcon: "close"
        mainText: Translation.tr("Cancel")
        onClicked: root.chosen = ""
    }
}
