import qs.modules.common.widgets
import qs.modules.common
import qs.modules.common.functions
import Quickshell
import QtQuick
import QtQuick.Layouts

/**
 * A settings row with a switch: a box of its section's stack, the name and the line about it on the left. Give it
 * `option: "bar.weather.enable"` to read and write that option, or bind `checked` and handle
 * `onCheckedChanged` yourself. `description` (or else `tooltip`) is the line under the name.
 */
RippleButton {
    id: root
    property string option: ""
    property string tooltip: ""
    property string description: ""
    Layout.fillWidth: true
    leftPadding: 16
    rightPadding: 12
    topPadding: 9
    bottomPadding: topPadding
    implicitHeight: Math.max(52, contentItem.implicitHeight + topPadding + bottomPadding)
    buttonRadius: Appearance.rounding.joined
    readonly property bool settingsRow: true // Joins the rows next to it into one group (GroupCorners)
    property Item stackItem: root // What sits in the section: the Loader it's in, if it's in one
    GroupCorners { id: corners; item: root.stackItem; outer: Appearance.rounding.joinedEnd }
    buttonRadiusTopLeft: corners.topLeft
    buttonRadiusTopRight: corners.topRight
    buttonRadiusBottomLeft: corners.bottomLeft
    buttonRadiusBottomRight: corners.bottomRight
    colBackground: Appearance.ink(0.045)
    colBackgroundHover: Appearance.ink(0.08)
    colRipple: Appearance.colors.colWellRowActive
    checked: option !== "" ? !!Config.get(option) : false
    // With an option the binding above stays, and the option changes instead
    onClicked: option !== "" ? Config.set(option, !checked) : (checked = !checked)
    contentItem: RowLayout {
        spacing: 12
        opacity: root.enabled ? 1 : Appearance.fadeOff
        RowText {
            text: root.text
            description: root.description !== "" ? root.description : root.tooltip
            color: Appearance.colors.colOnLayer1
        }
        StyledSwitch {
            down: root.down
            sizeScale: 0.6
            Layout.fillWidth: false
            checked: root.checked
            onClicked: root.clicked()
        }
    }
}
