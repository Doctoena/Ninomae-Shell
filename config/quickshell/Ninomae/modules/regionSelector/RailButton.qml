import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// A round button for the selector (V1d): its icon; the one in use lit in its colour, the icon on a disc. With `label`
// (the action column's), a capsule with its name, lit or soft
Rectangle {
    id: chip
    property string icon
    property string label: ""
    property string tip: ""
    property color colour: Appearance.colors.colPrimary
    property bool active: false
    property bool danger: false // Red when lit (Stop)
    readonly property color litColour: danger ? Appearance.colors.colError : colour
    signal clicked()
    implicitWidth: label !== "" ? Math.max(labelText.implicitWidth + 62, minWidth) : 44
    implicitHeight: 44
    property real minWidth: 0
    radius: height / 2
    color: mouse.containsMouse && !chip.active ? Appearance.colors.colWellRowHover
        : label !== "" && !chip.active ? Appearance.ink(0.05) : ColorUtils.transparentize(Appearance.colors.colWellRowHover, 1)
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    LitCapsule {
        anchors.fill: parent
        colour: chip.litColour
        strength: 2
        opacity: chip.active ? 1 : 0
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
    }
    Rectangle {
        id: disc
        anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
        width: 32
        height: 32
        radius: 16
        color: ColorUtils.transparentize(chip.litColour, chip.active ? 0 : 1)
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        MaterialSymbol {
            anchors.centerIn: parent
            text: chip.icon
            iconSize: 20
            fill: chip.active ? 1 : 0
            color: chip.active ? RegionFunctions.inkOn(chip.litColour) : Appearance.colors.colOnLayer3
        }
    }
    StyledText {
        id: labelText
        visible: chip.label !== ""
        anchors { left: disc.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
        text: chip.label
        font.pixelSize: Appearance.font.pixelSize.smallie
        font.weight: chip.active ? Font.DemiBold : Font.Medium
        color: Appearance.colors.colInk
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
    StyledToolTip {
        extraVisibleCondition: mouse.containsMouse && chip.tip !== ""
        text: chip.tip
    }
}
