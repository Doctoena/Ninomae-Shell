import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A settings row: a card of its own, the name and the line about it on the left, whatever you put inside on
 * the right. `description` (or else `tooltip`) is the line under the name (with both, the tooltip is on an (i)
 * after the name), `leading` goes before it (an icon).
 *   SettingRow { text: "Folder"; description: "Where clips are saved"; ChipField { … } }
 */
SettingsCard {
    id: root
    property string text: ""
    property string tooltip: ""
    property string description: ""
    property color labelColor: Appearance.colors.colOnLayer1
    property var descriptionColor: undefined // A colour for the line under the name (a warning), else the usual
    default property alias controls: controlRow.data
    property alias leading: leadingRow.data
    leftPadding: leadingRow.visible ? 12 : 16
    rightPadding: pieces ? 12 : 14 // Lined up with the control centre's other rows
    verticalPadding: pieces ? 9 : 12
    minHeight: 52
    content: RowLayout {
        Layout.fillWidth: true
        spacing: root.pieces ? 12 : 14
        RowLayout {
            id: leadingRow
            visible: children.length > 0
            spacing: 8
        }
        RowText {
            opacity: root.enabled ? 1 : Appearance.fadeOff
            text: root.text
            description: root.description !== "" ? root.description : root.tooltip
            tip: root.description !== "" ? root.tooltip : "" // Both: the tooltip on an (i)
            color: root.labelColor
            descriptionColor: root.descriptionColor ?? (glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext)
        }
        RowLayout {
            id: controlRow
            Layout.fillWidth: false
            spacing: 8
        }
    }
}
