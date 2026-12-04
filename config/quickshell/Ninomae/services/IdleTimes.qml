pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * When the machine locks, turns the screen off and sleeps while idle: the timeouts in your hypridle.conf (your own
 * copy, not in git), read and written in place. hypridle reads its file only when it starts, so a change restarts it
 * (through Hyprland, so it gets the session's environment). Settings → Lock & power.
 *   lock, screenOff, sleep: seconds (0: no such listener in the file)
 *   set("lock", 600)
 */
Singleton {
    id: root
    readonly property string path: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/hypr/hypridle.conf`
    property int lock: 0
    property int screenOff: 0
    property int sleep: 0
    readonly property bool loaded: lock > 0 || screenOff > 0 || sleep > 0

    // Which listener is which, by what it runs when the time's up
    function kindOf(block) {
        if (/lock-session|lock\s+activate/.test(block)) return "lock";
        if (/dpms/.test(block)) return "screenOff";
        if (/suspend/.test(block)) return "sleep";
        return "";
    }
    function parse(text) {
        const found = { lock: 0, screenOff: 0, sleep: 0 };
        const re = /listener\s*\{([^}]*)\}/g;
        let m;
        while ((m = re.exec(text)) !== null) {
            const kind = kindOf(m[1].replace(/#.*$/gm, ""));
            const t = m[1].match(/^\s*timeout\s*=\s*(\d+)/m);
            if (kind && t) found[kind] = Number(t[1]);
        }
        lock = found.lock;
        screenOff = found.screenOff;
        sleep = found.sleep;
    }
    function set(kind, seconds) {
        const text = file.text();
        const re = /listener\s*\{([^}]*)\}/g;
        const next = text.replace(re, (whole, body) => kindOf(body.replace(/#.*$/gm, "")) !== kind ? whole
            : whole.replace(/^(\s*timeout\s*=\s*)\d+.*$/m, `$1${seconds} # ${seconds % 60 ? seconds + "s" : seconds / 60 + "mins"}`));
        if (next === text) return;
        file.setText(next);
        parse(next);
        restartTimer.restart();
    }

    FileView {
        id: file
        path: root.path
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parse(text())
    }
    Timer { // Once the file's written: hypridle only reads it at start
        id: restartTimer
        interval: 300
        onTriggered: Quickshell.execDetached(["bash", "-c", `pkill -x hypridle; sleep 0.3; hyprctl dispatch 'hl.dsp.exec_cmd("hypridle")'`])
    }
}
