import qs.modules.common
import qs.modules.common.functions
import QtQuick

// The button you'd most likely want, lit as the game page's Play: its icon on a solid round at its start, its name in
// the middle, its key at the end if it has one (the tray menu's Open, the reload pop-up's Open in editor, the password
// prompt's Authenticate)
RippleButton {
    id: root
    property string symbol
    property string label
    property string keyHint: ""
    implicitHeight: 44
    implicitWidth: name.implicitWidth + 96
    padding: 0
    horizontalPadding: 0 // The style's own is padding + 2
    buttonRadius: height / 2
    colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 1)
    colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
    colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
    contentItem: Item {
        LitCapsule {
            anchors.fill: parent
            strength: 2
        }
        Rectangle {
            id: disc
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            width: parent.height - 12
            height: width
            radius: width / 2
            color: Appearance.colors.colPrimary
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.symbol
                iconSize: 18
                fill: 1
                color: Appearance.colors.colOnPrimary
            }
        }
        StyledText {
            id: name
            anchors { fill: parent; leftMargin: disc.width + 12; rightMargin: key.visible ? key.width + 18 : 14 }
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.label
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.Medium
            color: Appearance.colors.colInk
        }
        RoundKey {
            id: key
            visible: root.keyHint !== ""
            anchors { right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter }
            key: root.keyHint
        }
    }
}
