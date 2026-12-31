import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A button on the in-game overlay, a capsule with its icon and name. Unavailable: dimmed and does nothing, but still
// shows its tooltip (which says why)
OverlayPiece {
    id: root
    property string symbol
    property string label
    property string tip
    property real inset: 10 // Least room beside its name
    property bool available: true // Not `enabled`: that would stop the tooltip too
    property color symbolColour: solid ? ink : tone
    signal clicked()
    alone: true
    function trigger() { if (available) clicked(); }
    implicitWidth: (symbol !== "" ? 17 : 0) + (label !== "" ? words.implicitWidth : 0) + (symbol !== "" && label !== "" ? 6 : 0) + 26
    implicitHeight: 36
    pointed: mouse.containsMouse && available
    Row {
        id: row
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
            width: Math.min(implicitWidth, Math.max(0, root.width - root.inset * 2 - (root.symbol !== "" ? 23 : 0)))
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
