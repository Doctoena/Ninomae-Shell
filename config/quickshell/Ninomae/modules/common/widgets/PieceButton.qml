import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * An icon button that's a box in a row of joined ones (the sidebar's power, Do not disturb and Clear all): a shade up when
 * pointed at, tinted while `lit`. Its corners are small ones; set buttonRadiusTopRight and the like at the row's ends
 */
RippleButton {
    id: root
    property string symbol
    property string tip
    property bool lit: false
    property color colSymbol: lit ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
    implicitWidth: 44
    padding: 0
    buttonRadius: Appearance.rounding.joined
    colBackground: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.045)
    colBackgroundHover: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.08)
    colRipple: Appearance.ink(0.16)
    contentItem: Item {
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.symbol
            iconSize: 18
            fill: root.lit ? 1 : 0
            color: root.colSymbol
        }
    }
    StyledToolTip { text: root.tip }
}
