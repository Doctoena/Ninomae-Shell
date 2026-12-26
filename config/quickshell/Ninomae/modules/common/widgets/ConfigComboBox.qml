import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A settings row with a dropdown: a card of its own, the name and the line about it on the left, the menu on the
 * right, a lit chip like the row's text boxes. `description` (or else `tooltip`) is the line under the name. See StyledComboBox.
 * The drop-downs of a section are one width, the widest one's (each on its own fits its options).
 */
SettingRow {
    id: root
    property alias options: comboBox.options
    property alias currentValue: comboBox.value
    property alias fallbackText: comboBox.fallbackText
    property alias icon: comboBox.icon // What it sets, on the chip
    property alias available: comboBox.enabled // Off: the choice is dimmed, the line about it stays readable (why)
    signal selected(var newValue)
    readonly property bool sectionDropDown: true // Found by the others in its section, to match their widths
    readonly property real naturalWidth: comboBox.naturalWidth
    StyledComboBox {
        id: comboBox
        Layout.fillWidth: false
        minimumWidth: Math.max(0, ...(root.parent?.children ?? []).filter(c => c.sectionDropDown).map(c => c.naturalWidth))
        lit: true
        opacity: enabled ? 1 : Appearance.fadeOff
        onSelected: newValue => root.selected(newValue)
    }
}
