import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A settings row with a few choices on the right, as wide as they are (stretched to 260 they left dead space), and as
 * wide as the others in its section (the widest one's, its choices spread over it). `option` and `options`
 * as ConfigSelectionArray's, or `currentValue` and `onSelected` for choices that aren't one option's values.
 */
SettingRow {
    id: root
    property alias option: choices.option
    property alias options: choices.options
    property alias currentValue: choices.currentValue
    signal selected(var newValue)
    readonly property bool sectionChoices: true // Found by the others in its section, to match their widths
    readonly property real naturalWidth: choices.tightWidth
    ConfigSelectionArray {
        id: choices
        onSelected: newValue => root.selected(newValue)
        Layout.fillWidth: false
        minimumWidth: Math.max(0, ...(root.parent?.children ?? []).filter(c => c.sectionChoices).map(c => c.naturalWidth))
    }
}
