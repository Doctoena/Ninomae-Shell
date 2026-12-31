import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.settings // KeybindInfo

/**
 * Settings search: an index of every option, read from the pages' own QML, so it never needs updating by hand.
 * An entry is a setting's name given through Translation.tr(): a row's `text:` (ConfigSwitch, SettingRow,
 * ConfigSpinBox…), a group's `title:`, or a named field's `placeholderText:`. Buttons, chips and status text
 * aren't settings, so they're left out. Descriptions, tooltips and choice names are added to the entry before
 * them as extra words to match. A part of a page in a file of its own (WeatherSection, ProtonGeSection) is read where
 * the page places it. Keybinds come from Hyprland.
 *   results(query) → [{ page, label, section, where, keybind, keys }] best first; `label` is what the page shows,
 *   `keys` a keybind's keys (Super_L/R left out, as the Keybinds page)
 */
Item {
    id: root
    visible: false
    required property var pages // settings.qml's page list: { name, component }
    property bool keybinds: true // Those too, by what they do
    property var entries: [] // { page, label, section, words }

    Process { // Every file in the pages' folder, each after a \x1e and its name
        running: true
        command: ["bash", "-c", 'for f in "$1"/*.qml; do printf "\\x1e%s\\n" "${f##*/}"; cat -- "$f"; done', "settings-index",
            Quickshell.shellPath("modules/settings")]
        stdout: StdioCollector {
            onStreamFinished: {
                const files = {}; // "BarConfig.qml": its text
                for (const chunk of text.split("\x1e").slice(1)) {
                    const cut = chunk.indexOf("\n");
                    files[chunk.slice(0, cut)] = chunk.slice(cut + 1);
                }
                reader.files = files;
                reader.start();
            }
        }
    }
    Timer { // A page at a time: all at once holds everything up for a moment, on the first letter typed in app search
        id: reader
        property var files: ({})
        property var found: []
        property int page: 0
        interval: 1
        repeat: true
        onTriggered: {
            if (page < root.pages.length) {
                const name = root.pages[page].component.split("/").pop();
                found = found.concat(root.parsePage(page, root.withParts(files[name] ?? "", files, [name])));
                page++;
                return;
            }
            stop();
            root.entries = found;
            files = {};
        }
    }
    // A page's text with each part it places from a file of its own (`WeatherSection {}`) put in there, so its settings
    // are found on that page. `seen`: the files already in, so one can't take itself in
    function withParts(source, files, seen) {
        return source.split("\n").map(line => {
            const m = line.match(/^\s*([A-Z]\w*)\s*\{/);
            const file = m ? `${m[1]}.qml` : "";
            if (!files[file] || seen.includes(file)) return line;
            return root.withParts(files[file], files, [...seen, file]) + "\n" + line.slice(line.indexOf("{")); // Its braces kept in pairs
        }).join("\n");
    }

    function parsePage(page, source) {
        const found = [];
        let section = "";
        let sectionNext = false; // Just inside a ContentSection: its title is the section's name
        let depth = 0; // How many blocks deep the line is, so a section ends where its block does
        let sectionDepth = -1; // The depth its block opened at (-1: none open)
        let tooltipNext = false; // Just inside a StyledToolTip: its text describes the entry before
        let owner = ""; // The type of the last block opened: whose `text:` a line sets
        const settingTypes = /^(ConfigSwitch|ConfigSpinBox|ConfigComboBox|ConfigChoiceRow|SettingRow|RowText|ContentSection|ContentSubsection|StyledTextField|PartSettings|Num|PartSwitch|AppTile)$/
        const tr = /(\w+)\s*:\s*Translation\.tr\(\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)')\s*\)/g;
        for (const line of source.split("\n")) {
            if (!line.includes("{") && !line.includes("}") && !line.includes("Translation.tr(")) continue; // Nothing to read
            if (/\b(ContentSection|PartSettings)\s*\{/.test(line)) { sectionNext = true; sectionDepth = depth; } // PartSettings: the crosshair's parts
            if (/\bStyledToolTip\s*\{/.test(line)) tooltipNext = true;
            const opened = line.match(/\b([A-Z]\w*)\s*\{/);
            if (opened) owner = opened[1];
            tr.lastIndex = 0;
            let m;
            while ((m = tr.exec(line)) !== null) { // No String.matchAll in this JS engine
                const prop = m[1];
                const value = (m[2] ?? m[3]).replace(/\\n/g, " ").replace(/\\(.)/g, "$1");
                const last = found[found.length - 1];
                if (prop === "tooltip" || prop === "description" || prop === "displayName" || (tooltipNext && prop === "text")) {
                    if (last) last.words += " " + value;
                    tooltipNext = false;
                    continue;
                }
                if (!["title", "text", "placeholderText", "name"].includes(prop)) continue;
                if (!settingTypes.test(owner)) continue; // A button, a chip, a line of status: not a setting
                if (value.includes("%1") || value.length > 70) continue; // Filled in at run time, or a paragraph
                if (prop === "title" && sectionNext) {
                    section = value;
                    sectionNext = false;
                    found.push({ page, label: value, section: "", words: "" });
                } else {
                    found.push({ page, label: value, section, words: "" });
                }
            }
            // Braces outside strings and comments: past the section's closing one, rows after it aren't in it
            const code = line.replace(/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|`[^`]*`/g, "\"\"").replace(/\/\/.*$/, "");
            depth += (code.match(/\{/g) ?? []).length - (code.match(/\}/g) ?? []).length;
            if (sectionDepth >= 0 && depth <= sectionDepth) { section = ""; sectionDepth = -1; }
        }
        return found;
    }

    // Each option as the search reads it, worked out once: its names as shown, then in small letters its name, the text
    // round it, and everything about it
    readonly property var prepared: entries.map(e => {
        const label = Translation.tr(e.label), section = e.section ? Translation.tr(e.section) : "", page = root.pages[e.page];
        return { page: e.page, label, section, where: section ? `${page.name} › ${section}` : page.name,
            name: label.toLowerCase(),
            around: [e.words ? Translation.tr(e.words) : "", section, page.name].join(" ").toLowerCase(),
            all: [label, e.words, section, page.name, page.description ?? ""].join(" ").toLowerCase() };
    })

    // Lower is better; -1 doesn't match. Both in small letters
    function score(text, q) {
        if (text.startsWith(q)) return 0;
        if (text.includes(" " + q) || text.includes("(" + q)) return 1;
        if (text.includes(q)) return 2;
        return -1;
    }

    function results(query) {
        const q = query.trim().toLowerCase();
        if (q.length === 0) return [];
        const scored = [];
        const words = q.split(/\s+/);
        for (const e of root.prepared) {
            let s = root.score(e.name, q);
            if (s < 0) {
                const around = root.score(e.around, q);
                if (around >= 0) s = 3 + around;
                // "start steam": its words, wherever each is (the page's description too), first where the name has one
                else if (words.every(word => e.all.includes(word))) s = words.some(word => e.name.includes(word)) ? 6 : 7;
            }
            if (s >= 0) scored.push({ s, page: e.page, label: e.label, section: e.section, where: e.where, keybind: false });
        }
        // Keybinds, by what they do
        const keybindsPage = root.pages.findIndex(p => p.component.endsWith("KeybindsConfig.qml"));
        for (const column of root.keybinds ? HyprlandKeybinds.keybinds.children ?? [] : []) {
            for (const section of column.children ?? []) {
                for (const bind of section.keybinds ?? []) {
                    const name = KeybindInfo.nameOf(bind.description); // As the page names it, found by either
                    const group = KeybindInfo.groupOf(bind.description) || section.name;
                    const named = root.score(name.toLowerCase(), q);
                    const s = named >= 0 ? named : root.score(bind.comment.toLowerCase(), q);
                    if (s >= 0) scored.push({ s: s + 0.5, page: keybindsPage, label: name,
                        section: group, where: `${root.pages[keybindsPage].name} › ${group}`, keybind: true,
                        keys: [...bind.mods, bind.key].filter(k => k !== "Super_L" && k !== "Super_R") });
                }
            }
        }
        scored.sort((a, b) => a.s - b.s);
        // A letter or three is in the middle of many words: once a name has a word that starts with them, only those count
        // ("ou" is "Outline", not "Mouse"). Longer, the middle is worth finding ("lock" in "Unlock")
        const startsOnly = q.length < 4 && scored.length > 0 && scored[0].s < 2;
        // The same label twice (a section and its switch, "Monochrome icons" on two pages): keep both only when they're in different places
        const seen = new Set();
        const found = scored.filter(r => {
            if (startsOnly && r.s >= 2) return false;
            const key = r.label + "|" + r.where;
            if (seen.has(key)) return false;
            seen.add(key);
            return true;
        });
        const best = found.slice(0, 8);
        best.total = found.length;
        return best;
    }
}
