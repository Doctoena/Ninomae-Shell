import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * The well the month, week and year sit in: set darker into the window in the theme's own background, as the shell's
 * other wells, with the fine rim the volume and reload pop-ups have
 */
Rectangle {
    radius: 18
    color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.15)
    border { width: 1; color: Appearance.ink(0.08) }
}
