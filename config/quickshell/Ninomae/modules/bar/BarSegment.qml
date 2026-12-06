import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

// A piece of the bar's segmented capsules (O1b3): 30 px of glass with a fine light along its top. Its outer ends are
// round (roundStart, roundEnd), the sides it shares with a neighbour 4 px. Lit: a tint and rim of `tone` (the accent,
// or red for a low battery), lighter on a light theme, whose accent is far stronger (as LitCapsule)
Rectangle {
    id: seg
    property bool roundStart: false
    property bool roundEnd: false
    property bool lit: false
    property color tone: Appearance.colors.colPrimary
    property real cap: height / 2 // How round the round ends may get: a tall piece (the clock drawer's) caps them
    readonly property real tint: Appearance.m3colors.darkmode ? 0.28 : 0.17
    readonly property real startRadius: roundStart ? Math.min(cap, height / 2) : 4
    readonly property real endRadius: roundEnd ? Math.min(cap, height / 2) : 4
    height: 30
    topLeftRadius: startRadius
    bottomLeftRadius: startRadius
    topRightRadius: endRadius
    bottomRightRadius: endRadius
    color: lit ? ColorUtils.transparentize(tone, 1 - tint) : Appearance.ink(0.07)
    border { width: 1; color: lit ? ColorUtils.transparentize(tone, 1 - tint * 1.6) : Appearance.ink(0.1) }
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    Behavior on border.color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    EdgeLight {
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 8; rightMargin: 8 }
        strength: 0.3
    }
}
