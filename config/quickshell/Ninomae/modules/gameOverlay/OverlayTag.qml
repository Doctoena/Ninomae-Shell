import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// A fact as a small round chip, dark so it reads on any picture: lit in its colour, or quiet (the game's art, a
// capture, a notification's app)
Rectangle {
    id: root
    property string symbol
    property string text
    property bool lit: false
    property color colour: Appearance.colors.colPrimary
    implicitWidth: row.implicitWidth + 18
    implicitHeight: 24
    radius: height / 2
    color: ColorUtils.transparentize("#0f0d17", 0.25)
    border { width: lit ? 0 : 1; color: Qt.rgba(1, 1, 1, 0.14) }
    LitCapsule {
        anchors.fill: parent
        visible: root.lit
        colour: root.colour
        strength: 1.8
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        MaterialSymbol {
            visible: root.symbol !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.symbol
            iconSize: 13
            fill: 1
            color: ColorUtils.mix(root.colour, "white", 0.4)
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.pixelSize: 11
            font.family: Appearance.font.family.numbers
            color: "white"
        }
    }
}
