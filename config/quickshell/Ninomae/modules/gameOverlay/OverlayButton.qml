import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A button on the in-game overlay, a joined piece: its icon and name side by side, or `stacked` with its key in the
// corner (the dock's). Unavailable: dimmed and does nothing, but still shows its tooltip (which says why)
OverlayPiece {
    id: root
    property string symbol
    property string label
    property string key
    property string tip
    property bool stacked: false
    property bool available: true // Not `enabled`: that would stop the tooltip too
    property color symbolColour: solid ? ink : tone
    signal clicked()
    function trigger() { if (available) clicked(); }
    implicitWidth: stacked ? 77 : (symbol !== "" ? 17 : 0) + (label !== "" ? words.implicitWidth : 0) + (symbol !== "" && label !== "" ? 6 : 0) + 26
    implicitHeight: stacked ? 60 : 36
    pointed: mouse.containsMouse && available
    MaterialSymbol {
        visible: root.stacked
        anchors.horizontalCenter: parent.horizontalCenter
        y: 10
        text: root.symbol
        iconSize: 21
        fill: 1
        color: root.symbolColour
        opacity: root.available ? 1 : Appearance.fadeOff
    }
    StyledText {
        visible: root.stacked
        anchors { left: parent.left; right: parent.right; margins: 2 }
        y: 36
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.label
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: root.ink
        opacity: root.available ? 1 : Appearance.fadeOff
    }
    StyledText {
        visible: root.stacked
        anchors { right: parent.right; rightMargin: 8 }
        y: 4
        text: root.key
        font.pixelSize: 11
        color: root.solid ? root.ink : Appearance.colors.colSubtext
    }
    Row {
        id: row
        visible: !root.stacked
        anchors.centerIn: parent
        spacing: 6
        opacity: root.available ? 1 : Appearance.fadeOff
        MaterialSymbol {
            visible: root.symbol !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.symbol
            iconSize: 17
            fill: 1
            color: root.symbolColour
        }
        StyledText {
            id: words
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(0, root.width - 20 - (root.symbol !== "" ? 23 : 0)))
            elide: Text.ElideRight
            text: root.label
            textFormat: Text.PlainText
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: root.ink
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.trigger()
    }
    StyledToolTip {
        extraVisibleCondition: mouse.containsMouse && root.tip !== ""
        text: root.tip
    }
}
