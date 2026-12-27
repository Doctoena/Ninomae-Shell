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
    property var list: [] // Not list<var>: QML copies all of one again for each emoji read from it
    // Each one's words, a space before every one, so " fa" finds one starting with "fa": its name's, and its keywords' too
    readonly property var index: list.map(line => {
        const [name, keywords = ""] = line.slice(line.indexOf(" ") + 1).toLowerCase().split(" · ");
        return { line: line, name: ` ${name}`, words: ` ${name} ${keywords}` };
    })
    // Emojis with a word starting with each typed word, those whose name has it first
    function matches(typed: var): var {
        const starts = typed.map(t => " " + t), byName = [], byKeyword = [];
        for (const e of root.index) {
            if (starts.every(t => e.name.includes(t))) byName.push(e.line);
            else if (starts.every(t => e.words.includes(t))) byKeyword.push(e.line);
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
        for (const e of root.index)
            for (const w of e.name.split(/[\s:,()-]+/)) if (w.length > 2) counts[w] = (counts[w] ?? 0) + 1;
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
