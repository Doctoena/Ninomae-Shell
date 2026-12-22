pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import qs.modules.common
Singleton {
    id: root
    readonly property bool active: polkitAgent.isActive || asked.token !== ""
    readonly property var flow: polkitAgent.isActive ? polkitAgent.flow : asked.token !== "" ? asked : null
    property bool interactionAvailable: false
    property bool failed: false // The last attempt was wrong (cleared when typing starts again)
    function cancel() {
        if (polkitAgent.isActive) root.flow.cancelAuthenticationRequest();
        else asked.answer("x");
    }
    function submit(string) {
        root.interactionAvailable = false
        if (polkitAgent.isActive) root.flow.submit(string);
        else asked.answer(`=${string}`);
    }
    Connections {
        target: polkitAgent.flow
        function onAuthenticationFailed() {
            root.failed = true;
            root.interactionAvailable = true;
        }
    }
    PolkitAgent {
        id: polkitAgent
        onIsActiveChanged: if (!isActive && asked.token !== "" && !asked.answered) { // Ours was waiting under it
            root.failed = false;
            root.interactionAvailable = true;
        }
        onAuthenticationRequestStarted: {
            root.failed = false;
            root.interactionAvailable = true;
        }
    }

    // sudo asking, for an update started from Settings (setup/askpass.sh), or rbw for the vault
    // (scripts/vault/pinentry.py): the same prompt, its answer written to the pipe the script waits on ("=" and the
    // password, or "x" for cancelled). It asks again after a wrong one
    QtObject {
        id: asked
        property string token: "" // The end of the pipe's folder name, "" when nothing is asked
        property bool answered: false
        property string message: ""
        property string from: "" // Who asks: "bitwarden", "update" or "" (the prompt shows its name and icon)
        property string detail: "" // A line under the message (the vault's server)
        readonly property string actionId: ""
        property string inputPrompt: "" // The field's placeholder ("" for Password)
        readonly property string supplementaryMessage: ""
        readonly property bool supplementaryIsError: false
        readonly property bool responseVisible: false
        readonly property var selectedIdentity: null
        function answer(text) {
            if (asked.token === "" || reply.running) return;
            asked.answered = true;
            reply.text = text;
            reply.command = ["bash", "-c", '[[ -p $1 ]] && exec cat >"$1"', "answer", `${Directories.runtime}/ninomae-askpass.${asked.token}/answer`];
            reply.stdinEnabled = true;
            reply.running = true;
            if (text === "x") asked.close();
            else closeTimer.restart();
        }
        function close() {
            closeTimer.stop();
            asked.token = "";
            asked.answered = false;
        }
    }
    Timer { id: closeTimer; interval: 6000; onTriggered: asked.close() } // It was right, and nothing said so
    Process {
        id: reply
        property string text: ""
        onRunningChanged: if (running) { write(`${text}\n`); text = ""; stdinEnabled = false; }
    }
    IpcHandler {
        target: "password"
        function ask(token: string, message: string): void {
            askFrom(token, "", message, "", "");
        }
        // With who asks, a line under the message and the field's placeholder
        function askFrom(token: string, from: string, message: string, detail: string, prompt: string): void {
            if (token === asked.token || !/^[A-Za-z0-9]+$/.test(token)) return; // Asked again while you type
            const again = asked.answered;
            closeTimer.stop();
            asked.message = message;
            asked.from = from;
            asked.detail = detail;
            asked.inputPrompt = prompt;
            asked.token = token;
            asked.answered = false;
            root.failed = again;
            root.interactionAvailable = true;
        }
        function done(): void { asked.close(); }
    }
}
