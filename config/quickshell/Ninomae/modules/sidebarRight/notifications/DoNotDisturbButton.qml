import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick

// Do not disturb, round, tinted while on (the notifications' header and their All caught up card)
IconButton {
    size: 28
    round: true
    filled: Notifications.silent
    iconSize: 18
    symbol: Notifications.silent ? "notifications_paused" : "notifications"
    colBackground: Notifications.silent ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.07)
    colBackgroundHover: Notifications.silent ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.13)
    colRipple: Appearance.ink(0.16)
    colSymbol: Notifications.silent ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant
    tip: Notifications.silent ? Translation.tr("Do not disturb is on. Pop-ups are held back")
        : Translation.tr("Do not disturb")
    onClicked: Notifications.silent = !Notifications.silent
}
