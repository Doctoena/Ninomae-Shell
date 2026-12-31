import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * A card of the recorder's window you can click (RowCard's look): solid when it's the one picked, tinted when it's on
 * (`lit`). `plain` has no fill until it's picked or pointed at: a number or an app in a row.
 */
RippleButton {
    id: root
    property bool solid: false
    property bool lit: false
    property bool plain: false
    property color tone: Appearance.colors.colPrimary
    readonly property color ink: solid ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
    padding: 0
    horizontalPadding: 0
    buttonRadius: 14
    colBackground: solid ? tone : lit ? ColorUtils.transparentize(tone, 0.8) : plain ? "transparent" : Appearance.ink(0.07)
    colBackgroundHover: solid ? ColorUtils.mix(tone, Appearance.colors.colOnPrimary, 0.9) : lit ? ColorUtils.transparentize(tone, 0.74) : Appearance.ink(0.11)
    colRipple: solid ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.8) : ColorUtils.transparentize(tone, 0.75)
}
