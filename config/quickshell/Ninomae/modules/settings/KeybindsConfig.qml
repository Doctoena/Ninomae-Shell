pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
/**
 * Keybinds (formerly the cheatsheet overlay): your keyboard with the shortcuts on it (KeybindBoard), and under it all of
 * them by group, read live from Hyprland (KeybindInfo names them). A click on one opens it underneath, to change its
 * keys or turn it off (your own: all of it), and Add a shortcut adds your own (services/KeybindOverrides.qml, which hands them to Hyprland).
 */
ContentPage {
    id: page
    property string query: ""
    // Settings search opens this page on a keybind: fill the search with it
    function applyQuery(text) { searchField.text = text; }
    readonly property var groups: KeybindInfo.all
        .map(group => ({ name: group.name, rows: group.rows.filter(row => KeybindInfo.matches(row, page.query)) }))
        .filter(group => group.rows.length > 0)

    // ── Editing ──
    property string openRow: "" // The row that's open underneath
    property bool adding: false // The Add a shortcut form is open
    // What's being recorded: a bind's description, "add" for a new shortcut, or "" for nothing
    property string capturing: ""
    property string captureMessage: ""
    // The keys pressed while recording, when something has them already: { mods, key, name, description, movable }
    property var taken: null
    // The form's (KeybindForm): adding one, or changing your own that's open
    property int formIndex: -1 // In KeybindOverrides.added, or -1 for a new one
    property string newName: ""
    property bool ownName: false // You typed the name, so it stays whatever you choose
    // What it opens, as KeybindTarget offers it: { kind: "app" | "web" | "folder" | "command", app, name, command, typed }
    property var newTarget: null
    function choose(target, typed) {
        page.newTarget = target ? Object.assign({}, target, { typed: typed }) : null;
        if (!page.ownName) page.newName = target?.name ?? "";
    }
    property var newKeys: null // { mods: ["SUPER"…], key }
    property bool newTakes: false // Its keys come from the one that has them, which turns off
    // Its keys can be changed when it's one shortcut of letters and modifiers (not the 1–0 rows or mouse binds)
    function editable(part) {
        if (part.off || part.combos.length !== 1 || part.description === KeybindInfo.clip) return false;
        return !part.combos[0].key.startsWith("mouse") && part.combos[0].key !== "1–0";
    }
    // The clip key is set on the Captures page
    function openCaptures() { Quickshell.execDetached(["qs", "-p", Quickshell.shellPath("settings.qml"), "ipc", "call", "settings", "open", "Captures"]); }
    function startCapture(what) {
        page.stopCapture();
        page.capturing = what;
        KeybindOverrides.startCapture();
        captureArea.forceActiveFocus();
        captureTimeout.restart();
    }
    function stopCapture() {
        page.previewKeys = [];
        page.captureMessage = "";
        page.taken = null;
        if (page.capturing === "") return;
        page.capturing = "";
        captureTimeout.stop();
        KeybindOverrides.stopCapture();
    }
    // A click on a row opens it, and starts listening for its new keys when there's just the one shortcut
    function toggleRow(row) {
        const open = page.openRow === row.id;
        page.closeForm();
        if (open) return;
        page.openRow = row.id;
        const index = row.id.startsWith(KeybindOverrides.own) ? KeybindOverrides.indexOf(row.id) : -1;
        if (index >= 0) {
            const shortcut = KeybindOverrides.added[index], combo = KeybindOverrides.comboOf(shortcut.keys);
            page.formIndex = index;
            page.newTarget = { kind: shortcut.kind ?? "command", app: shortcut.app, name: shortcut.name, command: shortcut.command, typed: shortcut.typed ?? shortcut.command };
            page.newName = shortcut.name;
            page.ownName = true;
            page.newKeys = { mods: combo.mods.map(m => m.toUpperCase()), key: combo.key };
        } else if (row.parts.length === 1 && page.editable(row.parts[0])) {
            page.startCapture(row.parts[0].description);
        }
    }
    function openForm(keys) {
        page.closeForm();
        page.newKeys = keys;
        page.adding = true;
    }
    function closeForm() { // And the open row
        page.stopCapture();
        page.openRow = "";
        page.adding = false;
        page.formIndex = -1;
        page.newName = "";
        page.ownName = false;
        page.newTarget = null;
        page.newKeys = null;
        page.newTakes = false;
    }
    function saveForm() {
        const index = page.formIndex, target = page.newTarget, command = target.command.trim();
        // An app's own search isn't worth keeping: it opens on the app
        const shortcut = { name: page.newName.trim() || target.name || command, command: command, kind: target.kind, app: target.app ?? "",
            typed: target.kind === "app" ? "" : target.typed.trim(), keys: page.combo(page.newKeys.mods, page.newKeys.key) };
        const from = page.newTaken?.description;
        page.closeForm();
        if (from) KeybindOverrides.assign({ [from]: false });
        KeybindOverrides.setShortcut(index, shortcut);
    }
    function addOn(mods, key) { // From a free key on the keyboard
        page.openForm({ mods: mods.map(m => m.toUpperCase()), key: key });
        page.contentY = 0;
    }

    // ── Keys something else has ──
    readonly property bool canSwap: taken?.movable === true && capturing !== "add" && !KeybindOverrides.isOff(capturing)
    function swap() {
        const what = page.capturing, other = page.taken;
        const mine = KeybindOverrides.comboText(HyprlandKeybinds.combosOf(what)[0]);
        page.recorded(what, { [what]: page.combo(other.mods, other.key), [other.description]: mine });
    }
    function takeOver() { // The other one turns off
        const what = page.capturing, other = page.taken;
        page.recorded(what, { [what]: page.combo(other.mods, other.key), [other.description]: false });
    }
    function recorded(what, map) {
        page.stopCapture();
        KeybindOverrides.assign(map);
        if (page.openRow === what) page.openRow = ""; // Done (a row of several stays open for the next)
    }
    // Back on, or back to the keys it came with. If something else has those now, that's yours to settle, as when recording
    function bringBack(description, original) {
        page.stopCapture();
        const combos = original ? KeybindOverrides.original[description] ?? [] : KeybindOverrides.sleeping(description);
        const only = combos.length === 1 ? { mods: combos[0].mods.map(m => m.toUpperCase()), key: combos[0].key } : null;
        const other = only ? page.clash(only.mods, only.key, description) : null;
        if (other) {
            page.startCapture(description);
            page.setTaken(only.mods, only.key, other);
            return;
        }
        KeybindOverrides.assign({ [description]: original || !KeybindOverrides.kept[description] ? null : KeybindOverrides.kept[description] });
    }
    // Everything as it came. Your own stay, but one on keys that go back to their first shortcut turns off
    function putAllBack() {
        page.closeForm();
        const map = {}, back = [];
        for (const description of Object.keys(KeybindOverrides.changed)) {
            map[description] = null;
            for (const combo of KeybindOverrides.original[description] ?? []) back.push(KeybindOverrides.comboText(combo).toLowerCase());
        }
        for (const b of KeybindOverrides.added) if (back.includes(b.keys.toLowerCase())) map[KeybindOverrides.own + (b.name || b.command)] = false;
        KeybindOverrides.assign(map);
    }
    Timer { id: captureTimeout; interval: 20000; onTriggered: page.stopCapture() } // Never leave Hyprland without its binds
    Component.onDestruction: page.stopCapture()

    // Qt's key → the name Hyprland uses. Letters and digits as they are, the rest by name
    readonly property var keyNames: ({
        [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "KP_Enter", [Qt.Key_Tab]: "Tab", [Qt.Key_Backspace]: "BackSpace",
        [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End",
        [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next", [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right",
        [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down", [Qt.Key_Space]: "Space", [Qt.Key_Print]: "Print",
        [Qt.Key_Slash]: "Slash", [Qt.Key_Period]: "Period", [Qt.Key_Comma]: "Comma", [Qt.Key_Semicolon]: "Semicolon",
        [Qt.Key_Apostrophe]: "Apostrophe", [Qt.Key_Minus]: "Minus", [Qt.Key_Equal]: "Equal",
        [Qt.Key_BracketLeft]: "BracketLeft", [Qt.Key_BracketRight]: "BracketRight", [Qt.Key_Backslash]: "Backslash",
        [Qt.Key_QuoteLeft]: "grave", [Qt.Key_ScrollLock]: "Scroll_Lock", [Qt.Key_Pause]: "Pause", [Qt.Key_Menu]: "Menu",
        [Qt.Key_Backtab]: "Tab",
        [Qt.Key_VolumeUp]: "XF86AudioRaiseVolume", [Qt.Key_VolumeDown]: "XF86AudioLowerVolume", [Qt.Key_VolumeMute]: "XF86AudioMute",
        [Qt.Key_MediaPlay]: "XF86AudioPlay", [Qt.Key_MediaTogglePlayPause]: "XF86AudioPlay", [Qt.Key_MediaPause]: "XF86AudioPause",
        [Qt.Key_MediaStop]: "XF86AudioStop", [Qt.Key_MediaNext]: "XF86AudioNext", [Qt.Key_MediaPrevious]: "XF86AudioPrev"
    })
    readonly property list<int> modifierKeys: [Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Shift, Qt.Key_CapsLock, Qt.Key_NumLock]
    // Letters, numbers and punctuation go by where the key is (event.nativeScanCode), as Shift makes another character
    // of it (; → :) and other layouts have letters with no name here (Ö)
    function keyName(event) {
        const key = event.key, code = event.nativeScanCode ?? 0;
        if (page.modifierKeys.includes(key)) return "";
        if (KeyboardLayout.typed(code) || KeyboardLayout.keypad[code]) return KeyboardLayout.hyprKey(code);
        if (key >= Qt.Key_A && key <= Qt.Key_Z) return String.fromCharCode(key);
        if (key >= Qt.Key_0 && key <= Qt.Key_9) return String.fromCharCode(key);
        if (key >= Qt.Key_F1 && key <= Qt.Key_F24) return "F" + (key - Qt.Key_F1 + 1);
        return page.keyNames[key] ?? "";
    }
    // The bind already on these keys, if any, but for `except`: { name, description, movable }
    function clash(mods, key, except) {
        const mask = (mods.includes("SUPER") ? 64 : 0) | (mods.includes("CTRL") ? 4 : 0) | (mods.includes("ALT") ? 8 : 0) | (mods.includes("SHIFT") ? 1 : 0);
        // The workspace keys (Super, Super+Shift, Super+Alt with 1–0) are bound by position, so Hyprland lists
        // them with no key: find them by their description instead
        const number = /^(\d|code:1\d)$/.test(key);
        const workspaceKey = b => number && (b.key ?? "") === "" && (b.description ?? "").includes("1-10");
        // By what's printed on the key: punctuation is bound by position away from US layouts
        const label = HyprlandKeybinds.label(key).toLowerCase();
        const all = HyprlandKeybinds.raw.filter(b => (b.submap ?? "global") === "global" && b.modmask === mask && b.description !== except
            && (HyprlandKeybinds.label(HyprlandKeybinds.keyName(b)).toLowerCase() === label || workspaceKey(b)));
        const hidden = b => (b.description ?? "").startsWith("[hidden]");
        const found = all.find(b => !hidden(b)) ?? all[0];
        if (!found) return null;
        const part = KeybindInfo.partOf(found.description);
        return {
            name: KeybindInfo.nameOf((found.description ?? "").replace(/^\[hidden\]\s*/, "")) || Translation.tr("another shortcut"),
            description: found.description,
            movable: part !== null && page.editable(part)
        };
    }
    function pretty(mods, key) { return [...mods.map(m => m[0] + m.slice(1).toLowerCase()), HyprlandKeybinds.label(key)].join(" "); }
    function setTaken(mods, key, other) {
        page.taken = Object.assign({ mods: mods, key: key }, other);
        page.previewKeys = [...mods.map(m => m[0] + m.slice(1).toLowerCase()), key];
        page.captureMessage = (other.movable ? Translation.tr("%1 is “%2” now. Press other keys, or:") : Translation.tr("%1 is “%2”, which has to stay there. Press other keys."))
            .arg(page.pretty(mods, key)).arg(other.name);
    }
    // What's held down while recording, as the key chips show it, so you see the shortcut build up
    property var previewKeys: []
    function updatePreview(event, released) {
        const m = event.modifiers, k = event.key;
        let held = { Super: !!(m & Qt.MetaModifier), Ctrl: !!(m & Qt.ControlModifier),
                     Alt: !!(m & Qt.AltModifier), Shift: !!(m & Qt.ShiftModifier) };
        // A modifier's own press or release: its event carries the state from before it
        if (k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R) held.Super = !released;
        else if (k === Qt.Key_Control) held.Ctrl = !released;
        else if (k === Qt.Key_Alt || k === Qt.Key_AltGr) held.Alt = !released;
        else if (k === Qt.Key_Shift) held.Shift = !released;
        const keys = Object.keys(held).filter(name => held[name]);
        const name = released ? "" : page.keyName(event);
        page.previewKeys = name ? [...keys, name] : keys;
    }
    function handleKey(event) {
        event.accepted = page.capturing !== "";
        if (!event.accepted) return;
        captureTimeout.restart();
        page.taken = null;
        page.captureMessage = "";
        page.updatePreview(event, false);
        if (event.key === Qt.Key_Escape) { page.stopCapture(); return; }
        const key = page.keyName(event);
        if (key === "") { // A modifier on its own: wait for the key
            if (!page.modifierKeys.includes(event.key)) page.captureMessage = Translation.tr("That key can't be used. Try another.");
            return;
        }
        const mods = [];
        if (event.modifiers & Qt.MetaModifier) mods.push("SUPER");
        if (event.modifiers & Qt.ControlModifier) mods.push("CTRL");
        if (event.modifiers & Qt.AltModifier) mods.push("ALT");
        if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
        if (!mods.some(m => m !== "SHIFT") && !/^(F\d+|Print|XF86\w+)$/.test(key)) {
            page.captureMessage = Translation.tr("Hold Super, Ctrl or Alt with the key, so it doesn't go off while you type.");
            return;
        }
        const what = page.capturing;
        if (what === "add") { // The form says when they're taken
            page.stopCapture();
            page.newTakes = false;
            page.newKeys = { mods: mods, key: key };
            return;
        }
        const other = page.clash(mods, key, what);
        if (other) page.setTaken(mods, key, other);
        else page.recorded(what, { [what]: page.combo(mods, key) });
    }
    function combo(mods, key) { return [...mods, key].join(" + "); }
    readonly property var newTaken: page.newKeys ? page.clash(page.newKeys.mods, page.newKeys.key,
        page.formIndex >= 0 ? KeybindOverrides.own + KeybindOverrides.added[page.formIndex]?.name : "") : null
    Item { // Takes the keys while recording
        id: captureArea
        Layout.preferredHeight: 0
        Keys.onPressed: event => page.handleKey(event)
        Keys.onReleased: event => { event.accepted = page.capturing !== ""; if (event.accepted && page.taken === null) page.updatePreview(event, true); }
    }

    // Search (a text box like the rest of Settings'), and Add a shortcut
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        ChipField {
            id: searchField
            Layout.fillWidth: true
            icon: "search"
            pencil: false
            well: true // The page's search: a well, as the header's
            placeholderText: Translation.tr("Search keybinds")
            onTextChanged: page.query = text
            Keys.onEscapePressed: text = ""
            Component.onCompleted: forceActiveFocus()
        }
        RippleButtonWithIcon {
            visible: !page.adding
            materialIcon: "add"
            mainText: Translation.tr("Add a shortcut")
            onClicked: page.openForm(null)
        }
        RippleButtonWithIcon { // Asks once more, as it undoes them all
            id: allBack
            readonly property int count: Object.keys(KeybindOverrides.changed).length
            property bool sure: false
            visible: count > 0
            materialIcon: "undo"
            mainText: !sure ? Translation.tr("Put them all back") : count === 1 ? Translation.tr("Undo 1 change?") : Translation.tr("Undo %1 changes?").arg(count)
            onClicked: {
                if (sure) page.putAllBack();
                sure = !sure;
            }
            Timer { running: allBack.sure; interval: 4000; onTriggered: allBack.sure = false }
        }
    }

    ContentSection {
        visible: page.adding
        title: Translation.tr("Add a shortcut")
        KeybindForm { owner: page }
    }

    ContentSection { // Out of the way of the search's results
        visible: page.query.trim() === ""
        title: Translation.tr("Your keyboard")
        KeybindBoard {
            Layout.fillWidth: true
            Layout.margins: 14
            owner: page
        }
    }

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: 20
        visible: page.groups.length === 0
        text: page.query.trim() !== "" ? Translation.tr("No keybinds match \"%1\"").arg(page.query) : Translation.tr("Loading keybinds…")
        color: Appearance.colors.colSubtext
    }

    Repeater {
        model: page.groups
        ContentSection {
            id: group
            required property var modelData
            readonly property int opened: modelData.rows.findIndex(row => row.id === page.openRow)
            title: modelData.name
            GridLayout {
                id: grid
                Layout.fillWidth: true
                Layout.margins: 6
                columns: width >= 1150 ? 3 : width >= 720 ? 2 : 1
                columnSpacing: 12
                rowSpacing: 0
                uniformCellWidths: true
                Repeater { // Holds the columns to the same width, however few shortcuts there are
                    model: grid.columns
                    Item {
                        required property int index
                        Layout.row: 0
                        Layout.column: index
                        Layout.fillWidth: true
                    }
                }
                Repeater { // Every other line is for the opened one
                    model: group.modelData.rows
                    Rectangle {
                        id: bindRow
                        required property var modelData
                        required property int index
                        readonly property bool open: page.openRow === modelData.id
                        readonly property bool off: modelData.parts.every(part => part.off)
                        Layout.row: 1 + 2 * Math.floor(index / grid.columns)
                        Layout.column: index % grid.columns
                        Layout.fillWidth: true
                        implicitHeight: 44
                        radius: Appearance.rounding.small
                        color: open ? Appearance.colors.colLayer3Accent : rowArea.containsMouse ? Appearance.colors.colWellRowHover : "transparent"
                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.toggleRow(bindRow.modelData)
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                            spacing: 12
                            opacity: bindRow.off ? Appearance.fadeOff : 1
                            KeybindIcon {
                                symbol: bindRow.modelData.icon
                                picture: bindRow.modelData.picture ?? ""
                            }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: bindRow.modelData.name
                                color: Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                visible: bindRow.off
                                text: Translation.tr("Off")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnLayer1
                            }
                            KeybindKeys { parts: bindRow.modelData.parts }
                        }
                    }
                }
                Loader { // The opened one, across the whole width under its line
                    Layout.row: 2 + 2 * Math.floor(Math.max(0, group.opened) / grid.columns)
                    Layout.column: 0
                    Layout.columnSpan: grid.columns
                    Layout.fillWidth: true
                    active: group.opened >= 0
                    visible: active
                    sourceComponent: page.formIndex >= 0 ? ownForm : editor
                }
                Component {
                    id: ownForm
                    Rectangle {
                        implicitHeight: ownFields.implicitHeight + 12
                        color: "transparent"
                        Rectangle {
                            anchors { fill: parent; topMargin: 4; bottomMargin: 8 }
                            radius: Appearance.rounding.inWell
                            color: Appearance.ink(0.04)
                        }
                        KeybindForm {
                            id: ownFields
                            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 4 }
                            owner: page
                        }
                    }
                }
                Component {
                    id: editor
                    Rectangle {
                        implicitHeight: lines.implicitHeight + 28
                        color: "transparent"
                        Rectangle {
                            anchors { fill: parent; topMargin: 4; bottomMargin: 8 }
                            radius: Appearance.rounding.inWell
                            color: Appearance.ink(0.04)
                        }
                        ColumnLayout {
                            id: lines
                            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 10; rightMargin: 10; topMargin: 12 }
                            spacing: 6
                            Repeater {
                                model: group.modelData.rows[group.opened]?.parts ?? []
                                KeybindLine {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    owner: page
                                    part: modelData
                                    alone: group.modelData.rows[group.opened]?.parts.length === 1
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
