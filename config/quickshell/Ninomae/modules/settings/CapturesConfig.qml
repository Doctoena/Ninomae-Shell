import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
// Settings → Captures: where screenshots, recordings and clips are saved (their folders, and Immich), then how
// recordings and clips while a game runs are made
ContentPage {
    id: page
    readonly property var opts: Config.options.gameLauncher
    Component.onCompleted: KeyringStorage.fetchKeyringData() // Immich's address and key are in the keyring

    // The keys that take one, as they're bound (they go by the keyboard's layout)
    function boundKeys(comment) {
        for (const column of HyprlandKeybinds.keybinds.children ?? [])
            for (const section of column.children ?? [])
                for (const bind of section.keybinds ?? [])
                    if (bind.comment === comment) return [...bind.mods, bind.key];
        return [];
    }
    function size(bytes) { return bytes >= 1e9 ? Translation.tr("%1 GB").arg((bytes / 1e9).toFixed(1)) : Translation.tr("%1 MB").arg(Math.max(1, Math.round(bytes / 1e6))); }

    // ── Immich: whether the server answers and takes the key, asked as the page opens and after a change ──
    readonly property string immichUrl: (KeyringStorage.get("gameLauncher", "immichUrl") || opts.immichUrl).trim().replace(/\/+$/, "")
    readonly property string immichKey: KeyringStorage.get("gameLauncher", "immichApiKey")
    readonly property string immichHost: immichUrl.replace(/^https?:\/\//, "").replace(/\/.*$/, "")
    readonly property bool immichReady: immichUrl !== "" && immichKey !== ""
    readonly property string immichLogin: opts.immichEnabled && immichReady ? immichUrl + "\n" + immichKey : ""
    property string immichState: "" // "", "checking", "ok", "key", "permission", "unreachable"
    property bool immichForm: false // Its address and key shown, to set up or change
    onImmichLoginChanged: checkImmich()
    function checkImmich() {
        immichCheck.running = false;
        immichState = immichLogin === "" ? "" : "checking";
        if (immichLogin !== "") Qt.callLater(() => immichCheck.running = page.immichLogin !== "");
    }
    Process {
        id: immichCheck
        command: [Quickshell.shellPath("scripts/game-launcher/immich_upload.py"), "--check", page.immichUrl]
        environment: ({ IMMICH_API_KEY: page.immichKey }) // Not an argument: any process can read those (ps)
        stdout: StdioCollector {
            onStreamFinished: { try { page.immichState = JSON.parse(text).state; } catch (e) {} } // Nothing: stopped for a newer one
        }
    }

    // A kind of capture as a tile: how many are saved, the key that takes one, and its folder
    component FolderTile: Rectangle {
        id: tile
        required property string name
        required property string symbol
        required property string folder // Its option
        property var keys: []
        readonly property string path: Config.get(folder) ?? ""
        property int count: -1 // -1: not counted yet
        property real bytes: 0
        property bool wrong: false // What's typed isn't a folder's path
        Layout.fillWidth: true
        implicitHeight: 126
        radius: Appearance.rounding.inWell
        color: Appearance.ink(0.04)
        onPathChanged: recount()
        Component.onCompleted: recount()
        function recount() {
            counter.running = false;
            Qt.callLater(() => counter.running = true);
        }
        Process { // The pictures and videos in it, a game's own folders too
            id: counter
            command: ["bash", "-c", `find -L "$1" -maxdepth 4 -type f -regextype posix-extended -iregex '.*\\.(png|jpe?g|webp|avif|mp4|mkv|webm|mov|gif)' -printf '%s\\n' 2>/dev/null | awk '{ n++; b += $1 } END { printf "%d %.0f\\n", n, b }'`,
                "count", Config.expandHome(tile.path)]
            stdout: SplitParser { onRead: line => [tile.count, tile.bytes] = line.split(" ").map(Number) }
        }
        ColumnLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 12; topMargin: 12; bottomMargin: 12 }
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 38
                    radius: 19
                    color: Appearance.ink(0.08)
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: tile.symbol
                        iconSize: 20
                        fill: 1
                        color: Appearance.colors.colPrimary
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: tile.name
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: tile.wrong ? Translation.tr("Start with ~ or /") : tile.count < 0 ? "" : tile.count === 0 ? Translation.tr("None yet")
                            : Translation.tr("%1 saved, %2").arg(tile.count).arg(page.size(tile.bytes))
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: tile.wrong ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                    }
                }
                Row {
                    spacing: 4
                    Repeater {
                        model: tile.keys
                        KeyChip {
                            required property string modelData
                            key: HyprlandKeybinds.chipText(modelData)
                            symbol: HyprlandKeybinds.chipIcon(modelData)
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                ChipField {
                    Layout.fillWidth: true
                    icon: "folder"
                    text: tile.path
                    onTextEdited: tile.wrong = false
                    onEditingFinished: { // Kept once it's all typed. Emptied: as it was
                        const typed = text.trim().replace(/(.)\/+$/, "$1");
                        tile.wrong = typed !== "" && !/^(~(\/|$)|\/)/.test(typed);
                        if (tile.wrong) return;
                        if (typed !== "") Config.set(tile.folder, typed);
                        text = Qt.binding(() => tile.path);
                    }
                }
                RippleButtonWithIcon { // Made if it isn't there: nothing's been saved yet
                    materialIcon: "folder_open"
                    mainText: Translation.tr("Open")
                    onClicked: Quickshell.execDetached(["sh", "-c", 'mkdir -p -- "$1" && xdg-open "$1"', "open-folder", Config.expandHome(tile.path)])
                }
            }
        }
    }

    ContentSection {
        title: Translation.tr("Where they go")
        tooltip: Translation.tr("The folder each is saved in. A new folder starts empty: what you have stays in the old one")
        icon: "folder"
        GridLayout { // Side by side, or one under the other
            Layout.fillWidth: true
            Layout.margins: 6
            columns: width >= 900 ? 3 : 1
            columnSpacing: 4
            rowSpacing: 4
            uniformCellWidths: true
            FolderTile {
                name: Translation.tr("Screenshots")
                symbol: "screenshot_region"
                folder: "regionSelector.saveDir"
                keys: page.boundKeys("Screenshot")
            }
            FolderTile {
                name: Translation.tr("Recordings")
                symbol: "radio_button_checked"
                folder: "recorder.folder"
                keys: page.boundKeys("Record, or stop recording")
            }
            FolderTile {
                name: Translation.tr("Clips")
                symbol: "videocam"
                folder: "gameLauncher.clipsFolder"
                keys: page.opts.clipsEnabled ? (page.opts.clipKeyLabel || "`").split("+") : []
            }
        }
        ConfigSwitch {
            text: Translation.tr("Save screenshots to their folder")
            option: "regionSelector.save"
            description: Translation.tr("They're always copied to the clipboard")
        }
        SettingRow { // Not in the folder above: the launcher shows a game's screenshots on its page
            id: gameShotRow
            readonly property var keys: page.boundKeys("Screenshot (in a game)")
            visible: keys.length > 0
            text: Translation.tr("Screenshots in a game")
            description: Translation.tr("Kept with the game, in Screenshots/Games or its own folder")
            Repeater {
                model: gameShotRow.keys
                KeyChip {
                    required property string modelData
                    key: HyprlandKeybinds.chipText(modelData)
                    symbol: HyprlandKeybinds.chipIcon(modelData)
                }
            }
        }
        SettingRow { // On or off, and how it stands. Its address and key show to set it up or change them
            readonly property bool on: page.opts.immichEnabled
            readonly property string st: page.immichState
            text: Translation.tr("Immich backup")
            description: !on ? Translation.tr("A cloud button on a game's captures, an album for each game")
                : !page.immichReady ? (KeyringStorage.loaded ? Translation.tr("Not set up yet") : "")
                : st === "ok" ? Translation.tr("Connected to %1. An album for each game").arg(page.immichHost)
                : st === "key" ? Translation.tr("%1 doesn't accept the key").arg(page.immichHost)
                : st === "permission" ? Translation.tr("The key is missing a permission")
                : st === "unreachable" ? Translation.tr("Can't reach Immich at %1").arg(page.immichHost)
                : Translation.tr("Checking %1").arg(page.immichHost)
            descriptionColor: ["key", "permission", "unreachable"].includes(st) ? Appearance.colors.colError : undefined
            leading: Rectangle {
                readonly property bool lit: page.immichState === "ok"
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: lit ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: parent.lit ? "cloud_done" : ["key", "permission", "unreachable"].includes(page.immichState) ? "cloud_off" : "cloud"
                    iconSize: 18
                    fill: 1
                    color: parent.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                }
            }
            RippleButtonWithIcon {
                visible: page.immichState === "unreachable"
                materialIcon: "refresh"
                mainText: Translation.tr("Try again")
                onClicked: page.checkImmich()
            }
            RippleButtonWithIcon {
                visible: page.opts.immichEnabled
                materialIcon: page.immichForm ? "check" : page.immichReady ? "edit" : "login"
                mainText: page.immichForm ? Translation.tr("Done") : page.immichReady ? Translation.tr("Change") : Translation.tr("Set up")
                onClicked: page.immichForm = !page.immichForm
            }
            StyledSwitch {
                checked: page.opts.immichEnabled
                onClicked: page.opts.immichEnabled = !page.opts.immichEnabled
            }
        }
        SettingRow {
            visible: page.opts.immichEnabled && page.immichForm
            text: Translation.tr("Address")
            description: Translation.tr("Like https://photos.example.com")
            SecretChip { // In the keyring too: it's your server's address, kept out of the dotfiles
                secret: false
                icon: "link"
                enabled: KeyringStorage.loaded
                placeholderText: "https://"
                text: page.immichUrl
                onEditingFinished: {
                    let link = text.trim().replace(/\/+$/, "");
                    if (link !== "" && !/^https?:\/\//i.test(link)) link = "https://" + link;
                    if (link !== page.immichUrl) {
                        KeyringStorage.set("gameLauncher", "immichUrl", link);
                        page.opts.immichUrl = "";
                    }
                    text = Qt.binding(() => page.immichUrl);
                }
            }
        }
        SettingRow {
            visible: page.opts.immichEnabled && page.immichForm
            text: Translation.tr("API key")
            description: Translation.tr("From Immich → Account Settings → API Keys")
            tooltip: Translation.tr("Give it asset.upload, asset.read, asset.view, asset.download, album.read, album.create and albumAsset.create. The address and key are kept in your system keyring")
            SecretChip { // Hidden until shown: they're personal credentials
                enabled: KeyringStorage.loaded
                placeholderText: Translation.tr("Paste your key")
                text: page.immichKey
                onEditingFinished: {
                    if (text.trim() !== page.immichKey) KeyringStorage.set("gameLauncher", "immichApiKey", text.trim());
                    text = Qt.binding(() => page.immichKey);
                }
            }
        }
        ConfigSwitch {
            visible: page.opts.immichEnabled && page.immichReady
            text: Translation.tr("Back up on its own")
            description: Translation.tr("A game's new screenshots and clips go to Immich when you quit it")
            option: "gameLauncher.immichAuto"
        }
    }
    ContentSection {
        title: Translation.tr("Recordings")
        icon: "radio_button_checked"
        ConfigChoiceRow {
            text: Translation.tr("Count before it starts")
            option: "recorder.countdown"
            options: { // One set by hand is kept as a choice too
                const own = Config.options.recorder.countdown;
                return [0, 3, 5, 10].concat([0, 3, 5, 10].includes(own) ? [] : [own]).sort((a, b) => a - b)
                    .map(n => ({ displayName: n === 0 ? Translation.tr("Off") : Translation.tr("%1 s").arg(n), value: n }));
            }
        }
        ConfigComboBox {
            text: Translation.tr("Frame rate")
            description: FrameRates.fpsLine(Config.options.recorder.fps)
            icon: "speed"
            options: FrameRates.frameRates
            currentValue: Config.options.recorder.fps
            fallbackText: Translation.tr("%1 fps").arg(Config.options.recorder.fps)
            onSelected: v => Config.options.recorder.fps = v
        }
        ConfigSwitch {
            text: Translation.tr("Show the pointer")
            option: "recorder.cursor"
        }
        ConfigSwitch {
            text: Translation.tr("Hold notifications")
            description: Translation.tr("So they aren't in the video")
            option: "recorder.holdNotifications"
        }
    }
    ContentSection {
        title: Translation.tr("Clips")
        icon: "videocam"
        ConfigSwitch {
            text: Translation.tr("Record clips while playing")
            option: "gameLauncher.clipsEnabled"
            description: Translation.tr("Press the key to save what just happened")
        }
        // The save key: click, then press the new key (or combo). Stored as Hyprland writes it; services/GameClips.qml
        // binds it (pass-through, so it still types). Key names where they exist, so it reads well in the
        // Keybinds list; a key code otherwise (Shift with a symbol key, keys without a name)
        SettingRow {
            id: clipKeyRow
            visible: Config.options.gameLauncher.clipsEnabled
            property bool recording: false
            readonly property bool isDefault: (Config.options.gameLauncher.clipKey || "grave") === "grave"
            text: recording ? Translation.tr("Press the new key or combo. Esc cancels") : Translation.tr("Save key")
            tooltip: recording ? "" : Translation.tr("It still types normally")
            labelColor: recording ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            Repeater { // The key, as in the Keybinds list
                model: clipKeyRow.recording ? [] : (Config.options.gameLauncher.clipKeyLabel || "`").split("+")
                delegate: KeyChip {
                    required property string modelData
                    key: modelData
                }
            }
            RippleButtonWithIcon {
                materialIcon: clipKeyRow.recording ? "close" : "edit"
                mainText: clipKeyRow.recording ? Translation.tr("Cancel") : Translation.tr("Change")
                // On release, and the button never takes the keyboard: otherwise the click's release moved focus
                // to it, the catcher lost focus, and recording only lasted while the button was held
                focusPolicy: Qt.NoFocus
                releaseAction: () => {
                    if (clipKeyRow.recording) { clipKeyRow.recording = false; return; }
                    clipKeyRow.recording = true;
                    keyCatcher.forceActiveFocus();
                }
            }
            RippleButtonWithIcon {
                visible: !clipKeyRow.isDefault && !clipKeyRow.recording
                focusPolicy: Qt.NoFocus
                materialIcon: "restart_alt"
                mainText: Translation.tr("Reset")
                downAction: () => {
                    Config.options.gameLauncher.clipKey = "grave";
                    Config.options.gameLauncher.clipKeyLabel = "`";
                }
            }
            Item {
                id: keyCatcher
                parent: clipKeyRow // Not in the row of buttons: its gap left Change short of the row's end
                width: 0; height: 0
                onActiveFocusChanged: if (!activeFocus) clipKeyRow.recording = false
                readonly property var named: ({
                    [Qt.Key_Print]: ["Print", "Print"], [Qt.Key_Insert]: ["Insert", "Insert"], [Qt.Key_Delete]: ["Delete", "Delete"],
                    [Qt.Key_Home]: ["Home", "Home"], [Qt.Key_End]: ["End", "End"], [Qt.Key_PageUp]: ["Page_Up", "PgUp"],
                    [Qt.Key_PageDown]: ["Page_Down", "PgDn"], [Qt.Key_Pause]: ["Pause", "Pause"], [Qt.Key_ScrollLock]: ["Scroll_Lock", "ScrLk"],
                    [Qt.Key_Space]: ["space", "Space"], [Qt.Key_Tab]: ["Tab", "Tab"], [Qt.Key_Return]: ["Return", "Enter"],
                    [Qt.Key_Enter]: ["KP_Enter", "Num Enter"], [Qt.Key_Backspace]: ["BackSpace", "Backspace"], [Qt.Key_Menu]: ["Menu", "Menu"],
                    [Qt.Key_Left]: ["Left", "←"], [Qt.Key_Right]: ["Right", "→"], [Qt.Key_Up]: ["Up", "↑"], [Qt.Key_Down]: ["Down", "↓"],
                })
                readonly property var symbols: ({ "`": "grave", "-": "minus", "=": "equal", "[": "bracketleft", "]": "bracketright",
                    "\\": "backslash", ";": "semicolon", "'": "apostrophe", ",": "comma", ".": "period", "/": "slash" })
                readonly property var modifierKeys: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_Super_L,
                    Qt.Key_Super_R, Qt.Key_AltGr, Qt.Key_CapsLock, Qt.Key_NumLock, Qt.Key_Hyper_L, Qt.Key_Hyper_R]
                Keys.onPressed: event => {
                    event.accepted = true;
                    if (!clipKeyRow.recording || modifierKeys.includes(event.key)) return; // Wait for the key itself
                    const m = event.modifiers;
                    if (event.key === Qt.Key_Escape && m === Qt.NoModifier) { clipKeyRow.recording = false; return; }
                    const mods = [], modLabels = [];
                    if (m & Qt.MetaModifier) { mods.push("SUPER"); modLabels.push("Super"); }
                    if (m & Qt.ControlModifier) { mods.push("CTRL"); modLabels.push("Ctrl"); }
                    if (m & Qt.AltModifier) { mods.push("ALT"); modLabels.push("Alt"); }
                    if (m & Qt.ShiftModifier) { mods.push("SHIFT"); modLabels.push("Shift"); }
                    let name = "", label = "";
                    const k = event.key;
                    if (k >= Qt.Key_F1 && k <= Qt.Key_F35) { name = `F${k - Qt.Key_F1 + 1}`; label = name; }
                    else if (named[k]) { [name, label] = named[k]; }
                    else if (k >= 0x30 && k <= 0x39 || k >= 0x41 && k <= 0x5a) { // Digits, letters (the layout's)
                        label = String.fromCharCode(k); name = label.toLowerCase();
                    } else if (k > 0x20 && k < 0x7f && symbols[String.fromCharCode(k)]) {
                        label = String.fromCharCode(k); name = symbols[label];
                    } else if (event.nativeScanCode > 0) { // No name to use (Shift with a symbol key…): the physical key
                        name = `code:${event.nativeScanCode}`;
                        label = event.text && event.text.trim() !== "" ? event.text : Translation.tr("key %1").arg(event.nativeScanCode);
                    } else return;
                    Config.options.gameLauncher.clipKey = [...mods, name].join(" + ");
                    Config.options.gameLauncher.clipKeyLabel = [...modLabels, label].join("+");
                    clipKeyRow.recording = false;
                }
            }
        }
        // What else the save key does: another shortcut on the same keys (Hyprland's binds, read live), or a key
        // games use. It passes through, so in a game it would also save a clip every time it's pressed
        Item {
            id: clipKeyCheck
            Layout.fillWidth: true
            visible: Config.options.gameLauncher.clipsEnabled && message !== ""
            implicitHeight: visible ? warnRow.implicitHeight + 4 : 0
            readonly property string combo: Config.options.gameLauncher.clipKey || "grave"
            property var binds: []
            readonly property var parsed: { // { mask, key } as Hyprland reports binds
                const bits = { SUPER: 64, CTRL: 4, ALT: 8, SHIFT: 1 };
                const parts = combo.split("+").map(p => p.trim());
                const key = parts.pop();
                return { mask: parts.reduce((m, p) => m | (bits[p.toUpperCase()] ?? 0), 0), key: key.toLowerCase() };
            }
            readonly property var clashes: binds.filter(b => b.modmask === parsed.mask && (b.key ?? "").toLowerCase() === parsed.key
                && !(b.description ?? "").startsWith("Shell: Save gameplay clip"))
                // "Shell: Toggle overview" → "Toggle overview"; the same action bound twice (press and release) once
                .map(b => (b.description ?? "").replace(/^\[hidden\]\s*/, "").replace(/^[A-Za-z]+:\s*/, "") || b.dispatcher)
                .filter((d, i, all) => all.indexOf(d) === i)
            // Keys a game is likely to use on their own (no modifier)
            readonly property string gameKeyNote: {
                if (parsed.mask !== 0) return "";
                const k = parsed.key;
                if (/^[a-z0-9]$/.test(k) || ["space", "tab", "return", "backspace", "left", "right", "up", "down", "shift_l", "control_l"].includes(k))
                    return Translation.tr("Games use this key: every press in a game would also save a clip. A key with Super, or an F key, is safer");
                return "";
            }
            readonly property string message: clashes.length > 0
                ? Translation.tr("Also does: %1").arg(clashes.join(", ")) : gameKeyNote
            Process {
                id: bindsReader
                command: ["hyprctl", "binds", "-j"]
                running: true
                stdout: StdioCollector {
                    onStreamFinished: { try { clipKeyCheck.binds = JSON.parse(text); } catch (e) { clipKeyCheck.binds = []; } }
                }
            }
            onComboChanged: { bindsReader.running = false; bindsReader.running = true; } // After a change, as Hyprland has it now
            RowLayout {
                id: warnRow
                anchors { left: parent.left; right: parent.right; leftMargin: 6 }
                spacing: 8
                MaterialSymbol {
                    Layout.alignment: Qt.AlignTop
                    text: "warning"; iconSize: 18
                    color: Appearance.colors.colError
                }
                StyledText {
                    Layout.fillWidth: true
                    text: clipKeyCheck.message
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
            }
        }
        ConfigChoiceRow {
            visible: Config.options.gameLauncher.clipsEnabled
            text: Translation.tr("Clip length")
            description: Translation.tr("Up to %1 a clip on your screen, held in memory while you play")
                .arg(page.size(FrameRates.largestClipKbps * 1000 / 8 * Config.options.gameLauncher.clipSeconds))
            option: "gameLauncher.clipSeconds"
            options: [
                { displayName: Translation.tr("30 s"), value: 30 },
                { displayName: Translation.tr("1 min"), value: 60 },
                { displayName: Translation.tr("2 min"), value: 120 },
                { displayName: Translation.tr("5 min"), value: 300 }
            ]
        }
        ConfigChoiceRow {
            visible: Config.options.gameLauncher.clipsEnabled
            text: Translation.tr("Clip quality")
            description: Translation.tr("From the next game")
            option: "gameLauncher.clipQuality"
            options: [
                { displayName: Translation.tr("Smaller"), value: "small" },
                { displayName: Translation.tr("Normal"), value: "normal" },
                { displayName: Translation.tr("Best"), value: "best" }
            ]
        }
        ConfigSwitch {
            text: Translation.tr("Include my mic")
            visible: Config.options.gameLauncher.clipsEnabled
            option: "gameLauncher.clipMic"
            tooltip: Translation.tr("From the next game")
        }
    }
}
