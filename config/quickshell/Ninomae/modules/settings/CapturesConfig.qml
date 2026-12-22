import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
// Settings → Captures: screenshots (where they're saved), recordings, clips while a game runs and backing both up to Immich
ContentPage {
    Component.onCompleted: KeyringStorage.fetchKeyringData() // Immich's address and key are in the keyring
    ContentSection {
        title: Translation.tr("Screenshots")
        icon: "screenshot_region"
        spacing: 10
        ConfigSwitch {
            text: Translation.tr("Also save them to a folder")
            option: "regionSelector.save"
            tooltip: Translation.tr("They're always copied to the clipboard")
        }
        SettingRow {
            visible: Config.options.regionSelector.save
            text: Translation.tr("Folder")
            description: Translation.tr("Where screenshots are saved")
            ChipField {
                icon: "folder"
                Layout.preferredWidth: 320
                text: Config.options.regionSelector.saveDir
                onTextChanged: Config.options.regionSelector.saveDir = text
            }
            RippleButtonWithIcon {
                materialIcon: "folder_open"
                mainText: Translation.tr("Open")
                onClicked: Qt.openUrlExternally(`file://${Config.expandHome(Config.options.regionSelector.saveDir)}`)
            }
        }
    }
    ContentSection {
        title: Translation.tr("Recordings")
        icon: "radio_button_checked"
        spacing: 10
        SettingRow {
            text: Translation.tr("Folder")
            description: Translation.tr("Where screen recordings are saved")
            ChipField {
                icon: "folder"
                Layout.preferredWidth: 320
                text: Config.options.recorder.folder
                onTextChanged: Config.options.recorder.folder = text
            }
            RippleButtonWithIcon {
                materialIcon: "folder_open"
                mainText: Translation.tr("Open")
                onClicked: Qt.openUrlExternally(`file://${Config.expandHome(Config.options.recorder.folder)}`)
            }
        }
        ConfigSpinBox {
            text: Translation.tr("Count before it starts")
            description: Translation.tr("Seconds to get ready after you press Start, 0 for none")
            option: "recorder.countdown"
            from: 0
            to: 60
            suffix: "s"
        }
        ConfigComboBox {
            text: Translation.tr("Frame rate")
            description: ScreenRecorder.fpsLine(Config.options.recorder.fps)
            icon: "speed"
            options: ScreenRecorder.frameRates
            currentValue: Config.options.recorder.fps
            fallbackText: Translation.tr("%1 fps").arg(Config.options.recorder.fps)
            onSelected: v => Config.options.recorder.fps = v
        }
        ConfigSwitch {
            text: Translation.tr("Show the pointer")
            option: "recorder.cursor"
        }
    }
    ContentSection {
        title: Translation.tr("Clips")
        icon: "videocam"
        spacing: 10
        ConfigSwitch {
            text: Translation.tr("Record clips while playing")
            option: "gameLauncher.clipsEnabled"
            tooltip: Translation.tr("While a game runs, the last moments are kept in memory. Press %1 to save them to %2. Nothing records outside games")
                .arg(Config.options.gameLauncher.clipKeyLabel || "`").arg(Config.options.gameLauncher.clipsFolder)
        }
        ConfigSwitch {
            text: Translation.tr("Include my mic")
            visible: Config.options.gameLauncher.clipsEnabled
            option: "gameLauncher.clipMic"
            tooltip: Translation.tr("Your voice mixed in with the game and voice chat. Applies from the next game")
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
            tooltip: recording ? "" : Translation.tr("Saves the clip while a game runs. It still types normally everywhere")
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
            description: Translation.tr("How much of what just happened a clip keeps")
            option: "gameLauncher.clipSeconds"
            options: [
                { displayName: Translation.tr("30 s"), value: 30 },
                { displayName: Translation.tr("1 min"), value: 60 },
                { displayName: Translation.tr("2 min"), value: 120 },
                { displayName: Translation.tr("5 min"), value: 300 }
            ]
        }
    }
    ContentSection {
        title: Translation.tr("Immich backup")
        icon: "cloud_upload"
        spacing: 10
        ConfigSwitch {
            text: Translation.tr("Back up to Immich")
            option: "gameLauncher.immichEnabled"
            tooltip: Translation.tr("A cloud button on a game's screenshots and clips uploads them to your own Immich server, in an album named after the game")
        }
        ContentSubsection {
            title: Translation.tr("Immich server")
            visible: Config.options.gameLauncher.immichEnabled
            SettingRow {
                text: Translation.tr("Address")
                description: Translation.tr("Your Immich server, like https://photos.example.com")
                SecretChip { // In the keyring too: it's your server's address, kept out of the dotfiles
                    secret: false
                    icon: "link"
                    enabled: KeyringStorage.loaded
                    placeholderText: "https://"
                    text: KeyringStorage.get("gameLauncher", "immichUrl") || Config.options.gameLauncher.immichUrl
                    onEditingFinished: if (text.trim() !== KeyringStorage.get("gameLauncher", "immichUrl")) {
                        immichUrlSaved.pending = true;
                        KeyringStorage.set("gameLauncher", "immichUrl", text.trim());
                        Config.options.gameLauncher.immichUrl = "";
                    }
                }
            }
            Connections { // The Zen theme styles Immich on this server: once it's in the keyring, it puts the address in the profiles' copy
                id: immichUrlSaved
                property bool pending: false
                target: KeyringStorage
                function onSaved(ok) {
                    if (!immichUrlSaved.pending) return;
                    immichUrlSaved.pending = false;
                    if (ok) Quickshell.execDetached(["bash", "-c", 'bash "$(realpath "$0")/../../../themes/zen/apply-theme.sh"', Quickshell.shellDir]);
                }
            }
            SettingRow {
                text: Translation.tr("API key")
                description: Translation.tr("Made in Immich → Account Settings → API Keys")
                tooltip: Translation.tr("Give it asset.upload, asset.read, asset.view, asset.download, album.read, album.create and albumAsset.create. The address and key are kept in your system keyring")
                SecretChip { // Hidden until shown: they're personal credentials
                    enabled: KeyringStorage.loaded
                    placeholderText: Translation.tr("Paste your key")
                    text: KeyringStorage.get("gameLauncher", "immichApiKey")
                    onEditingFinished: if (text.trim() !== KeyringStorage.get("gameLauncher", "immichApiKey"))
                        KeyringStorage.set("gameLauncher", "immichApiKey", text.trim())
                }
            }
        }
    }
}
