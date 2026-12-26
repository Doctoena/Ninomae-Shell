pragma Singleton
import QtQuick
import Quickshell
import qs.services
import qs.modules.common

/**
 * How Settings → Keybinds shows the shortcuts: its groups, and for each shortcut a plain name and an icon. Shortcuts
 * that belong together (the four arrows, volume up and down) share a row. They're found by their description in
 * keybinds.lua, which stays as it is: your changed keys (keybinds.json) go by it. One that isn't listed here still
 * shows, under its category with its description's words. One you've turned off keeps its place, marked `off`.
 */
Singleton {
    id: root
    // Each row: name, icon, then its shortcuts: [description, its own name when the row has several, its own icon]
    readonly property var groups: [
        { name: Translation.tr("Shell"), category: "Shell", rows: [
            [Translation.tr("Overview"), "search", ["Shell: Toggle overview/launcher"]],
            [Translation.tr("Sidebar"), "dock_to_left", ["Shell: Toggle right sidebar"]],
            [Translation.tr("Bar"), "toolbar", ["Shell: Toggle bar"]],
            [Translation.tr("Clipboard history"), "content_paste", ["Shell: Clipboard history"]],
            [Translation.tr("Emoji picker"), "mood", ["Shell: Emoji picker"]],
            [Translation.tr("Volume mixer"), "tune", ["Shell: Volume mixer"]],
            [Translation.tr("Keybinds"), "keyboard", ["Shell: Keybinds"]],
            [Translation.tr("Settings"), "settings", ["Apps: Ninomae Settings"]],
            [Translation.tr("Restart the shell"), "restart_alt", ["Shell: Restart the shell"]]] },
        { name: Translation.tr("Games"), rows: [
            [Translation.tr("Game launcher"), "sports_esports", ["Shell: Toggle game launcher"]],
            [Translation.tr("In-game overlay"), "layers", ["Shell: In-game overlay"]],
            [Translation.tr("Crosshair"), "point_scan", ["Shell: Show/hide crosshair"]],
            [Translation.tr("Screenshot in a game"), "photo_camera", ["Shell: Screenshot (in a game)"]],
            [Translation.tr("Save a clip"), "movie", [root.clip]]] },
        { name: Translation.tr("Apps"), category: "Apps", rows: [
            [Translation.tr("Terminal"), "terminal", ["Apps: Terminal"]],
            [Translation.tr("Files"), "folder", ["Apps: File manager"]],
            [Translation.tr("Code editor"), "code", ["Apps: Code editor"]],
            [Translation.tr("Text editor"), "edit_note", ["Apps: Text editor"]],
            [Translation.tr("Office"), "description", ["Apps: Office software"]],
            [Translation.tr("Task manager"), "monitoring", ["Apps: Task manager"]]] },
        { name: Translation.tr("Windows"), category: "Window", rows: [
            [Translation.tr("Go to the window beside"), "near_me",
                ["Window: Focus left", Translation.tr("Go to the window on the left")],
                ["Window: Focus up", Translation.tr("Go to the window above")],
                ["Window: Focus down", Translation.tr("Go to the window below")],
                ["Window: Focus right", Translation.tr("Go to the window on the right")]],
            [Translation.tr("Move it"), "open_with",
                ["Window: Move left", Translation.tr("Move the window left")],
                ["Window: Move up", Translation.tr("Move the window up")],
                ["Window: Move down", Translation.tr("Move the window down")],
                ["Window: Move right", Translation.tr("Move the window right")]],
            [Translation.tr("Drag it"), "drag_pan", ["Window: Move"]],
            [Translation.tr("Resize it"), "aspect_ratio", ["Window: Resize"]],
            [Translation.tr("Close"), "close", ["Window: Close active window"]],
            [Translation.tr("Force quit"), "dangerous", ["Window: Forcefully kill active window"]],
            [Translation.tr("Maximise"), "fullscreen_exit", ["Window: Maximize"]],
            [Translation.tr("Fullscreen"), "fullscreen", ["Window: Fullscreen"]],
            [Translation.tr("Fullscreen, but in its place"), "fit_screen", ["Window: Fullscreen spoof"]],
            [Translation.tr("Float or tile"), "picture_in_picture", ["Window: Float/Tile"]],
            [Translation.tr("Keep on every workspace"), "push_pin", ["Window: Pin"]],
            [Translation.tr("Open the next left or right"), "splitscreen_left",
                ["Window: Preselect left", Translation.tr("Open the next window on the left")],
                ["Window: Preselect right", Translation.tr("Open the next window on the right"), "splitscreen_right"]]] },
        { name: Translation.tr("Workspaces"), category: "Workspace", rows: [
            [Translation.tr("Go to one"), "space_dashboard", ["Workspace: Go to workspace 1-10"]],
            [Translation.tr("Take the window there"), "move_item", ["Workspace: Move window to workspace 1-10"]],
            [Translation.tr("Send the window there"), "send", ["Workspace: Send window to workspace 1-10 silently"]],
            [Translation.tr("Scratchpad"), "inbox", ["Workspace: Toggle scratchpad"]],
            [Translation.tr("Send to scratchpad"), "move_to_inbox", ["Workspace: Send to scratchpad"]]] },
        { name: Translation.tr("Screen"), category: "Screen", rows: [
            [Translation.tr("Screenshot"), "screenshot_region", ["Screen: Screenshot"]],
            [Translation.tr("Record"), "videocam", ["Screen: Record, or stop recording"]],
            [Translation.tr("Google Lens"), "image_search", ["Screen: Google Lens"]],
            [Translation.tr("Colour picker"), "colorize", ["Screen: Color picker"]],
            [Translation.tr("Zoom in or out"), "zoom_in",
                ["Screen: Zoom in", Translation.tr("Zoom in")],
                ["Screen: Zoom out", Translation.tr("Zoom out"), "zoom_out"]]] },
        { name: Translation.tr("Sound"), category: "Media", rows: [
            [Translation.tr("Mute sound"), "volume_off", ["Media: Mute/unmute output audio"]],
            [Translation.tr("Mute the mic"), "mic_off", ["Media: Mute/unmute input audio"]],
            [Translation.tr("Volume"), "volume_up",
                ["Media: Decrease volume", Translation.tr("Volume down"), "volume_down"],
                ["Media: Increase volume", Translation.tr("Volume up")]],
            [Translation.tr("Player"), "play_pause",
                ["Media: Previous track", Translation.tr("Previous track"), "skip_previous"],
                ["Media: Play/pause media", Translation.tr("Play or pause")],
                ["Media: Next track", Translation.tr("Next track"), "skip_next"]]] },
        { name: Translation.tr("Power"), category: "Session", rows: [
            [Translation.tr("Lock"), "lock", ["Session: Lock screen"]],
            [Translation.tr("Sleep"), "bedtime", ["Session: Sleep"]],
            [Translation.tr("Power menu"), "power_settings_new", ["Shell: Power menu"]],
            [Translation.tr("Power off"), "power_off", ["Session: Power off"]]] }
    ]
    readonly property string clip: "Shell: Save gameplay clip (while a game runs)" // Its key is set on the Captures page

    readonly property var names: { // Description → its own plain name
        const out = {};
        for (const group of root.groups)
            for (const row of group.rows)
                for (const part of row.slice(2)) out[part[0]] = part[1] ?? row[0];
        return out;
    }
    // The group it's in, "" for one that isn't listed
    function groupOf(description) { return root.groups.find(g => g.rows.some(row => row.slice(2).some(part => part[0] === description)))?.name ?? ""; }
    function nameOf(description) { return root.names[description] ?? description.substring(description.indexOf(": ") + 1).trim(); }

    // Every shortcut Hyprland has, in those groups:
    // [{ name, rows: [{ id, name, icon, group, parts: [{ description, name, icon, combos: [{ mods, key }], off, changed }] }] }]
    readonly property var all: {
        const found = {}; // Description → its key combinations
        for (const column of HyprlandKeybinds.keybinds.children ?? [])
            for (const section of column.children ?? [])
                for (const bind of section.keybinds ?? []) {
                    if (!found[bind.description]) found[bind.description] = [];
                    found[bind.description].push({ mods: bind.mods, key: bind.key });
                }
        const mine = KeybindOverrides.added.map(b => KeybindOverrides.own + (b.name || b.command));
        for (const description of [...Object.keys(KeybindOverrides.changed), ...Object.keys(KeybindOverrides.returning), ...mine]) {
            if (KeybindOverrides.isOff(description)) found[description] = KeybindOverrides.sleeping(description);
            else if (!found[description] && KeybindOverrides.returning[description]) found[description] = KeybindOverrides.returning[description];
        }
        const take = (description, name, icon) => {
            const part = { description: description, name: name, icon: icon, combos: found[description],
                off: KeybindOverrides.isOff(description), changed: typeof KeybindOverrides.changed[description] === "string" };
            delete found[description];
            return part;
        };
        const list = [];
        for (const group of root.groups) {
            const rows = [];
            for (const row of group.rows) {
                const parts = row.slice(2).filter(part => found[part[0]]).map(part => take(part[0], part[1] ?? row[0], part[2] ?? row[1]));
                if (parts.length > 0) rows.push({ id: row[2][0], name: row[0], icon: row[1], group: group.name, parts: parts });
            }
            list.push({ name: group.name, category: group.category ?? "", rows: rows });
        }
        const yours = { name: Translation.tr("Yours"), category: "", rows: [] };
        for (const description of Object.keys(found)) { // What isn't listed above: your own, and any new one
            const custom = description.startsWith(KeybindOverrides.own);
            const sep = description.indexOf(": ");
            const category = sep > 0 ? description.substring(0, sep) : Translation.tr("Other");
            let group = custom ? yours : list.find(g => g.category === category);
            if (!group) {
                group = { name: category, category: category, rows: [] };
                list.push(group);
            }
            const shortcut = custom ? KeybindOverrides.added[KeybindOverrides.indexOf(description)] : null;
            const part = take(description, root.nameOf(description), !custom ? "keyboard" : ({ web: "language", folder: "folder" })[shortcut?.kind] ?? "terminal");
            if (shortcut?.kind === "app") part.picture = root.appIcon(shortcut.app);
            group.rows.push({ id: description, name: part.name, icon: part.icon, picture: part.picture, group: group.name, parts: [part] });
        }
        return [yours, ...list].filter(group => group.rows.length > 0);
    }

    function appIcon(id) {
        const icon = DesktopEntries.byId(id)?.icon ?? "";
        return Quickshell.iconPath(AppSearch.iconExists(icon) ? icon : AppSearch.guessIcon(icon || id), "application-x-executable");
    }
    function partOf(description) {
        for (const group of root.all)
            for (const row of group.rows)
                for (const part of row.parts) if (part.description === description) return part;
        return null;
    }
    function matches(row, query) {
        const q = query.trim().toLowerCase().replace(/\s*\+\s*/g, " ");
        if (q === "") return true;
        const words = [row.name, row.group];
        for (const part of row.parts) {
            words.push(part.name, part.description);
            for (const combo of part.combos) words.push([...combo.mods, combo.key].join(" "), [...combo.mods, HyprlandKeybinds.label(combo.key)].join(" "));
        }
        return words.some(text => text.toLowerCase().includes(q));
    }
}
