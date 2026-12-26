import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

/**
 * A lit chip button (the launcher's Customize panel), or `solid` accent with the switch's glow for the one that does
 * the thing. Settings uses the glass capsule (RippleButtonWithIcon) instead. `symbol` before `label`; clicked().
 */
Item {
    id: pillButton
    property string symbol
    property string label
    property bool solid: false
    readonly property bool hovered: pillArea.containsMouse // For a StyledToolTip inside
    signal clicked()
    implicitWidth: pillRow.implicitWidth + 28
    implicitHeight: 36
    opacity: enabled ? 1 : Appearance.fadeOff
    Rectangle {
        visible: pillButton.solid
        anchors { fill: parent; margins: -3 }
        radius: height / 2
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
    }
    Rectangle {
        visible: pillButton.solid
        anchors.fill: parent
        radius: height / 2
        color: pillArea.containsPress ? Appearance.colors.colPrimaryActive : pillArea.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
            strength: 0.6
        }
    }
    LitCapsule { visible: !pillButton.solid; anchors.fill: parent; strength: pillArea.containsMouse ? 1.1 : 0.75 }
    Row {
        id: pillRow
        anchors.centerIn: parent
        spacing: 6
        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: pillButton.symbol; iconSize: 17; color: pillButton.solid ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary }
        StyledText { anchors.verticalCenter: parent.verticalCenter; text: pillButton.label; font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.DemiBold; color: pillButton.solid ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1 }
    }
    MouseArea { id: pillArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pillButton.clicked() }
}
