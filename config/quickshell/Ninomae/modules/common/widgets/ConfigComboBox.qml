import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A settings row with a dropdown: a card of its own, the name and the line about it on the left, the menu on the
 * right, a lit chip like the row's text boxes. `description` (or else `tooltip`) is the line under the name. See StyledComboBox.
 */
SettingRow {
    id: root
    property alias options: comboBox.options
    property alias currentValue: comboBox.value
    property alias fallbackText: comboBox.fallbackText
    property alias icon: comboBox.icon // What it sets, on the chip
    signal selected(var newValue)
    StyledComboBox {
        id: comboBox
        Layout.fillWidth: false
        // Fits its text: the whole controls' column (260) was mostly empty. Inset (O2): the column, as the sliders
        minimumWidth: inset ? 260 : 160
        lit: true
        onSelected: newValue => root.selected(newValue)
    }
}
