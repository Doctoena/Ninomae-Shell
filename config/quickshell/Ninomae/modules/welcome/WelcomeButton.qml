import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A button at the end of a welcome row: its icon in a disc, then its word, in one capsule
RippleButton {
    id: root
    property string materialIcon
    property string mainText
    implicitHeight: 34
    implicitWidth: buttonRow.implicitWidth + 18
    padding: 0
    horizontalPadding: 0
    buttonRadius: height / 2
    colBackground: Appearance.ink(0.07)
    colBackgroundHover: Appearance.ink(0.11)
    colRipple: Appearance.ink(0.16)
    contentItem: Item {
        Row {
            id: buttonRow
            x: 3
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Rectangle {
                width: 28; height: 28; radius: 14
                color: Appearance.ink(0.1)
                MaterialSymbol { anchors.centerIn: parent; text: root.materialIcon; iconSize: 16; color: Appearance.colors.colOnLayer1 }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.mainText
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
            }
        }
    }
}
