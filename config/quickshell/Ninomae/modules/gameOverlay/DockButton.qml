import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// A button on the in-game overlay's dock: its icon on a round disc, its name under it. The disc is quiet until it's
// on (`solid`): then it's filled in its tone, so colour means on (a faint red for what ends the game). Unavailable: dimmed and does nothing, but still shows
// its tooltip (which says why)
Item {
    id: root
    property string symbol // None: a red dot, for recording
    property string label
    property string tip
    property real nudge: 0 // For an icon that's drawn off its own middle
    property bool solid: false
    property bool available: true // Not `enabled`: that would stop the tooltip too
    property color tone: Appearance.colors.colPrimary
    readonly property bool warns: Qt.colorEqual(tone, Appearance.colors.colError)
    readonly property bool pointed: mouse.containsMouse && available
    signal clicked()
    function trigger() { if (available) clicked(); }
    implicitWidth: 78
    implicitHeight: 60
    opacity: available ? 1 : Appearance.fadeOff
    Rectangle {
        id: disc
        anchors.horizontalCenter: parent.horizontalCenter
        y: 5
        width: 34
        height: 34
        radius: 17
        color: root.solid ? (root.pointed ? ColorUtils.mix(root.tone, Appearance.colors.colInk, 0.88) : root.tone)
            : root.warns ? ColorUtils.transparentize(root.tone, root.pointed ? 0.76 : 0.86) : Appearance.ink(root.pointed ? 0.16 : 0.09)
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        Rectangle {
            visible: root.symbol === ""
            anchors.centerIn: parent
            width: 16
            height: 16
            radius: 8
            color: Appearance.colors.colError
        }
        MaterialSymbol {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: root.nudge
            text: root.symbol
            iconSize: 20
            fill: 1
            color: root.solid ? (root.warns ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary)
                : root.warns ? root.tone : Appearance.colors.colInk
        }
    }
    StyledText {
        anchors { left: parent.left; right: parent.right; top: disc.bottom; topMargin: 2 }
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.label
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: root.solid ? Appearance.colors.colInk : Appearance.colors.colOnLayer0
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
