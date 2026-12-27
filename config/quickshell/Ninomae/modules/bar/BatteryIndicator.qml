import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import Quickshell
// Bar battery: a tiny upright battery, a fine rim and its cap, filled inside to the level, and the percentage, the
// accent line under them while pointed at. A click opens the battery drawer, another (or one elsewhere) closes it. The accent while charging, red when low,
// as its segment (BarContent) lights then.
MouseArea {
    id: root
    property bool open: false // Its drawer: the piece lights (BarContent)
    // The bar gone (locked, a fullscreen game), or the battery taken off it: the drawer goes with it
    readonly property bool barShown: visible && (root.QsWindow.window?.visible ?? true)
    onBarShownChanged: if (!barShown) open = false
    property color statusColor: Battery.isLowAndUnplugged ? Appearance.colors.colError
        : Battery.isCharging ? Appearance.colors.colPrimary
        : Appearance.colors.colOnLayer0
    Behavior on statusColor { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    implicitWidth: Math.ceil(row.implicitWidth) + 11 * 2 // Whole pixels: text widths are fractional, and the parts left of it would blur
    implicitHeight: 36 // As every part of the bar
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    // A press here while it's open also counts as one outside the drawer: just closed by that, it stays closed
    property double dismissedAt: 0
    onPressed: open = !open && Date.now() - dismissedAt > 250

    HoverLine { shown: root.containsMouse && !root.open; capsule: true }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5
        Item { // The battery: its cap, its rim, the charge filling it from the bottom
            anchors.verticalCenter: parent.verticalCenter
            width: 9
            height: 16
            readonly property color rimColour: Battery.isLowAndUnplugged || Battery.isCharging ? root.statusColor
                : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.4)
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 4
                height: 2
                radius: 1
                color: parent.rimColour
            }
            Rectangle {
                y: 2
                width: 9
                height: 14
                radius: 2.5
                color: "transparent"
                border { width: 1.25; color: parent.rimColour }
                Rectangle {
                    x: 2
                    width: 5
                    anchors { bottom: parent.bottom; bottomMargin: 2 }
                    height: Math.max(1.5, 10 * Math.min(1, Battery.percent / 100))
                    radius: 1.2
                    color: root.statusColor
                    Behavior on height { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: Battery.percent + "%"
            color: root.statusColor
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.family: Appearance.font.family.numbers
            font.variableAxes: ({ "wght": 500 }) // Medium, as the tray's count: sharp at this size, Light too faint
        }
    }

    BatteryPopup {
        id: drawer
        hangsFrom: root
        wanted: root.open
        dismissable: true
        onDismissed: {
            root.dismissedAt = Date.now();
            root.open = false;
        }
    }
}
