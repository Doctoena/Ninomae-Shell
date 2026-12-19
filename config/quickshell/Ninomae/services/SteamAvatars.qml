pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Steam friends' avatars by name, for Steam notifications that come with only Steam's icon (the friend-activity
 * plugin's avatar fetch fails): request(name) looks the friend up in Steam's friends list and caches their picture
 * (scripts/game-launcher/steam_friend_avatar.py). `paths[name]` is then a file:// path, or "" for no such friend.
 * One lookup at a time; each name once per run.
 */
Singleton {
    id: root
    property var paths: ({})
    property var queue: []
    function request(name: string): void {
        if (!name || name in root.paths || root.queue.includes(name)) return;
        root.queue = root.queue.concat([name]);
        root.next();
    }
    function next(): void {
        if (lookup.running || root.queue.length === 0) return;
        lookup.name = root.queue[0];
        lookup.running = true;
    }
    Process {
        id: lookup
        property string name
        property string found
        command: ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/steam_friend_avatar.py"), name]
        stdout: StdioCollector { onStreamFinished: lookup.found = text.trim() }
        onExited: {
            const known = Object.assign({}, root.paths);
            known[lookup.name] = lookup.found ? `file://${lookup.found}` : "";
            root.paths = known;
            lookup.found = "";
            root.queue = root.queue.slice(1);
            Qt.callLater(root.next);
        }
    }
}
