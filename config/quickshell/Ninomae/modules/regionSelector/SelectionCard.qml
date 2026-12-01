import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// The card on the box: a capsule lit in the action's colour, its icon on a round, its name over what letting go does,
// then the size where it isn't on the box's edges. Over the selector's dark unblurred glass
Rectangle {
    id: root
    property string actionIcon
    property string actionName
    property color colour: Appearance.colors.colPrimary
    property string size: ""
    property string release
    implicitWidth: row.implicitWidth + 24
    implicitHeight: 44
    width: implicitWidth
    height: implicitHeight
    radius: height / 2
    color: Appearance.colors.colGlassUnblurred
    LitCapsule {
        anchors.fill: parent
        colour: root.colour
        strength: 1.7
    }
    Row {
        id: row
        x: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 11
        Rectangle {
            width: 32; height: 32
            radius: 16
            color: root.colour
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.actionIcon
                iconSize: 19
                fill: 1
                color: RegionFunctions.inkOn(root.colour)
            }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            StyledText {
                text: root.actionName
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: Font.DemiBold
                color: Appearance.colors.colInk
            }
            StyledText {
                text: root.release
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: ColorUtils.transparentize(Appearance.colors.colInk, 0.22)
            }
        }
        Rectangle {
            visible: root.size !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: 1; height: 22
            color: Appearance.ink(0.14)
        }
        StyledText {
            visible: root.size !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.size
            font.family: Appearance.font.family.numbers
            font.features: { "tnum": 1 } // Digits keep their width as it changes
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.Bold
            color: Appearance.colors.colInk
        }
    }
}
