import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// Previous, play/pause or next in the overlay's Now playing: rounds, the main one filled in the accent
Rectangle {
    id: root
    property string icon
    property bool main: false
    property bool available: true
    signal clicked()
    implicitWidth: main ? 40 : 32
    implicitHeight: implicitWidth
    radius: width / 2
    opacity: available ? 1 : Appearance.fadeOff
    color: main ? (mouse.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
        : mouse.containsMouse ? Appearance.ink(0.1) : "transparent"
    MaterialSymbol {
        anchors.centerIn: parent
        text: root.icon
        iconSize: root.main ? 24 : 20
        fill: 1
        color: root.main ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.available) root.clicked()
    }
}
