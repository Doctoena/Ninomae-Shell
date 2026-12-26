import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A battery's charge as a piece at the end of its row: red at 20 % or less unless it's `plugged` in, a bolt in the accent while `charging`
Rectangle {
    id: root
    property int percent: 0
    property bool charging: false
    property bool plugged: false
    readonly property bool low: percent <= 20 && !plugged
    implicitWidth: row.implicitWidth + 24
    implicitHeight: 32
    radius: height / 2
    color: Appearance.ink(0.07)
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.charging ? "bolt" : root.low ? "battery_alert" : root.percent >= 95 ? "battery_full" : `battery_${Math.floor(root.percent / 95 * 7)}_bar`
            iconSize: 16
            fill: 1
            color: root.charging ? Appearance.colors.colPrimary : root.low ? Appearance.colors.colError : Appearance.colors.colSubtext
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: `${root.percent} %`
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: root.low ? Appearance.colors.colError : Appearance.colors.colOnLayer1
        }
    }
}
