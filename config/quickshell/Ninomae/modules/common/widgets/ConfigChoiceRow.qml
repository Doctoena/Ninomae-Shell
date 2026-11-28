import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A settings row with a few choices on the right, at least the controls' column wide (260). `option` and `options`
 * as ConfigSelectionArray's.
 */
SettingRow {
    id: root
    property alias option: choices.option
    property alias options: choices.options
    ConfigSelectionArray {
        id: choices
        Layout.fillWidth: false
        minimumWidth: 260
    }
}
