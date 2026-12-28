import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io

// Joining a network that hides its name, one thing at a time: its name, looked for before anything changes, so a
// mistyped one leaves you on the network you're on. Found, the same field asks for its password (an open one joins at
// once). What goes wrong turns the card red and says so, as the password prompt
PageCard {
    id: root
    property string found: "" // Its name, once it answered: the password's turn
    property bool passwordTurn: false
    property string problem: "" // notfound, company, password or failed (wifi.py)
    readonly property bool busy: proc.running
    wrong: problem !== ""
    symbol: found !== "" ? "wifi" : "wifi_find"
    badge: passwordTurn ? "lock" : ""
    about: found === "" ? Translation.tr("Wi-Fi") : wrong ? found : Translation.tr("Hidden network")
    title: problem === "notfound" ? Translation.tr("Nothing by that name")
        : problem === "company" ? Translation.tr("It has its own sign-in")
        : problem === "password" ? Translation.tr("Wrong password")
        : problem === "failed" ? Translation.tr("Couldn't join it")
        : found !== "" ? found : Translation.tr("Join a hidden network")
    line: problem === "notfound" ? Translation.tr("Check the spelling, or move closer")
        : problem === "company" ? Translation.tr("Add it in Network settings instead")
        : problem === "password" ? (CapsLock.capsLockActive ? Translation.tr("That didn't match, and Caps Lock is on") : Translation.tr("That didn't match"))
        : problem === "failed" ? Translation.tr("It answered, but the connection didn't work")
        : busy ? (found === "" ? Translation.tr("Looking for it") : Translation.tr("Joining"))
        : passwordTurn ? Translation.tr("It needs a password") : Translation.tr("Type its name exactly")

    function submit() {
        if (field.ready && !busy) run(passwordTurn ? "join" : "find", passwordTurn ? found : input.text, passwordTurn ? input.text : "");
    }
    function run(step, name, password) {
        problem = "";
        proc.step = step;
        proc.name = name;
        proc.password = password;
        proc.stdinEnabled = true;
        proc.running = true;
    }
    function answered(answer) {
        if (proc.step === "find" && (answer === "open" || answer === "locked")) {
            found = proc.name;
            passwordTurn = answer === "locked";
            if (passwordTurn) input.text = "";
            else run("join", found, "");
        } else if (answer === "ok") {
            close();
        } else {
            problem = answer || "failed";
            if (!passwordTurn) found = ""; // An open one that didn't work: back to its name
            else if (problem === "password") input.text = "";
            shake();
        }
    }
    Process { // Closing the card stops it, and it tidies up after itself
        id: proc
        property string step
        property string name
        property string password
        property string answer
        command: ["python3", "-I", Quickshell.shellPath("scripts/network/wifi.py"), step, name]
        onStarted: {
            write(`${password}\n`);
            password = "";
            stdinEnabled = false;
        }
        stdout: StdioCollector { onStreamFinished: proc.answer = text.trim() }
        onExited: Qt.callLater(() => { // Not still running, so the next step can start
            const answer = proc.answer;
            proc.answer = "";
            root.answered(answer);
        })
    }

    PromptField {
        id: field
        card: root
        symbol: root.passwordTurn ? "key" : "wifi"
        secret: root.passwordTurn
        action: root.passwordTurn || root.found !== "" ? Translation.tr("Join") : Translation.tr("Find")
        ready: input.text.length >= (root.passwordTurn ? 5 : 1)
        busy: root.busy
        onGo: root.submit()
        StyledTextInput {
            id: input
            anchors { left: parent.left; right: parent.right }
            height: 32
            y: (parent.height - height) / 2
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            focus: true
            readOnly: root.busy
            opacity: root.busy ? 0.45 : 1
            Behavior on opacity { NumberAnimation { duration: 150 } }
            echoMode: root.passwordTurn && !field.shown ? TextInput.Password : TextInput.Normal
            passwordCharacter: "●"
            inputMethodHints: root.passwordTurn ? Qt.ImhSensitiveData : Qt.ImhNoAutoUppercase
            color: Appearance.colors.colOnLayer3
            onTextEdited: root.problem = ""
            onAccepted: root.submit()
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text === ""
                text: !root.passwordTurn ? Translation.tr("Network name") : root.wrong ? Translation.tr("Try again") : Translation.tr("Password")
                color: root.wrong ? root.wrongInk : Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.small
            }
        }
    }
}
