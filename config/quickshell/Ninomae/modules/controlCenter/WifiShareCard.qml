import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.services.network
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// The Wi-Fi in use as a QR code to join it from, and its password under it, hidden until you press the eye. Always black
// on white: some cameras don't read a light code on dark
PageCard {
    id: root
    required property WifiAccessPoint wifiNetwork
    property var code: null // What wifi.py share printed
    readonly property string error: code?.error ?? ""
    readonly property string password: code?.password ?? ""
    property bool copied: false
    wrong: error !== ""
    symbol: "wifi"
    about: Translation.tr("Wi-Fi")
    title: wifiNetwork?.ssid ?? ""
    line: error === "" ? Translation.tr("Scan with a phone's camera to join")
        : error === "company" ? Translation.tr("Everyone has a login of their own, so there's no code for it")
        : error === "password" ? Translation.tr("Its password isn't saved on this computer")
        : error === "library" ? Translation.tr("The code needs qrencode-libs. Running ninomae update installs it")
        : error === "none" ? Translation.tr("You're not on Wi-Fi any more")
        : Translation.tr("The code couldn't be made")
    Process {
        running: true
        command: ["python3", "-I", Quickshell.shellPath("scripts/network/wifi.py"), "share"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.code = JSON.parse(text); } catch (e) { root.code = { error: "failed" }; }
            }
        }
    }

    Rectangle { // The code, on white
        visible: root.error === ""
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: Math.max(160, Math.min(252, root.height - 230)) // Smaller in a low window
        implicitHeight: implicitWidth
        radius: 14
        color: "white"
        Canvas {
            id: canvas
            readonly property var rows: root.code?.rows ?? []
            anchors.centerIn: parent
            // Whole pixels to a square, so no fine lines show between them
            readonly property real dot: rows.length ? Math.max(1, Math.floor((parent.width - 32) * Screen.devicePixelRatio / rows.length)) / Screen.devicePixelRatio : 0
            width: dot * rows.length
            height: width
            onRowsChanged: requestPaint()
            onDotChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = "black";
                rows.forEach((row, y) => {
                    const runs = /1+/g; // (QML's strings have no matchAll)
                    for (let run = runs.exec(row); run; run = runs.exec(row)) ctx.fillRect(run.index * dot, y * dot, run[0].length * dot, dot);
                });
            }
        }
        Rectangle { // The mark: what the code is for
            visible: canvas.rows.length > 0
            anchors.centerIn: parent
            width: Math.round(canvas.width * 0.23)
            height: width
            radius: width / 2
            color: "white"
            Rectangle {
                anchors { fill: parent; margins: 4 }
                radius: width / 2
                color: "black"
                MaterialSymbol { anchors.centerIn: parent; text: "wifi"; iconSize: Math.round(parent.width * 0.56); fill: 1; color: "white" }
            }
        }
    }
    PromptField {
        id: field
        visible: root.password !== ""
        card: root
        symbol: "key"
        secret: true
        action: root.copied ? Translation.tr("Copied") : Translation.tr("Copy")
        actionSymbol: root.copied ? "check" : "content_copy"
        onGo: {
            copyProc.stdinEnabled = true;
            copyProc.running = true;
            root.copied = true;
            copiedTimer.restart();
        }
        StyledText {
            width: parent.width
            y: (parent.height - height) / 2
            text: field.shown ? root.password : "●".repeat(12) // Not how long it is
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer3
        }
    }
    Process { // Marked secret, so the clipboard history leaves it out
        id: copyProc
        command: ["wl-copy", "--sensitive"]
        onStarted: {
            write(root.password);
            stdinEnabled = false;
        }
    }
    Timer { id: copiedTimer; interval: 2000; onTriggered: root.copied = false }
}
