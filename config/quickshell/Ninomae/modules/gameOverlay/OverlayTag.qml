import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// A fact as a small round chip, dark so it reads on any picture (the game's art, a capture)
Rectangle {
    id: root
    property string symbol
    property string text
    property real textSize: 11
    property color colour: "white" // Its words
    property color symbolColour: ColorUtils.mix(Appearance.colors.colPrimary, "white", 0.4)
    implicitWidth: row.implicitWidth + 18
    implicitHeight: 24
    radius: height / 2
    color: ColorUtils.transparentize("#0f0d17", 0.25)
    border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        MaterialSymbol {
            visible: root.symbol !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.symbol
            iconSize: root.textSize + 2
            fill: 1
            color: root.symbolColour
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.pixelSize: root.textSize
            font.family: Appearance.font.family.numbers
            color: root.colour
        }
    }
}
