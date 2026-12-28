import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * A joined piece of the recorder's window you can click (FlatPiece's look): solid when it's the one picked, tinted when
 * it's on (`lit`). Nearly square, and round at the group's own corners: `ends` names them ("tl tr bl br").
 */
RippleButton {
    id: root
    property bool solid: false
    property bool lit: false
    property string ends: ""
    property real endRadius: 18
    property color tone: Appearance.colors.colPrimary
    readonly property color ink: solid ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
    readonly property color quietInk: solid ? Appearance.colors.colOnPrimary : lit ? tone : Appearance.colors.colSubtextGlass
    function corner(name) { return ends.includes(name) ? endRadius : 5; }
    padding: 0
    horizontalPadding: 0
    buttonRadius: 5
    buttonRadiusTopLeft: corner("tl")
    buttonRadiusTopRight: corner("tr")
    buttonRadiusBottomLeft: corner("bl")
    buttonRadiusBottomRight: corner("br")
    colBackground: solid ? tone : lit ? ColorUtils.transparentize(tone, 0.8) : Appearance.ink(0.055)
    colBackgroundHover: solid ? ColorUtils.mix(tone, Appearance.colors.colOnPrimary, 0.9) : lit ? ColorUtils.transparentize(tone, 0.74) : Appearance.ink(0.1)
    colRipple: solid ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.8) : ColorUtils.transparentize(tone, 0.75)
    Rectangle { // The fine rim
        visible: !root.solid
        anchors.fill: parent
        topLeftRadius: root.corner("tl")
        topRightRadius: root.corner("tr")
        bottomLeftRadius: root.corner("bl")
        bottomRightRadius: root.corner("br")
        color: "transparent"
        border { width: 1; color: root.lit ? ColorUtils.transparentize(root.tone, 0.68) : Appearance.ink(root.hovered ? 0.16 : 0.08) }
    }
}
