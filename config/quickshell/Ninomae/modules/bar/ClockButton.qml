import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A button of the clock's and the battery's drawers: one of the bar's flat pieces, joined to those beside it, with an icon and a name (or
// the icon alone). `main` solid in the accent (the open page, the power mode that's on)
BarSegment {
    id: root
    property string symbol
    property string label
    property bool main: false
    signal clicked()
    readonly property color ink: main ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
    implicitHeight: 32
    cap: 16
    color: main ? (area.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary) : Appearance.ink(area.containsMouse ? 0.13 : 0.075)
    Row {
        anchors.centerIn: parent
        spacing: 6
        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.symbol
            iconSize: root.label === "" ? 18 : 15
            fill: 1
            color: root.main ? root.ink : root.label === "" ? Appearance.colors.colOnLayer0 : Appearance.colors.colPrimary
        }
        StyledText {
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.pixelSize: Appearance.font.pixelSize.smaller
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
