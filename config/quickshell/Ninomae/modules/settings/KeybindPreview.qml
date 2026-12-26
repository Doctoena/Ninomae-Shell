import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/** While a shortcut is being recorded (Settings → Keybinds): the keys held so far, or what to do when none are. */
Row {
    id: root
    required property var owner
    spacing: 4
    StyledText {
        visible: root.owner.previewKeys.length === 0
        text: Translation.tr("Press the new shortcut. Esc cancels.")
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colPrimary
    }
    Repeater {
        model: root.owner.previewKeys
        KeyChip {
            required property string modelData
            key: HyprlandKeybinds.chipText(modelData)
            symbol: HyprlandKeybinds.chipIcon(modelData)
        }
    }
}
