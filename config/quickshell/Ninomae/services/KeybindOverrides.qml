pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.modules.common
import qs.modules.common.functions

/**
 * Your changes to the shortcuts (Settings → Keybinds), kept in ~/.config/ninomae-shell/keybinds.json, which git
 * ignores like config.json. keybinds.lua reads them as Lua: this writes ~/.local/state/quickshell/user/keybinds.lua
 * and reloads Hyprland, only when that file would change. Binds are never added or removed at runtime (through
 * hyprctl eval that crashed Hyprland): a reload builds them all afresh.
 *   changed: { "Category: What it does": "SUPER + K" (new keys) or false (turned off) }
 *   added:   [ { name, command, keys, off, kind, app, typed } ], your own shortcuts that run a command (off: turned
 *            off). kind, app and typed are what you chose in Settings (KeybindTarget)
 *   original: { description: [{ mods, key }] }, the keys a changed one came with, to show and to put back
 *   kept:    { description: "SUPER + K" }, your keys for one that's turned off now
 */
Singleton {
    id: root
    readonly property string jsonPath: `${Directories.shellConfig}/keybinds.json`
    readonly property string luaPath: FileUtils.trimFileProtocol(`${Directories.state}/user/keybinds.lua`)
    property var changed: ({})
    property var added: []
    property var original: ({})
    property var kept: ({})
    property var returning: ({}) // Put back a moment ago, until Hyprland lists them again: as `original`
    readonly property string own: "Custom: " // Your own shortcuts' descriptions start with this
    property bool loaded: false
    function load() {} // Referenced from shell.qml, so the Lua file is made on a machine that only has the JSON

    function isOff(description) {
        return description.startsWith(root.own) ? root.added[root.indexOf(description)]?.off === true : root.changed[description] === false;
    }
    function indexOf(description) { // In `added`
        const name = description.substring(root.own.length);
        return root.added.findIndex(b => (b.name || b.command) === name);
    }
    function comboText(combo) { return [...combo.mods.map(m => m.toUpperCase()), combo.key].join(" + "); }
    function comboOf(text) { // "SUPER + K" → { mods: ["Super"], key: "K" }
        const words = text.split(" + ");
        return { mods: words.slice(0, -1).map(m => m[0] + m.slice(1).toLowerCase()), key: words[words.length - 1] };
    }
    // The keys one that's off goes back to
    function sleeping(description) {
        if (description.startsWith(root.own)) return [root.comboOf(root.added[root.indexOf(description)].keys)];
        return root.kept[description] ? [root.comboOf(root.kept[description])] : root.original[description] ?? [];
    }
    // Several at once, with one reload: { description: "SUPER + K" (new keys), false (off), or null (as it came) }
    function assign(map) {
        const changed = Object.assign({}, root.changed), original = Object.assign({}, root.original);
        const kept = Object.assign({}, root.kept), returning = Object.assign({}, root.returning), added = root.added.slice();
        for (const description of Object.keys(map)) {
            const keys = map[description];
            if (description.startsWith(root.own)) {
                const i = root.indexOf(description);
                if (i >= 0) added[i] = Object.assign({}, added[i], { off: keys === false, keys: keys || added[i].keys });
                continue;
            }
            if (changed[description] === undefined) original[description] = returning[description] ?? HyprlandKeybinds.combosOf(description);
            const came = original[description] ?? [];
            if (keys === false) {
                if (typeof changed[description] === "string") kept[description] = changed[description];
                changed[description] = false;
                continue;
            }
            delete kept[description];
            if (keys === null || (came.length === 1 && root.comboText(came[0]).toLowerCase() === keys.toLowerCase())) {
                if (came.length > 0) returning[description] = came;
                delete changed[description];
                delete original[description];
            } else {
                changed[description] = keys;
            }
        }
        root.original = original;
        root.kept = kept;
        root.returning = returning;
        root.save(changed, added);
    }
    // Your own: at `index`, or a new one (-1). Names tell them apart, so a second of the same gets a number
    function setShortcut(index, shortcut) {
        const wanted = shortcut.name || shortcut.command;
        let name = wanted;
        for (let n = 2; root.added.some((b, i) => i !== index && (b.name || b.command) === name); n++) name = `${wanted} ${n}`;
        const added = root.added.slice();
        added.splice(index < 0 ? added.length : index, index < 0 ? 0 : 1, Object.assign({}, shortcut, { name: name }));
        root.save(root.changed, added);
    }
    function removeShortcut(index) { const a = root.added.slice(); a.splice(index, 1); root.save(root.changed, a); }
    function save(changed, added) {
        root.changed = changed;
        root.added = added;
        jsonFile.setText(JSON.stringify({ changed: changed, added: added, original: root.original, kept: root.kept }, null, 2) + "\n");
        root.writeLua();
    }

    // Recording a shortcut: an empty submap, so keys that already have a bind reach Settings instead of running
    // (keybinds.lua defines it, with Escape to leave)
    function startCapture() { Hyprland.dispatch('hl.dsp.submap("ninomae_capture")'); }
    function stopCapture() { Hyprland.dispatch('hl.dsp.submap("global")'); }

    FileView {
        id: jsonFile
        path: root.jsonPath
        watchChanges: true
        printErrors: false // No file yet is normal: nothing changed
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.changed = (data.changed && typeof data.changed === "object") ? data.changed : {};
                root.added = Array.isArray(data.added) ? data.added : [];
                root.original = data.original ?? {};
                root.kept = data.kept ?? {};
            } catch (e) { console.warn("[KeybindOverrides] keybinds.json unreadable:", e); }
            root.loaded = true;
            root.writeLua();
        }
        onLoadFailed: { root.changed = {}; root.added = []; root.original = {}; root.kept = {}; root.loaded = true; root.writeLua(); } // No file: nothing changed
    }

    function luaString(s) { return '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"'; }
    property bool luaPending: false // Changed again while the last write ran: write once more after it
    function writeLua() {
        if (luaWriter.running) { root.luaPending = true; return; }
        const changedLines = Object.keys(root.changed).map(d => `        [${luaString(d)}] = ${root.changed[d] === false ? "false" : luaString(root.changed[d])},`);
        const addedLines = root.added.filter(b => b.keys && b.command && !b.off)
            .map(b => `        { keys = ${luaString(b.keys)}, command = ${luaString(b.command)}, name = ${luaString(b.name || b.command)} },`);
        const empty = changedLines.length === 0 && addedLines.length === 0;
        // No trailing newline: the compare below reads the file back through $(…), which drops one
        const lua = empty ? "" : ["-- Written by the shell from ~/.config/ninomae-shell/keybinds.json. Change them in Settings → Keybinds",
            "return {", "    changed = {", ...changedLines, "    },", "    added = {", ...addedLines, "    },", "}"].join("\n");
        luaWriter.command = ["bash", "-c", '[ "$(cat -- "$1" 2>/dev/null)" = "$2" ] && exit 0; mkdir -p -- "$(dirname -- "$1")" && printf "%s" "$2" > "$1" && hyprctl reload >/dev/null',
            "keybinds", root.luaPath, lua];
        luaWriter.running = true;
    }
    Process {
        id: luaWriter
        onExited: if (root.luaPending) { root.luaPending = false; root.writeLua(); }
    }
}
