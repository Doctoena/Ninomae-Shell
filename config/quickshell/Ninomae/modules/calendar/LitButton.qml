import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * The glass capsule button in the accent: the one that does the thing (New event, Save, Open Settings), as Settings'
 * Save. `joinedLeft` squares its left end against a button beside it (Cancel | Save). `ready: false` dims it (not
 * `enabled`: a disabled button loses its fill, which left the label dark on the glass); its click still comes.
 */
RippleButtonWithIcon {
    id: button
    property string label
    property string symbol
    property bool joinedLeft: false
    property bool ready: true
    buttonRadiusLeft: joinedLeft ? 4 : -1
    toggled: true
    colBackgroundToggled: Appearance.colors.colPrimary
    colBackgroundToggledHover: Appearance.colors.colPrimaryHover
    colRippleToggled: Appearance.colors.colPrimaryActive
    opacity: ready ? 1 : 0.45
    contentItem: Row {
        spacing: 6
        MaterialSymbol {
            visible: button.symbol !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: button.symbol
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnPrimary
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: button.label
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnPrimary
        }
    }
}
