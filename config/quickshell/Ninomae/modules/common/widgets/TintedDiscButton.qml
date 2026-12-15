import qs.modules.common
import qs.modules.common.functions
import QtQuick

// A small round button tinted in the accent (the sidebar's buttons by your name, the notifications' header): its icon
// filled, so it sits centred on the disc
IconButton {
    size: 30
    round: true
    filled: true
    iconSize: 15
    colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
    colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.74)
    colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
}
