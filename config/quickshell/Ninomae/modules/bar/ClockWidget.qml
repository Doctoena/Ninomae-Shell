import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
// Bar clock: the time bold in the accent and a muted date, on its piece at the bar's right end (BarContent),
// the accent line under it while pointed at. A click opens the clock/weather drawer, another (or one elsewhere) closes it
Item {
    id: root
    property bool open: false // Its drawer: the piece lights (BarContent)
    // The bar gone (locked, a fullscreen game): the drawer goes with it
    readonly property bool barShown: root.QsWindow.window?.visible ?? true
    onBarShownChanged: if (!barShown) open = false
    implicitWidth: pill.width
    implicitHeight: pill.height

    Rectangle {
        id: pill
        anchors.centerIn: parent
        height: 36 // As every part of the bar
        width: Math.ceil(row.implicitWidth) + 14 * 2 // Whole pixels, so the parts left of it stay sharp
        color: "transparent"
        HoverLine { shown: mouseArea.containsMouse && !root.open; capsule: true }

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
                visible: Config.options.bar.showDate
                Layout.alignment: Qt.AlignVCenter
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
                text: DateTime.date // "Sat 7 Nov"
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // A press here while it's open also counts as one outside the drawer: just closed by that, it stays closed
        property double dismissedAt: 0
        onPressed: root.open = !root.open && Date.now() - dismissedAt > 250
        ClockWidgetTooltip {
            id: drawer
            hoverTarget: mouseArea
            openOnHover: false
            wanted: root.open
            dismissable: true
            onDismissed: {
                mouseArea.dismissedAt = Date.now();
                root.open = false;
            }
        }
    }
}
