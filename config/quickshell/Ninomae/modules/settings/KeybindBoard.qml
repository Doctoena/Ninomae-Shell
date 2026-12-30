pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Your keyboard with the shortcuts on it (Settings → Keybinds), printed as your layout prints it. The choices over it
 * say which keys are held, and the keys that do something then are lit. A click on one shows what it does, to change
 * there, and a free one can take a shortcut of your own. While you record a shortcut it follows the keys you hold.
 */
ColumnLayout {
    id: root
    required property var owner // KeybindsConfig: the listening
    property int heldSet: 0 // Which of `layers`
    property string picked: "" // The key clicked, by its label in capitals
    spacing: 12
    onHeldSetChanged: picked = ""

    readonly property var layers: [["Super"], ["Super", "Shift"], ["Super", "Ctrl"], ["Super", "Alt"], null] // null: any others
    readonly property bool following: owner.capturing !== "" && owner.previewKeys.length > 0
    readonly property var held: { // The modifiers lit
        if (following) return owner.previewKeys.filter(k => ["Super", "Ctrl", "Alt", "Shift"].includes(k));
        return layers[heldSet] ?? (pickedUses.length === 1 ? pickedUses[0].combo.mods : []);
    }
    readonly property var uses: { // Key → what it does with those held: [{ part, combo, icon }]
        const same = mods => {
            const now = mods.join(" ");
            if (root.following) return now === root.owner.previewKeys.filter(k => ["Super", "Ctrl", "Alt", "Shift"].includes(k)).join(" ");
            return root.heldSet < 4 ? now === root.layers[root.heldSet].join(" ") : !root.layers.some(l => l && l.join(" ") === now);
        };
        const out = {};
        for (const group of KeybindInfo.all)
            for (const row of group.rows)
                for (const part of row.parts.filter(p => !p.off))
                    for (const combo of part.combos) {
                        if (!same(combo.mods)) continue;
                        const key = HyprlandKeybinds.label(combo.key).toUpperCase();
                        if (!out[key]) out[key] = [];
                        out[key].push({ part: part, combo: combo });
                    }
        return out;
    }
    function usesOf(id, code) { return (code >= 10 && code <= 19 ? root.uses["1–0"] : undefined) ?? root.uses[id] ?? []; }
    readonly property var pickedKey: { // The clicked key as the board has it
        for (const row of root.board) for (const key of row.keys) if (key.id === root.picked && root.picked !== "") return key;
        return null;
    }
    readonly property var pickedUses: pickedKey ? usesOf(pickedKey.id, pickedKey.code) : []

    // ── The keys ──
    // A US keyboard, or the European shape: a key more beside the left Shift, and Enter two rows tall
    readonly property bool european: KeyboardLayout.layout !== "us" && KeyboardLayout.labels["94"] !== undefined
    readonly property real units: 18.3 // The board's width, in keys
    readonly property var board: {
        const typed = (from, count) => Array.from({ length: count }, (_, i) => root.typedKey(from + i));
        const named = (key, text, width) => ({ id: HyprlandKeybinds.label(key).toUpperCase(), key: key, text: text, width: width ?? 1, code: 0 });
        const mod = (name, width) => ({ id: "", mod: name, text: name, width: width, code: 0 });
        const plain = (text, width) => ({ id: "", text: text, width: width, code: 0 });
        const gap = width => ({ id: "", gap: true, text: "", width: width, code: 0 });
        const f = (from, count) => Array.from({ length: count }, (_, i) => named("F" + (from + i), "F" + (from + i)));
        const wide = Object.assign(root.typedKey(51), { width: 1.5 });
        const rows = [
            [named("Escape", "Esc"), gap(1), ...f(1, 4), gap(0.5), ...f(5, 4), gap(0.5), ...f(9, 4), gap(0.3), named("Print", "Prt"), named("Scroll_Lock", "Scr"), named("Pause", "Pau")],
            [root.typedKey(49), ...typed(10, 12), named("BackSpace", "Back", 2), gap(0.3), named("Insert", "Ins"), named("Home", "Home"), named("Prior", "PgUp")],
            [named("Tab", "Tab", 1.5), ...typed(24, 12), ...(root.european ? [gap(0.25), Object.assign(named("Return", "Enter", 1.25), { tall: true })] : [wide]),
                gap(0.3), named("Delete", "Del"), named("End", "End"), named("Next", "PgDn")],
            [plain("Caps", 1.75), ...typed(38, 11), ...(root.european ? [root.typedKey(51)] : [named("Return", "Enter", 2.25)])],
            [mod("Shift", root.european ? 1.25 : 2.25), ...(root.european ? [root.typedKey(94)] : []), ...typed(52, 10), mod("Shift", 2.75), gap(1.3), named("Up", "↑")],
            [mod("Ctrl", 1.25), mod("Super", 1.25), mod("Alt", 1.25), named("Space", "Space", 6.25), mod("Alt", 1.25), mod("Super", 1.25), plain("Menu", 1.25), mod("Ctrl", 1.25),
                gap(0.3), named("Left", "←"), named("Down", "↓"), named("Right", "→")]
        ];
        return rows.map(keys => {
            let x = 0;
            for (const key of keys) {
                key.x = x;
                x += key.width;
            }
            return { keys: keys };
        });
    }
    function typedKey(code) {
        const text = KeyboardLayout.printed(code);
        return { id: text.toUpperCase(), text: text, width: 1, code: code, key: "" };
    }
    function hold(mod) { // A click on a modifier: the layer with it, or back to Super alone
        const wanted = root.layers.findIndex(l => l && l.length === 2 && l[1] === mod);
        root.heldSet = mod === "Super" || root.heldSet === wanted ? 0 : wanted;
    }

    // ── What's held, and the clicked key ──
    GridLayout {
        Layout.fillWidth: true
        columns: width >= 1150 ? 2 : 1
        columnSpacing: 24
        rowSpacing: 8
        ConfigSelectionArray {
            Layout.fillWidth: false
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: columnsBeside ? 4 : 0 // Level with the line beside it
            readonly property bool columnsBeside: root.width >= 1150
            currentValue: root.following ? root.layers.findIndex(l => l && l.join(" ") === root.held.join(" ")) : root.heldSet
            onSelected: value => root.heldSet = value
            options: [
                { displayName: "Super", value: 0 },
                { displayName: "Super Shift", value: 1 },
                { displayName: "Super Ctrl", value: 2 },
                { displayName: "Super Alt", value: 3 },
                { displayName: Translation.tr("The rest"), value: 4 }
            ]
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 38
            Layout.alignment: Qt.AlignVCenter
            spacing: 4
            Repeater {
                model: root.pickedUses
                KeybindLine {
                    required property var modelData
                    Layout.fillWidth: true
                    owner: root.owner
                    part: modelData.part
                }
            }
            RowLayout {
                visible: root.pickedUses.length === 0
                Layout.fillWidth: true
                spacing: 10
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: root.width >= 1150 ? Text.AlignRight : Text.AlignLeft
                    elide: Text.ElideRight
                    text: root.pickedKey ? Translation.tr("%1 is free").arg([...(root.layers[root.heldSet] ?? []), root.pickedKey.text].join(" "))
                        : Translation.tr("Click a key, or a shortcut below, to change it")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtextGlass
                }
                RippleButtonWithIcon { // A key on its own would go off while you type: the F keys only
                    visible: root.pickedKey !== null && (root.heldSet < 4 || /^(F\d+|PRINT)$/.test(root.pickedKey.id))
                    materialIcon: "add"
                    mainText: Translation.tr("Add a shortcut")
                    onClicked: {
                        root.owner.addOn(root.layers[root.heldSet] ?? [], root.pickedKey.key || KeyboardLayout.hyprKey(root.pickedKey.code));
                        root.picked = "";
                    }
                }
            }
        }
    }

    Item {
        id: deck
        readonly property real unit: Math.min(62, width / root.units)
        readonly property real inset: (width - root.units * unit) / 2
        Layout.fillWidth: true
        implicitHeight: 6 * unit
        Repeater {
            model: root.board
            Item {
                id: boardRow
                required property var modelData
                required property int index
                Repeater {
                    model: boardRow.modelData.keys
                    Rectangle {
                        id: cap
                        required property var modelData
                        readonly property var uses: root.usesOf(modelData.id, modelData.code)
                        readonly property bool used: uses.length > 0
                        readonly property bool lit: modelData.mod !== undefined && root.held.includes(modelData.mod)
                        readonly property bool clickable: modelData.id !== "" || modelData.mod !== undefined
                        visible: !modelData.gap
                        x: deck.inset + modelData.x * deck.unit + 2
                        y: boardRow.index * deck.unit + 2
                        width: modelData.width * deck.unit - 4
                        height: (modelData.tall ? 2 : 1) * deck.unit - 4
                        radius: 9
                        color: lit ? Appearance.colors.colPrimary
                            : used ? (capArea.containsMouse ? Appearance.colors.colLayer3AccentHover : Appearance.colors.colLayer3Accent)
                            : Appearance.ink(capArea.containsMouse ? 0.08 : 0.035)
                        border {
                            width: root.picked !== "" && root.picked === modelData.id ? 2 : 0
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            x: deck.unit * 0.13
                            y: deck.unit * 0.08
                            text: cap.modelData.text
                            font.pixelSize: Math.min(Appearance.font.pixelSize.smaller, deck.unit * 0.27)
                            font.weight: cap.used || cap.lit ? Font.DemiBold : Font.Normal
                            color: cap.lit ? Appearance.colors.colOnPrimary : cap.used ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
                            opacity: cap.used || cap.lit ? 1 : Appearance.fadePast
                        }
                        KeybindIcon {
                            visible: cap.used
                            anchors { right: parent.right; bottom: parent.bottom; margins: deck.unit * 0.1 }
                            symbol: cap.uses[0]?.part.icon ?? ""
                            picture: cap.uses[0]?.part.picture ?? ""
                            size: Math.round(deck.unit * 0.35)
                        }
                        MouseArea {
                            id: capArea
                            anchors.fill: parent
                            enabled: cap.clickable && root.owner.capturing === ""
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (cap.modelData.mod) root.hold(cap.modelData.mod);
                                else root.picked = root.picked === cap.modelData.id ? "" : cap.modelData.id;
                            }
                        }
                        Loader { // What it does, on hover: made for the key pointed at alone
                            active: cap.used && capArea.containsMouse
                            anchors.fill: parent
                            sourceComponent: Item {
                                StyledToolTip {
                                    text: cap.uses.map(use => use.part.name).join(", ")
                                    extraVisibleCondition: capArea.containsMouse
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
