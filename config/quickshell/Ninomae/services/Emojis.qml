pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
/**
 * Emojis.
 */
Singleton {
    id: root
    property string emojiScriptPath: `${Directories.config}/hypr/hyprland/scripts/fuzzel-emoji.sh`
	property string lineBeforeData: "### DATA ###"
    property list<var> list
    readonly property var preparedEntries: list.map(a => ({
        name: Fuzzy.prepare(`${a}`),
        entry: a
    }))
    function fuzzyQuery(search: string): var {
        return Fuzzy.go(search, preparedEntries, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }
    // Emojis with a word starting with each typed word, those whose name has it first; scattered-letter matches
    // only when nothing does
    function search(text: string): var {
        const typed = text.toLowerCase().split(/\s+/).filter(w => w !== "");
        const hasAll = words => typed.every(t => words.some(w => w.startsWith(t)));
        const byName = [], byKeyword = [];
        for (const line of root.list) {
            const [name, keywords = ""] = line.replace(/^\S+\s+/, "").toLowerCase().split(" · ");
            if (hasAll(name.split(" "))) byName.push(line);
            else if (hasAll(`${name} ${keywords}`.split(" "))) byKeyword.push(line);
        }
        const found = byName.concat(byKeyword);
        return found.length > 0 ? found : fuzzyQuery(text);
    }
    // The ones copied lately, newest first, as their lines
    readonly property int recentKept: 9
    readonly property var lineOf: { // Each emoji's line
        const map = {};
        for (const line of root.list) map[line.split(" ")[0]] = line;
        return map;
    }
    readonly property var recent: Persistent.states.emoji.recent.map(e => root.lineOf[e]).filter(Boolean)
    function remember(emoji: string): void {
        Persistent.states.emoji.recent = [emoji, ...Persistent.states.emoji.recent.filter(e => e !== emoji)].slice(0, root.recentKept);
    }
    function load() {
        emojiFileView.reload()
    }
    function updateEmojis(fileContent) {
        const lines = fileContent.split("\n")
        const dataIndex = lines.indexOf(root.lineBeforeData)
        if (dataIndex === -1) {
            console.warn("No data section found in emoji script file.")
            return
        }
        const emojis = lines.slice(dataIndex + 1).filter(line => line.trim() !== "")
        root.list = emojis.map(line => line.trim())
    }
    FileView {
        id: emojiFileView
        path: Qt.resolvedUrl(root.emojiScriptPath)
        onLoadedChanged: {
            const fileContent = emojiFileView.text()
            root.updateEmojis(fileContent)
        }
    }
}
