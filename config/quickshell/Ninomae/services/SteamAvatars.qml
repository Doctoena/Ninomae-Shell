pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Steam friends' avatars by name, for Steam notifications that come with only Steam's icon (when the friend-activity
 * plugin couldn't fetch one): request(name, game) looks the friend up in Steam's friends list and caches their
 * picture (scripts/game-launcher/steam_friend_avatar.py). A nickname you gave them isn't in that list: then the
 * game they're playing (its box art, from the launcher's cache). `paths[key(name, game)]` is then a file:// path,
 * or "" for neither. One lookup at a time, each once per run.
 */
Singleton {
    id: root
    property var paths: ({})
    property var queue: []
    function key(name: string, game: string): string {
        return game ? `${name}\n${game}` : name;
    }
    function request(name: string, game: string): void {
        const k = root.key(name, game);
        if (!name || k in root.paths || root.queue.some(q => q.key === k)) return;
        root.queue = root.queue.concat([{ key: k, name: name, game: game }]);
        root.next();
    }
    function next(): void {
        if (lookup.running || root.queue.length === 0) return;
        lookup.ask = root.queue[0];
        lookup.running = true;
    }
    Process {
        id: lookup
        property var ask: ({ key: "", name: "", game: "" })
        property string found
        command: ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/steam_friend_avatar.py"), ask.name, ask.game]
        stdout: StdioCollector { onStreamFinished: lookup.found = text.trim() }
        onExited: {
            const known = Object.assign({}, root.paths);
            known[lookup.ask.key] = lookup.found ? `file://${lookup.found}` : "";
            root.paths = known;
            lookup.found = "";
            root.queue = root.queue.slice(1);
            Qt.callLater(root.next);
        }
    }
}
