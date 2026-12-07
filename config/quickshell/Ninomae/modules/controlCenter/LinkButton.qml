import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A row's action as a text link (L2): its icon and word in the accent, or red for one that removes something
// (`danger`: Forget), a soft patch behind it when pointed at
RippleButton {
    id: root
    property string symbol
    property string label
    property bool danger: false
    readonly property color tone: danger ? Appearance.colors.colError : Appearance.colors.colPrimary
    implicitHeight: 32
    horizontalPadding: 10
    buttonRadius: 10
    colBackground: "transparent"
    colBackgroundHover: Appearance.ink(0.07)
    colRipple: Appearance.ink(0.12)
    opacity: enabled ? 1 : 0.5
    contentItem: Row {
        spacing: 6
        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.symbol
            iconSize: 17
            color: root.tone
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: root.tone
        }
    }
}
