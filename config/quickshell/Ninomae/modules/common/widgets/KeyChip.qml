import qs.modules.common
import QtQuick
import qs.modules.common.widgets
// A small flat key "chip" for shortcut hints, e.g. [Super] [Enter]. `symbol` draws an icon in it (a media key, a mouse
// button), before `key` when there's one
Rectangle {
    id: root
    property string key
    property string symbol: ""
    property color textColor: Appearance.colors.colOnSurfaceVariant
    // Pointed at: a tooltip in it shows only then (one with no hover of its own to go by shows all the time)
    readonly property bool hovered: chipHover.hovered
    HoverHandler { id: chipHover }
    implicitWidth: Math.max(implicitHeight, keyRow.implicitWidth + 14)
    implicitHeight: 24
    radius: 7
    color: Appearance.m3colors.m3surfaceContainerHighest
    Row {
        id: keyRow
        anchors.centerIn: parent
        spacing: 3
        MaterialSymbol {
            visible: root.symbol !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.symbol
            iconSize: 15
            color: root.textColor
        }
        StyledText {
            visible: root.key !== ""
            readonly property bool tick: root.key === "`" // A speck at the top of the chip at the usual size
            anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: tick ? 5 : 0 }
            font.family: Appearance.font.family.monospace
            font.pixelSize: tick ? 22 : Appearance.font.pixelSize.smaller
            font.weight: Font.Medium
            color: root.textColor
            text: root.key
        }
    }
}
