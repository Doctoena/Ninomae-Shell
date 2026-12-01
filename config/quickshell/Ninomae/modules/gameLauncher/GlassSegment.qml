import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * A segment in a GlassPiece (a filter or a page): an icon if it has one, its name, and its count if given (quiet), on
 * the accent squircle while it's the one on. Doesn't take the keys (the page keeps them). picked() on a click.
 * `lit` (in a lit GlassPiece, B2): a capsule lit strongly in the accent with a light on top while on, its count a
 * small badge (lit on the one that's on)
 */
RippleButton {
    id: seg
    property string label
    property string iconName: ""
    property int count: -1 // -1: none shown
    property bool on: false
    property bool lit: false
    signal picked()
    focusPolicy: Qt.NoFocus
    implicitWidth: segRow.implicitWidth + (lit ? 26 : 22)
    implicitHeight: lit ? 32 : 28
    buttonRadius: lit ? height / 2 : Appearance.rounding.segment
    colBackground: on && !lit ? Appearance.colors.colLayer3Accent : ColorUtils.transparentize(Appearance.colors.colLayer3Accent, 1)
    colBackgroundHover: on ? (lit ? "transparent" : Appearance.colors.colLayer3AccentHover) : ColorUtils.transparentize(Appearance.colors.colInk, 0.92)
    colRipple: Appearance.colors.colLayer3Active
    onClicked: picked()
    contentItem: Item {
        LitCapsule { // The whole button, past the content's padding (inside it, it came out short)
            anchors { fill: parent; leftMargin: -seg.leftPadding; rightMargin: -seg.rightPadding; topMargin: -seg.topPadding; bottomMargin: -seg.bottomPadding }
            visible: seg.lit && seg.on
            strength: seg.hovered ? 3 : 2.6
        }
        EdgeLight {
            visible: seg.lit && seg.on
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14 - seg.leftPadding; rightMargin: 14 - seg.rightPadding; topMargin: 1 - seg.topPadding }
            strength: 0.5
        }
        Row {
            id: segRow
            anchors.centerIn: parent
            spacing: seg.lit ? 7 : 6
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                visible: seg.iconName !== ""
                text: seg.iconName; iconSize: 17; fill: seg.on || seg.lit ? 1 : 0
                color: seg.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: seg.label
                font.pixelSize: seg.lit ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.smallie
                font.weight: seg.on ? Font.DemiBold : Font.Medium
                color: !seg.on ? Appearance.colors.colOnLayer0
                    : seg.lit ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.45) : Appearance.colors.colPrimary
            }
            Item { // Lit: the count as a small badge, lit on the one that's on
                visible: seg.lit && seg.count >= 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(20, badgeText.implicitWidth + 10)
                height: 20
                LitCapsule { anchors.fill: parent; visible: seg.on; strength: 2 }
                Rectangle { anchors.fill: parent; visible: !seg.on; radius: height / 2; color: Appearance.ink(0.08) }
                StyledText {
                    id: badgeText
                    anchors.centerIn: parent
                    text: seg.count
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.family: Appearance.font.family.numbers
                    font.variableAxes: ({})
                    font.weight: Font.Bold
                    color: seg.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtextOverArt
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !seg.lit && seg.count >= 0
                text: seg.count
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                font.variableAxes: ({}) // Not Roboto Flex's tuning
                color: seg.on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.25) : Appearance.colors.colSubtext
            }
        }
    }
}
