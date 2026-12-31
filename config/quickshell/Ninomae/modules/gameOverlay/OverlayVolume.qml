import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// A volume in the in-game overlay: a card with its icon on a round (a click there mutes: toggleMute), its name, anything
// extra after it (children: the output's chooser), a slim slider and its figure. Muted: dimmed (red with warnWhenMuted,
// the mic). `face` is what's on the round, filling it
WashCard {
    id: root
    property alias face: faceSlot.data
    default property alias extra: extraRow.data
    property string name
    property string subtitle // Said when its name is pointed at
    property real value: 0
    property bool muted: false
    property bool warnWhenMuted: false
    readonly property bool warned: muted && warnWhenMuted
    readonly property color colour: warned ? Appearance.colors.colError : Appearance.colors.colPrimary
    signal moved(real value)
    signal toggleMute()
    Layout.fillWidth: true
    implicitHeight: 44

    Item {
        id: faceSlot
        x: 8
        y: 8
        width: 28
        height: 28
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
                    iconSize: 16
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
    StyledText {
        id: nameText
        anchors { left: faceSlot.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
        width: slider.x - x - 6 - (extraRow.children.length > 0 ? 26 : 0)
        elide: Text.ElideRight
        text: root.name
        textFormat: Text.PlainText
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: root.muted && !root.warned ? Appearance.colors.colSubtext : Appearance.colors.colInk
        HoverHandler { id: nameHover }
        StyledToolTip {
            extraVisibleCondition: nameHover.hovered && text !== ""
            text: [nameText.truncated ? root.name : "", root.subtitle].filter(t => t).join(" · ")
        }
    }
    Row {
        id: extraRow
        anchors { right: slider.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
    }
    SlimSlider {
        id: slider
        anchors { right: figure.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: Math.round(parent.width * 0.33)
        focusPolicy: Qt.NoFocus
        level: Math.min(1, root.value)
        accentColor: root.colour
        ringColor: ColorUtils.mix(Appearance.m3colors.m3background, Appearance.colors.colInk, 0.94)
        opacity: root.muted && !root.warned ? 0.45 : 1
        onMoved: root.moved(value)
    }
    StyledText {
        id: figure
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: 40 // Room for 100%, so the sliders line up
        horizontalAlignment: Text.AlignRight
        text: Math.round(root.value * 100) + "%"
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        color: root.muted && !root.warned ? Appearance.colors.colSubtext : root.colour
    }
}
