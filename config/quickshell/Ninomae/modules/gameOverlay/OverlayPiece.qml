import qs.modules.common
import qs.modules.common.functions
import QtQuick

// One of the in-game overlay's flat joined pieces, as the bar's and the drawers'. Its corners are nearly square, and
// round where it's at an end of its group both ways (first or last row, first or last column). `lit` tints it in its
// tone, `solid` fills it
Rectangle {
    id: root
    property bool firstRow: false
    property bool lastRow: false
    property bool firstCol: false
    property bool lastCol: false
    property bool alone: false // Joined to nothing: round all round
    property real cap: 18
    property bool lit: false
    property bool solid: false
    property bool pointed: false
    property color tone: Appearance.colors.colPrimary
    readonly property real tint: (Appearance.m3colors.darkmode ? 0.21 : 0.15) + (pointed ? 0.07 : 0)
    readonly property color ink: !solid ? Appearance.colors.colOnLayer0
        : Qt.colorEqual(tone, Appearance.colors.colError) ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    topLeftRadius: alone || firstRow && firstCol ? cap : 5
    topRightRadius: alone || firstRow && lastCol ? cap : 5
    bottomLeftRadius: alone || lastRow && firstCol ? cap : 5
    bottomRightRadius: alone || lastRow && lastCol ? cap : 5
    color: solid ? (pointed ? ColorUtils.mix(tone, Appearance.colors.colInk, 0.88) : tone)
        : lit ? ColorUtils.transparentize(tone, 1 - tint) : Appearance.ink(pointed ? 0.11 : 0.055)
    border { width: solid ? 0 : 1; color: lit ? ColorUtils.transparentize(tone, 1 - tint * 1.4) : Appearance.ink(0.08) }
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
}
