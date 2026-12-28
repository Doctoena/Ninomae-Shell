import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A small round button on the in-game overlay: in a panel's head, or a notification's ×
RippleButton {
    id: root
    property string symbol
    property string tip
    implicitWidth: 28
    implicitHeight: 28
    padding: 0
    horizontalPadding: 0
    buttonRadius: 14
    focusPolicy: Qt.NoFocus // The keys stay the overlay's
    colBackground: Appearance.ink(0.06)
    colBackgroundHover: Appearance.ink(0.13)
    colRipple: Appearance.ink(0.18)
    contentItem: Item {
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.symbol
            iconSize: 16
            color: Appearance.colors.colOnLayer0
        }
    }
    StyledToolTip {
        extraVisibleCondition: root.hovered && root.tip !== ""
        text: root.tip
    }
}
