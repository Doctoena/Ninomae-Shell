pragma Singleton
pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
Singleton {
    id: root
    property string cliphistBinary: "cliphist"
    property real pasteDelay: 0.05
    property string pressPasteCommand: "wtype -M ctrl v -m ctrl" // wtype: no daemon needed (ydotool needed ydotoold, which was never running)
    property list<string> entries: []
    // When each was copied, by its number (seconds). Noted by cliphist_store.sh, so the ones from before it did have none
    property var times: ({})
    readonly property string timesPath: `${Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"}/cliphist/times`
    function ago(entry): string {
        const at = root.times[entry.split("\t")[0]];
        if (!at) return "";
        const minutes = Math.max(0, Math.floor((Date.now() / 1000 - at) / 60));
        if (minutes < 1) return Translation.tr("just now");
        if (minutes < 60) return Translation.tr("%1 min ago").arg(minutes);
        if (minutes < 24 * 60) return Translation.tr("%1 h ago").arg(Math.floor(minutes / 60));
        const days = Math.floor(minutes / (24 * 60));
        return days === 1 ? Translation.tr("yesterday") : Translation.tr("%1 days ago").arg(days);
    }
    // The copies (or `from`, pins) with every word typed, newest first: the ones with them all together before the others
    function find(search: string, from = entries): var {
        const typed = search.trim().toLowerCase();
        if (typed === "") return from;
        const words = typed.split(/\s+/), together = [], apart = [];
        for (const entry of from) {
            const text = entry.slice(entry.indexOf("\t") + 1).toLowerCase();
            if (text.includes(typed)) together.push(entry);
            else if (words.every(w => text.includes(w))) apart.push(entry);
        }
        return together.concat(apart);
    }
    function entryIsImage(entry) {
        return !!(/^\d+\t\[\[.*binary data.*\d+x\d+.*\]\]$/.test(entry))
    }
    // ---- Pins: copies kept apart from the history, which clearing it or its limit doesn't touch ----
    // Each is a file of what was copied, named by when it was pinned, and a line in pins.json. As an entry it's
    // cliphist's own line with that in place of its number, so the search shows it the same way. Newest first
    readonly property string pinsPath: `${FileUtils.trimFileProtocol(Directories.state)}/user/clipboard_pins`
    readonly property list<string> pins: (Array.isArray(pinStore.value) ? pinStore.value : []).map(p => `${p.id}\t${p.preview}`)
    function pinId(entry): string { return entry.split("\t")[0]; }
    function pinFile(entry): string { return `${root.pinsPath}/${root.pinId(entry)}`; }
    JsonStore {
        id: pinStore
        filePath: `${root.pinsPath}/pins.json`
        defaultValue: []
    }
    function pin(entry) {
        if (pinProc.running) return;
        pinProc.pinned = { id: String(Date.now()), preview: entry.slice(entry.indexOf("\t") + 1) };
        // Only leaves the history once it's safely in its file
        pinProc.command = ["bash", "-c", `umask 077; bin="$0" e="$1" f="$2"; mkdir -p "\${f%/*}"; chmod 700 "\${f%/*}"
            ${root.decodeCommand()} >"$f" && [ -s "$f" ] || { rm -f "$f"; exit 1; }
            printf '%s\\n' "$e" | "$bin" delete; exit 0`, root.cliphistBinary, entry, `${root.pinsPath}/${pinProc.pinned.id}`];
        pinProc.running = true;
    }
    function unpin(entry) { // Back to the history, as its newest
        if (pinProc.running) return;
        pinProc.pinned = null;
        pinProc.unpinned = root.pinId(entry);
        // Its lock, and the time noted, as cliphist_store.sh does. The file only goes once it's back
        pinProc.command = ["bash", "-c", `exec 9>"\${XDG_RUNTIME_DIR:-/tmp}/cliphist.lock"; flock 9
            "$0" -max-items "$2" store <"$1" || exit 1
            id="$("$0" list | head -n 1 | cut -f1)"; [ -n "$id" ] && printf '%s\\t%s\\n' "$id" "$(date +%s)" >>"$3"
            rm -f -- "$1"`, root.cliphistBinary, root.pinFile(entry), String(Config.options.search.clipboard.keep), root.timesPath];
        pinProc.running = true;
    }
    function copyPin(entry) {
        Quickshell.execDetached(["bash", "-c", `wl-copy <"$0"`, root.pinFile(entry)]);
    }
    Process {
        id: pinProc
        property var pinned: null // Being pinned, else `unpinned` is going back
        property string unpinned: ""
        onExited: exitCode => {
            if (exitCode !== 0) {
                console.warn("[Cliphist] Couldn't", pinned ? "pin it" : "unpin it");
                return;
            }
            pinStore.commit(pinned ? [pinned].concat(pinStore.value) : pinStore.value.filter(p => p.id !== unpinned));
            root.refresh();
        }
    }
    function refresh() {
        readProc.buffer = []
        readProc.running = true
        timesProc.running = true
    }
    // Entries reach the scripts as arguments ("$1"…), never as script text: printf '%s' keeps a '%' in
    // copied text from being read as a format, and quotes in it can't break out of the command
    // Shell snippet that decodes the entry in variable $e with the binary in $bin
    function decodeCommand(): string {
        return root.cliphistBinary.includes("cliphist")
            ? `printf '%s' "$e" | "$bin" decode` // Classic cliphist decodes the whole line
            : `"$bin" decode "\${e%%$'\\t'*}"`; // Stash decodes by entry number (before the tab)
    }
    function copy(entry) {
        Quickshell.execDetached(["bash", "-c", `bin="$0" e="$1"; ${root.decodeCommand()} | wl-copy`, root.cliphistBinary, entry]);
    }
    function paste(entry) {
        Quickshell.execDetached(["bash", "-c", `bin="$0" e="$1"; ${root.decodeCommand()} | wl-copy && sleep "$2" && ${root.pressPasteCommand}`,
            root.cliphistBinary, entry, String(root.pasteDelay)]);
    }
    function superpaste(count, isImage = false) {
        // Oldest first, so they end up pasted in their original order
        const targetEntries = entries.filter(entry => !isImage || entryIsImage(entry)).slice(0, count).reverse();
        const script = `bin="$0" delay="$1"; shift
            for e in "$@"; do ${root.decodeCommand()} | wl-copy && sleep "$delay" && ${root.pressPasteCommand} && sleep "$delay" || exit 1; done`;
        Quickshell.execDetached(["bash", "-c", script, root.cliphistBinary, String(root.pasteDelay), ...targetEntries]);
    }
    Process {
        id: deleteProc
        property string entry: ""
        command: ["bash", "-c", `printf '%s\\n' "$1" | "$0" delete`, root.cliphistBinary, deleteProc.entry]
        function deleteEntry(entry) {
            deleteProc.entry = entry;
            deleteProc.running = true;
        }
        onExited: (exitCode, exitStatus) => {
            root.refresh();
        }
    }
    function deleteEntry(entry) {
        deleteProc.deleteEntry(entry);
    }
    Process {
        id: wipeProc
        // Its lock: not in the middle of a copy being stored. The pictures decoded for the search go too
        command: ["bash", "-c", `exec 9>"\${XDG_RUNTIME_DIR:-/tmp}/cliphist.lock"; flock 9; "$0" wipe && rm -f "$1"/* "$2"`, root.cliphistBinary, Directories.cliphistDecode, root.timesPath]
        onExited: (exitCode, exitStatus) => {
            root.refresh();
        }
    }
    function wipe() {
        wipeProc.running = true;
    }
    // History is only read when it's about to be shown (the launcher opening), not on every copy:
    // copying used to refresh twice (clipboard change + the IPC call from the wl-paste watcher)
    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() {
            if (GlobalStates.overviewOpen) root.refresh()
        }
    }
    Process {
        id: timesProc
        command: ["cat", "--", root.timesPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {};
                for (const line of text.split("\n")) {
                    const [id, at] = line.split("\t");
                    if (at) found[id] = Number(at);
                }
                root.times = found;
            }
        }
    }
    Process {
        id: readProc
        property list<string> buffer: []
        command: [root.cliphistBinary, "list"]
        stdout: SplitParser {
            onRead: (line) => {
                readProc.buffer.push(line)
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root.entries = readProc.buffer
            } else {
                console.error("[Cliphist] Failed to refresh with code", exitCode, "and status", exitStatus)
            }
        }
    }
    IpcHandler {
        target: "cliphistService"
        function update(): void {
            root.refresh()
        }
    }
}
