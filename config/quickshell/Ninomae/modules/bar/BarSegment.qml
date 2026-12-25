import qs.modules.common
import qs.modules.common.functions
import QtQuick

// A flat piece of the bar's joined capsules, 30 px, as the drawers' pieces. Its outer ends are
// round (roundStart, roundEnd), the sides it shares with a neighbour 5 px. Lit: a tint and rim of `tone` (the accent,
// or red for a low battery), lighter on a light theme, whose accent is far stronger (as LitCapsule)
Rectangle {
    property bool roundStart: false
    property bool roundEnd: false
    property bool lit: false
    property color tone: Appearance.colors.colPrimary
    property real cap: height / 2 // How round the round ends may get: a tall piece (the clock drawer's) caps them
    readonly property real tint: Appearance.m3colors.darkmode ? 0.21 : 0.15
    readonly property real startRadius: roundStart ? Math.min(cap, height / 2) : 5
    readonly property real endRadius: roundEnd ? Math.min(cap, height / 2) : 5
    height: 30
    topLeftRadius: startRadius
    bottomLeftRadius: startRadius
    topRightRadius: endRadius
    bottomRightRadius: endRadius
    color: lit ? ColorUtils.transparentize(tone, 1 - tint) : Appearance.ink(0.055)
    border { width: 1; color: lit ? ColorUtils.transparentize(tone, 1 - tint * 1.4) : Appearance.ink(0.08) }
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    Behavior on border.color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
}
