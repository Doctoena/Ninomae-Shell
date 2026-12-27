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
    // Emojis with a word starting with each typed word, those whose name has it first
    function matches(typed: var): var {
        const hasAll = words => typed.every(t => words.some(w => w.startsWith(t)));
        const byName = [], byKeyword = [];
        for (const line of root.list) {
            const [name, keywords = ""] = line.replace(/^\S+\s+/, "").toLowerCase().split(" · ");
            if (hasAll(name.split(" "))) byName.push(line);
            else if (hasAll(`${name} ${keywords}`.split(" "))) byKeyword.push(line);
        }
        return byName.concat(byKeyword);
    }
    // None: each word no name has, as the nearest one a name does have ("hert": heart)
    function search(text: string): var {
        const typed = text.toLowerCase().split(/\s+/).filter(w => w !== "");
        const found = root.matches(typed);
        if (found.length > 0) return found;
        const meant = typed.map(root.nearestWord);
        return meant.some((w, i) => w !== typed[i]) ? root.matches(meant) : [];
    }
    readonly property var nameWords: { // How many names have each
        const counts = {};
        for (const line of root.list)
            for (const w of line.replace(/^\S+\s+/, "").toLowerCase().split(" · ")[0].split(/[\s:,()-]+/)) if (w.length > 2) counts[w] = (counts[w] ?? 0) + 1;
        return counts;
    }
    // One typo away, two from 8 letters on, the commonest of the nearest. Under 4 letters nearly everything is
    function nearestWord(word: string): string {
        const words = Object.keys(root.nameWords);
        if (word.length < 4 || words.some(w => w.startsWith(word))) return word;
        let best = word, least = word.length < 8 ? 1 : 2;
        for (const w of words) {
            if (Math.abs(w.length - word.length) > least) continue;
            const typos = StringUtils.typos(word, w);
            if (typos < least || (typos === least && (best === word || root.nameWords[w] > root.nameWords[best]))) { best = w; least = typos; }
        }
        return best;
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
