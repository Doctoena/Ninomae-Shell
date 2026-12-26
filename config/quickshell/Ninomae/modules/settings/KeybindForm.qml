import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/** One of your own shortcuts: what it opens (KeybindTarget), its name and its keys (Settings → Keybinds). A new one, or your own that's open. */
Item {
    id: root
    required property var owner // KeybindsConfig, which keeps what's typed
    readonly property bool fresh: owner.formIndex < 0
    readonly property bool off: !fresh && KeybindOverrides.added[owner.formIndex]?.off === true
    Layout.fillWidth: true
    implicitHeight: rows.implicitHeight
    ColumnLayout {
        id: rows
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: 0
        KeybindTarget {
            Layout.fillWidth: true
            Layout.margins: 12
            owner: root.owner
        }
        SettingRow {
            text: Translation.tr("Name")
            description: Translation.tr("What it's called on this page")
            ChipField {
                icon: "label"
                Layout.preferredWidth: 300
                text: root.owner.newName
                onTextEdited: {
                    root.owner.newName = text.replace(/\n/g, "");
                    root.owner.ownName = root.owner.newName.trim() !== ""; // Emptied: named after what it opens again
                }
            }
        }
        SettingRow {
            id: keysRow
            readonly property bool recording: root.owner.capturing === "add"
            readonly property var taken: root.owner.newTaken
            text: Translation.tr("Keys")
            description: recording ? root.owner.captureMessage
                : !taken ? ""
                : root.owner.newTakes ? Translation.tr("“%1” had them, and turns off").arg(taken.name)
                : Translation.tr("These are “%1” now").arg(taken.name)
            KeybindPreview {
                visible: keysRow.recording
                owner: root.owner
            }
            KeybindKeys {
                visible: !keysRow.recording && root.owner.newKeys !== null
                parts: root.owner.newKeys ? [{ combos: [{ mods: root.owner.newKeys.mods.map(m => m[0] + m.slice(1).toLowerCase()), key: root.owner.newKeys.key }] }] : []
            }
            RippleButtonWithIcon {
                visible: !keysRow.recording && keysRow.taken?.movable === true && !root.owner.newTakes
                materialIcon: "check"
                mainText: Translation.tr("Use them here")
                onClicked: root.owner.newTakes = true
            }
            RippleButtonWithIcon {
                materialIcon: keysRow.recording ? "close" : "keyboard"
                mainText: keysRow.recording ? Translation.tr("Cancel") : root.owner.newKeys ? Translation.tr("Change") : Translation.tr("Record")
                onClicked: keysRow.recording ? root.owner.stopCapture() : root.owner.startCapture("add")
            }
        }
        SettingsCard {
            verticalPadding: 12
            RowLayout {
                spacing: 8
                RippleButtonWithIcon {
                    enabled: root.owner.newTarget !== null && root.owner.newKeys !== null && root.owner.capturing === ""
                        && (root.owner.newTaken === null || root.owner.newTakes)
                    opacity: enabled ? 1 : Appearance.fadeOff
                    materialIcon: "check"
                    mainText: root.fresh ? Translation.tr("Add") : root.off ? Translation.tr("Save and turn on") : Translation.tr("Save")
                    onClicked: root.owner.saveForm()
                }
                RippleButtonWithIcon {
                    materialIcon: "close"
                    mainText: Translation.tr("Cancel")
                    onClicked: root.owner.closeForm()
                }
                RippleButtonWithIcon {
                    visible: !root.fresh
                    materialIcon: "delete"
                    mainText: Translation.tr("Remove")
                    onClicked: {
                        const index = root.owner.formIndex;
                        root.owner.closeForm();
                        KeybindOverrides.removeShortcut(index);
                    }
                }
            }
        }
    }
    InsetHairlines { rows: rows }
}
