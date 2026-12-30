import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// A round button beside a result's main one (SearchItem). Its name shows when it's pointed at
RippleButton {
    id: root
    property string symbol
    property string hint
    implicitWidth: 32
    implicitHeight: 32
    buttonRadius: 16
    colBackground: activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Appearance.ink(0.08)
    colBackgroundHover: activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.65) : Appearance.ink(0.14)
    colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
    StyledToolTip { text: root.hint }
    contentItem: Item {
        MaterialSymbol { anchors.centerIn: parent; text: root.symbol; iconSize: 17; color: Appearance.colors.colPrimary }
    }
}
