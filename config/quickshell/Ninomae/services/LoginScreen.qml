pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * The login screen (SDDM, themes/sddm): a twin of the lock screen. Says whether its theme is set up and current, and
 * keeps it following the lock screen: when the password shapes, the blur or the clock format change, it runs
 * themes/sddm/sync-theme.sh (no password: install-theme.sh lets you write its settings). Settings → Lock & power.
 *   state: "checking", "none" (no SDDM here), "missing" (not set up), "old" (set up from an older copy), "ok"
 */
Singleton {
    id: root
    property string state: "checking"
    // Where the repo keeps it (as matugen's config and About do): the shell's own path can be the ~/.config symlink
    readonly property string themeDir: `${Directories.dotfiles}/themes/sddm`
    readonly property string installedDir: "/usr/share/sddm/themes/Ninomae"

    function load() {} // Settings starts it (settings.qml): a clock format changed on the Bar page syncs too
    function check() { checkProc.running = true; }
    // Installing needs your password: a terminal runs it. The state's checked again every few seconds till it's in step
    // (a single-instance terminal, kitty -1, hands the window over and exits at once, so its exit says nothing)
    function setUp() {
        recheck.tries = 0;
        recheck.start();
        const terminal = (Config.options.apps?.terminal ?? "kitty -1").split(" ");
        setUpProc.command = [...terminal, "-e", "bash", "-c",
            `sudo "$1/install-theme.sh"; echo; read -rp "Press Enter to close"`, "install-login-screen", root.themeDir];
        setUpProc.running = true;
    }

    Process {
        id: checkProc
        // The repo's Main.qml against the installed one, its shapes, and its settings being yours to write
        command: ["bash", "-c", `t="$2"; r="$1/Ninomae"
            [ -d /usr/share/sddm ] || { echo none; exit; }
            [ -f "$t/.managed-by-dotfiles" ] || { echo missing; exit; }
            cmp -s "$r/Main.qml" "$t/Main.qml" && [ -d "$t/shapes" ] && [ -w "$t/theme.conf" ] && echo ok || echo old`,
            "login-screen-state", root.themeDir, root.installedDir]
        stdout: StdioCollector { onStreamFinished: root.state = text.trim() || "missing" }
    }
    Process {
        id: setUpProc
    }
    Timer {
        id: recheck
        property int tries: 0
        interval: 3000
        repeat: true
        onTriggered: {
            if (root.state === "ok" || ++tries > 60) { stop(); return; } // Three minutes at most
            root.check();
        }
    }
    Process {
        id: syncProc
        command: ["bash", `${root.themeDir}/sync-theme.sh`]
    }

    // What the login screen copies from the lock screen: a change re-syncs it (not at startup: it's already in step)
    readonly property var followed: Config.ready ? [Config.options.lock.materialShapeChars, Config.options.lock.blur.enable,
        Config.options.lock.blur.radius, Config.options.time.format, Config.options.bar.wideMiddle] : []
    property bool primed: false
    onFollowedChanged: if (primed) syncTimer.restart()
    Timer { // After a moment, so a slider's drag syncs once
        id: syncTimer
        interval: 800
        onTriggered: syncProc.running = true
    }
    Component.onCompleted: {
        check();
        if (Config.ready) Qt.callLater(() => root.primed = true);
    }
    Connections {
        target: Config
        function onReadyChanged() { Qt.callLater(() => root.primed = true); }
    }
}
