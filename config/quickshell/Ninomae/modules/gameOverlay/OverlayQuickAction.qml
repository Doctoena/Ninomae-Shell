import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// One of the in-game overlay's quick actions, in the glass capsule under the game's art: its icon on a round (solid
// with a glow while it's on), its name and its key. Unavailable: dimmed and does nothing, but still shows its
// tooltip (which says why)
Item {
    id: root
    property string icon
    property string text
    property string tip
    property string key
    property bool active: false
    property bool available: true // Not `enabled`: that would stop the tooltip too
    signal triggered()
    function trigger() { if (root.available) root.triggered(); }
    readonly property bool pointed: mouse.containsMouse && available
    Layout.fillWidth: true // The capsule's cells share its width
    Layout.preferredWidth: 1
    implicitHeight: 72
    opacity: available ? 1 : Appearance.fadeOff

    Halo {
        visible: root.active
        colour: Appearance.colors.colPrimary
        strength: 0.28
        reach: 34
        centreX: disc.x + disc.width / 2
        centreY: disc.y + disc.height / 2
    }
    Rectangle {
        id: disc
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
        width: 46
        height: 46
        radius: 23
        color: root.active ? (root.pointed ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
            : ColorUtils.transparentize(Appearance.colors.colPrimary, root.pointed ? 0.7 : 0.82)
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.icon
            iconSize: 24
            fill: 1
            color: root.active ? Appearance.colors.colOnPrimary : ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.35)
        }
    }
    Row {
        anchors { bottom: parent.bottom; bottomMargin: 2; horizontalCenter: parent.horizontalCenter }
        spacing: 4
        StyledText {
            text: root.text
            font.pixelSize: 11
            color: root.active ? Appearance.colors.colInk : Appearance.colors.colOnLayer0
        }
        StyledText { // Its key, where there's room
            visible: root.width >= 84
            text: root.key
            font.pixelSize: 11
            color: Appearance.colors.colSubtext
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
