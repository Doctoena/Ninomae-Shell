pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * One shortcut with what you can do to it (Settings → Keybinds): its name and keys, then Change (which listens for the
 * new ones), turn off, put back. Your own can be removed. `alone`: right under its own row, so without name and keys. The page (`owner`) does the listening.
 */
ColumnLayout {
    id: root
    required property var owner
    required property var part // { description, name, icon, combos }
    property bool alone: false
    readonly property bool recording: owner.capturing === part.description
    readonly property bool custom: part.description.startsWith(KeybindOverrides.own)
    readonly property bool clipKey: part.description === KeybindInfo.clip
    readonly property string why: { // Why its keys can't be changed here
        if (clipKey || part.off || owner.editable(part)) return "";
        return part.combos.some(c => c.key.startsWith("mouse")) ? Translation.tr("Always the mouse") : Translation.tr("Always the number keys");
    }
    readonly property string offIcon: custom ? "delete" : "block"
    readonly property string offName: custom ? Translation.tr("Remove") : Translation.tr("Turn off")
    function off() {
        root.owner.stopCapture();
        if (root.custom) KeybindOverrides.removeShortcut(KeybindOverrides.indexOf(root.part.description));
        else KeybindOverrides.assign({ [root.part.description]: false });
    }
    spacing: 4
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        KeybindIcon {
            visible: !root.alone
            symbol: root.part.icon
            picture: root.part.picture ?? ""
        }
        KeybindPreview {
            Layout.leftMargin: 2
            visible: root.recording && root.alone
            owner: root.owner
        }
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: root.alone ? 2 : 0
            elide: Text.ElideRight
            text: !root.alone ? root.part.name
                : root.recording ? ""
                : root.part.off ? Translation.tr("Turned off")
                : root.clipKey ? Translation.tr("Its key is set with the rest of clips")
                : root.why || Translation.tr("Change its keys, or turn it off")
            color: Appearance.colors.colOnLayer1
        }
        KeybindKeys {
            visible: !root.recording && !root.alone && chips.length > 0
            opacity: root.part.off ? Appearance.fadeOff : 1
            parts: [root.part]
        }
        KeybindPreview {
            visible: root.recording && !root.alone
            owner: root.owner
        }
        StyledText {
            visible: root.why !== "" && !root.alone
            text: root.why
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtextGlass
        }
        RippleButtonWithIcon {
            visible: root.clipKey
            materialIcon: "arrow_forward"
            mainText: Translation.tr("Set in Captures")
            onClicked: root.owner.openCaptures()
        }
        RippleButtonWithIcon {
            visible: root.part.off && !root.recording
            materialIcon: "undo"
            mainText: Translation.tr("Turn back on")
            onClicked: root.owner.bringBack(root.part.description, false)
        }
        RippleButtonWithIcon {
            visible: root.recording || (!root.clipKey && !root.part.off && root.why === "")
            materialIcon: root.recording ? "close" : "edit"
            mainText: root.recording ? Translation.tr("Cancel") : Translation.tr("Change")
            onClicked: root.recording ? root.owner.stopCapture() : root.owner.startCapture(root.part.description)
        }
        RuleAction {
            visible: root.part.changed
            symbol: "undo"
            lit: true
            tip: Translation.tr("Back to the original keys")
            onClicked: root.owner.bringBack(root.part.description, true)
        }
        RuleAction {
            visible: !root.clipKey && !root.alone && !root.part.off
            symbol: root.offIcon
            lit: true
            tip: root.offName
            onClicked: root.off()
        }
        RippleButtonWithIcon {
            visible: !root.clipKey && root.alone && !root.part.off
            materialIcon: root.offIcon
            mainText: root.offName
            onClicked: root.off()
        }
    }
    RowLayout { // Why the keys pressed weren't taken, and what to do about it
        Layout.fillWidth: true
        Layout.leftMargin: root.alone ? 2 : 0
        visible: root.recording && root.owner.captureMessage !== ""
        spacing: 10
        StyledText {
            Layout.fillWidth: true
            Layout.maximumWidth: Math.ceil(implicitWidth)
            wrapMode: Text.Wrap
            text: root.owner.captureMessage
            font.pixelSize: Appearance.font.pixelSize.small
            color: root.owner.taken?.movable ? Appearance.colors.colOnLayer1 : Appearance.colors.colError
        }
        RippleButtonWithIcon {
            visible: root.owner.canSwap
            materialIcon: "swap_horiz"
            mainText: Translation.tr("Swap them")
            onClicked: root.owner.swap()
        }
        RippleButtonWithIcon {
            visible: root.owner.taken?.movable === true
            materialIcon: "check"
            mainText: Translation.tr("Use them here")
            onClicked: root.owner.takeOver()
            StyledToolTip { text: Translation.tr("“%1” turns off").arg(root.owner.taken?.name ?? "") }
        }
        Item { Layout.fillWidth: true }
    }
}
