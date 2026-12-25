import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
// Bar clock: the time bold in the accent and a muted date, on its piece at the bar's right end (BarContent),
// the accent line under it while pointed at (which also shows the clock/weather drawer)
Item {
    id: root
    readonly property bool open: drawer.wanted // Its drawer: the piece lights (BarContent)
    implicitWidth: pill.width
    implicitHeight: pill.height

    Rectangle {
        id: pill
        anchors.centerIn: parent
        height: 36 // As every part of the bar
        width: Math.ceil(row.implicitWidth) + 14 * 2 // Whole pixels, so the parts left of it stay sharp
        color: "transparent"
        HoverLine { shown: mouseArea.containsMouse; capsule: true }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 7
            StyledText {
                Layout.alignment: Qt.AlignVCenter
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.Bold
                color: Appearance.colors.colPrimary
                text: DateTime.time
            }
            StyledText {
                Layout.alignment: Qt.AlignVCenter
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
                text: Qt.formatDate(DateTime.clock.date, "ddd d MMM") // "Sat 7 Nov", as the sidebar's "Saturday 7 November"
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        ClockWidgetTooltip {
            id: drawer
            hoverTarget: mouseArea
        }
    }
}
