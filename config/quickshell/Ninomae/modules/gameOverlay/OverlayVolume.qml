import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// A volume in the in-game overlay: one lit capsule that fills to its level, its icon on the round at its start (a
// click there mutes: toggleMute), its name and what it is, anything extra after them (children: the output's chooser)
// and the percentage. Drag or click anywhere else to set it. Muted: the fill dims (red with warnWhenMuted, the mic).
// `face` is what's on the round, filling it
Item {
    id: root
    property alias face: faceSlot.data
    default property alias extra: extraRow.data
    property string name
    property string subtitle
    property real value: 0
    property bool muted: false
    property bool warnWhenMuted: false
    readonly property bool warned: muted && warnWhenMuted
    readonly property color colour: warned ? Appearance.colors.colError : Appearance.colors.colPrimary
    signal moved(real value)
    signal toggleMute()
    Layout.fillWidth: true
    implicitHeight: 42

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Appearance.ink(0.05)
        border { width: 1; color: Appearance.ink(0.08) }
    }
    LitCapsule {
        x: 3
        y: 3
        height: parent.height - 6
        width: Math.max(height, (parent.width - 6) * Math.max(0, Math.min(1, root.value)))
        colour: root.colour
        strength: 1.9
        opacity: root.muted && !root.warned ? 0.4 : 1
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
    }
    MouseArea { // Drag or click to set it
        anchors { fill: parent; leftMargin: 42 }
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function set(x) { root.moved(Math.max(0, Math.min(1, (x + 42 - 3) / (root.width - 6)))); }
        onPressed: event => set(event.x)
        onPositionChanged: event => { if (pressed) set(event.x); }
    }
    Item {
        id: faceSlot
        x: 5
        y: 5
        width: 32
        height: 32
        MouseArea {
            id: muteMouse
            z: 1
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleMute()
            Rectangle { // Muted, or pointed at: what a click does
                anchors.fill: parent
                visible: root.muted || muteMouse.containsMouse
                radius: width / 2
                color: root.warned ? Appearance.colors.colError : root.muted ? Appearance.colors.colLayer4 : Qt.rgba(0, 0, 0, 0.6)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.warnWhenMuted ? "mic_off" : root.muted ? "volume_off" : "volume_mute"
                    iconSize: 18
                    fill: 1
                    color: root.warned ? Appearance.colors.colOnError : root.muted ? Appearance.colors.colInk : "white"
                }
            }
            StyledToolTip {
                extraVisibleCondition: muteMouse.containsMouse
                text: root.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
            }
        }
    }
    RowLayout {
        anchors { left: parent.left; leftMargin: 48; right: percent.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 6
        StyledText {
            Layout.maximumWidth: Math.min(210, root.width * 0.48)
            elide: Text.ElideRight
            text: root.name
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.Medium
            color: root.muted && !root.warned ? Appearance.colors.colSubtext : Appearance.colors.colInk
        }
        StyledText {
            Layout.fillWidth: extraRow.children.length === 0
            Layout.maximumWidth: root.width * 0.3
            visible: text !== ""
            elide: Text.ElideRight
            text: root.subtitle
            font.pixelSize: 11
            color: root.warned ? ColorUtils.mix(root.colour, Appearance.colors.colInk, 0.4) : Appearance.colors.colSubtext
        }
        Row { id: extraRow }
        Item { Layout.fillWidth: true }
    }
    StyledText {
        id: percent
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        text: Math.round(root.value * 100) + "%"
        font.pixelSize: Appearance.font.pixelSize.smallie
        font.family: Appearance.font.family.numbers
        font.weight: Font.Bold
        color: root.muted ? Appearance.colors.colSubtext : Appearance.colors.colInk
    }
}
