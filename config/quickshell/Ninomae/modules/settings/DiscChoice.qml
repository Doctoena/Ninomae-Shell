import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/**
 * One of a row of colour discs to pick from (ColourStyleRow, MainColourRow): the 34 px disc goes inside, with a ring
 * round the chosen one and its `label` under it, if it has one. `name` is what a screen reader says.
 */
Item {
    id: root
    property bool chosen: false
    property string label: ""
    property string name: label
    default property alias disc: slot.data
    signal picked()
    implicitWidth: 56
    implicitHeight: label !== "" ? 58 : 42
    Accessible.role: Accessible.RadioButton
    Accessible.name: name
    Rectangle { // Chosen: a ring round it
        anchors.centerIn: slot
        width: 42; height: 42; radius: 21
        color: mouse.containsMouse && !root.chosen ? Appearance.ink(0.08) : "transparent"
        border { width: root.chosen ? 2 : 0; color: Appearance.colors.colPrimary }
    }
    Item {
        id: slot
        anchors { top: parent.top; topMargin: 4; horizontalCenter: parent.horizontalCenter }
        width: 34; height: 34
    }
    StyledText {
        visible: root.label !== ""
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        text: root.label
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: root.chosen ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (!root.chosen) root.picked()
    }
}
