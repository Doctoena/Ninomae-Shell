import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * A round choice in a chip or well: a colour or a size as a dot, or whatever's put in it. Ringed in `ring` when it's
 * the one in use.
 */
Rectangle {
    id: root
    property bool on: false
    property color ring: dot
    property string tip: ""
    property color dot: "transparent" // Drawn as a dot of dotSize when set
    property real dotSize: 20
    signal clicked()
    width: 36
    height: width
    radius: width / 2
    color: mouse.containsMouse && !on ? Appearance.colors.colWellRowHover : "transparent"
    border { width: on ? 2 : 0; color: root.ring }
    Rectangle {
        visible: root.dot.a > 0
        anchors.centerIn: parent
        width: root.dotSize
        height: width
        radius: width / 2
        color: root.dot
        border { width: 1; color: Appearance.ink(0.2) }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
    StyledToolTip { extraVisibleCondition: mouse.containsMouse && root.tip !== ""; text: root.tip }
}
