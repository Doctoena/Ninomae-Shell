import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// A small round button on the in-game overlay: in a panel's head (a capsule with a `label`), a notification's × or
// Send, the music's. `solid` fills it in its tone
RippleButton {
    id: root
    property string symbol
    property string label
    property string tip
    property real size: 28
    property bool solid: false
    property color tone: Appearance.colors.colPrimary
    property color colSymbol: solid ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
    implicitWidth: label !== "" ? row.implicitWidth + 22 : size
    implicitHeight: size
    padding: 0
    horizontalPadding: 0
    buttonRadius: size / 2
    focusPolicy: Qt.NoFocus // The keys stay the overlay's
    colBackground: solid ? tone : Appearance.ink(0.06)
    colBackgroundHover: solid ? ColorUtils.mix(tone, Appearance.colors.colInk, 0.88) : Appearance.ink(0.13)
    colRipple: Appearance.ink(0.18)
    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: root.symbol
                iconSize: Math.round(root.size * 0.28) * 2
                fill: root.solid ? 1 : 0
                color: root.colSymbol
            }
            StyledText {
                visible: root.label !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: root.colSymbol
            }
        }
    }
    StyledToolTip {
        extraVisibleCondition: root.hovered && root.tip !== ""
        text: root.tip
    }
}
