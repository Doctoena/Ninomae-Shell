import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

/**
 * A control centre card for something that's on or off and has more to it (night light): its circle, lit while it's
 * `active`, its name and what it's doing, a switch on the right with `switchable`, and under that whatever's put in it
 * (a slider), lined up with the name (`indent`). The card is tinted while it's on.
 */
SettingsCard {
    id: root
    property bool active: false
    property bool switchable: false
    property string symbol
    property string text
    property string description
    readonly property real indent: 46 // The circle and its gap: what's under the name starts here
    signal switched(bool on)
    leftPadding: 12
    rightPadding: 14
    verticalPadding: 12
    spacing: 12
    color: pieces ? (active ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.045))
        : glass ? ColorUtils.transparentize(Appearance.colors.colPrimary, active ? 0.92 : 1) // On the well: tinted while on
        : active ? Qt.tint(Appearance.m3colors.m3surfaceContainer, ColorUtils.transparentize(Appearance.colors.colPrimary, 0.92))
        : Appearance.m3colors.m3surfaceContainer
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        RowSquircle {
            accent: root.active
            symbol: root.symbol
        }
        RowText {
            text: root.text
            description: root.description
        }
        StyledSwitch {
            visible: root.switchable
            sizeScale: 0.6
            checked: root.active
            onClicked: root.switched(checked)
        }
    }
}
