import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * A detail on a capture's picture (when, how big, where): a dark piece, the ones in a row joined 2 px apart into
 * one capsule, round only at its ends. Hidden without text. `strong`: its words bold (the date).
 */
Rectangle {
    id: chip
    readonly property bool isPiece: true // For the row's ends (PictureButton too)
    property string icon
    property string text
    property bool strong: false
    readonly property var _shown: parent ? Array.from(parent.children).filter(c => c.isPiece && c.visible) : []
    readonly property real _left: _shown[0] === chip ? height / 2 : 5
    readonly property real _right: _shown[_shown.length - 1] === chip ? height / 2 : 5
    visible: text !== ""
    width: chipRow.implicitWidth + 22
    height: 28
    topLeftRadius: _left; bottomLeftRadius: _left
    topRightRadius: _right; bottomRightRadius: _right
    color: Qt.rgba(0.1, 0.1, 0.12, 0.62) // A dark grey: still a piece on a black frame
    Row {
        id: chipRow
        anchors.centerIn: parent
        spacing: 6
        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: chip.icon; iconSize: 14; color: Qt.rgba(1, 1, 1, 0.6) }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: chip.text
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: chip.strong ? Font.DemiBold : Font.Normal
            color: "white"
        }
    }
}
