import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A small round button on one of the clock's and the battery's drawers' pieces: an icon, with a name when there's room. `main` solid in the
// accent (Join, Directions), `lit` in a colour of its own (a reminder set)
Rectangle {
    id: root
    property string symbol
    property string label
    property bool main: false
    property bool lit: false
    property color tone: Appearance.colors.colPrimary
    signal clicked()
    readonly property color ink: main ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
    width: label !== "" ? content.implicitWidth + 18 : height
    height: 24
    radius: height / 2
    color: main ? (area.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
        : lit ? Qt.alpha(tone, area.containsMouse ? 0.6 : 0.5) : Appearance.ink(area.containsMouse ? 0.2 : 0.12)
    Row {
        id: content
        anchors.centerIn: parent
        spacing: 4
        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.symbol
            iconSize: 14
            fill: 1
            color: root.ink
        }
        StyledText {
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: root.ink
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
