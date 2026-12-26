import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * A shortcut's keys as chips on one flat piece (Settings → Keybinds). Combinations that hold the same keys show them
 * once: Super ← ↑ ↓ →. `parts` as KeybindInfo has them. A dot on the corner: you've changed them.
 */
Rectangle {
    id: root
    property var parts: []
    readonly property var chips: { // { key }, or { word } for the "or" between two ways to do the same thing
        const out = [];
        let held = null;
        const on = root.parts.filter(part => !part.off);
        for (const part of on.length > 0 ? on : root.parts) {
            part.combos.forEach((combo, i) => {
                const mods = combo.mods.filter(m => m !== combo.key).join(" ");
                if (i > 0) out.push({ word: Translation.tr("or") });
                else if (held !== null && held !== mods) out.push({ word: "·" });
                if (held !== mods) for (const mod of combo.mods) out.push({ key: mod });
                out.push({ key: combo.key });
                held = mods;
            });
        }
        return out.filter(chip => chip.key !== "Super_L" && chip.key !== "Super_R");
    }
    implicitWidth: chipRow.implicitWidth + 12
    implicitHeight: 32
    radius: 10
    color: Appearance.ink(0.05)
    visible: chips.length > 0
    Rectangle {
        visible: root.parts.some(part => part.changed)
        anchors { right: parent.right; top: parent.top; margins: -2 }
        width: 8
        height: 8
        radius: 4
        color: Appearance.colors.colPrimary
    }
    Row {
        id: chipRow
        anchors.centerIn: parent
        spacing: 4
        Repeater {
            model: root.chips
            Row {
                id: chip
                required property var modelData
                anchors.verticalCenter: parent?.verticalCenter
                StyledText {
                    visible: chip.modelData.word !== undefined
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.modelData.word ?? ""
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
                KeyChip {
                    visible: chip.modelData.key !== undefined
                    key: visible ? HyprlandKeybinds.chipText(chip.modelData.key) : ""
                    symbol: visible ? HyprlandKeybinds.chipIcon(chip.modelData.key) : ""
                }
            }
        }
    }
}
