import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common.functions

/**
 * The sidebar's sliders (Q4c), for the volume, brightness and mic as Settings → Sidebar picks: each a wide tile like
 * the toggles above (a lit capsule with an edge light, the glass one while muted), its icon on the round accent button
 * (Mute for the volume and the mic), Settings' slider and the figure in a lit chip (typed in on a click).
 * Straight on the controls well, or inside the player's card while music plays (SidebarMedia, withSliders).
 */
Item {
    id: root
    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    readonly property var options: Config.options.sidebar.quickSliders
    implicitHeight: rows.implicitHeight

    ColumnLayout {
        id: rows
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 6
        SliderLine {
            visible: root.options.showVolume
            node: Audio.sink
            symbol: muted ? "volume_off" : "volume_up"
            tip: muted ? Translation.tr("Unmute") : Translation.tr("Mute")
        }
        SliderLine {
            // Only once there's a monitor to control (none yet while Brightness is still finding them)
            visible: root.options.showBrightness && !!root.brightnessMonitor
            symbol: "light_mode"
            level: root.brightnessMonitor?.brightness ?? 0
            apply: value => root.brightnessMonitor?.setBrightness(value)
        }
        SliderLine {
            visible: root.options.showMic
            node: Audio.source
            symbol: muted ? "mic_off" : "mic"
            tip: muted ? Translation.tr("Unmute the mic") : Translation.tr("Mute the mic")
        }
    }

    // A row: a wide tile, its round button (Mute when it's a sound device), the slider and the figure
    component SliderLine: Item {
        id: line
        property var node: null // A PipeWire device: volume and mute come from it
        property string symbol
        property string tip: ""
        property real level: node?.audio?.volume ?? 0
        readonly property bool muted: node?.audio?.muted ?? false
        readonly property bool canMute: node !== null
        // What a drag sets: the device's volume, unless a row says otherwise (brightness)
        property var apply: value => { if (line.node?.audio) line.node.audio.volume = value; }
        // While dragged, the slider follows the pointer, not the value's echo (PipeWire rounds it)
        property real dragLevel: 0
        readonly property real shownLevel: slider.pressed ? dragLevel : level
        Layout.fillWidth: true
        implicitHeight: 50

        WheelHandler { // Scrolling anywhere on the tile steps it, as the old slider did
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => line.apply(Math.max(0, Math.min(1, line.level + (event.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
        LitCapsule { // On, as a tile that's on
            anchors.fill: parent
            opacity: line.muted ? 0 : 1
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
        Rectangle { // Muted: the tiles' faint glass outline
            anchors.fill: parent
            radius: height / 2
            color: line.muted ? Appearance.ink(0.03) : "transparent"
            border { width: 1; color: line.muted ? Appearance.ink(0.1) : "transparent" }
        }
        EdgeLight {
            visible: !line.muted
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 24; rightMargin: 24 }
            strength: 0.35
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 9 }
            spacing: 10
            Rectangle { // The round button, as a wide tile's icon: solid accent with a soft glow, a light tint while muted
                implicitWidth: 38
                implicitHeight: 38
                radius: 19
                color: line.muted ? ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.92)
                    : muteArea.containsPress ? Appearance.colors.colPrimaryActive
                    : muteArea.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                Rectangle { // The glow
                    visible: !line.muted
                    z: -1
                    anchors { fill: parent; margins: -3 }
                    radius: width / 2
                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: line.symbol
                    iconSize: 19
                    fill: 1
                    color: line.muted ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnPrimary
                }
                MouseArea {
                    id: muteArea
                    anchors.fill: parent
                    enabled: line.canMute
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (line.node?.audio) line.node.audio.muted = !line.node.audio.muted
                }
                StyledToolTip {
                    text: line.tip
                    extraVisibleCondition: line.tip !== "" && muteArea.containsMouse
                }
            }
            RowSlider {
                id: slider
                Layout.fillWidth: true
                implicitHeight: 26
                level: line.shownLevel
                opacity: line.muted ? 0.4 : 1
                onMoved: value => {
                    line.dragLevel = value;
                    line.apply(value);
                }
            }
            ValueChip {
                minWidth: 58
                implicitHeight: 32
                textSize: 14
                unit: "%"
                value: Math.round(line.shownLevel * 100)
                dimmed: line.muted
                onAccepted: newValue => line.apply(newValue / 100)
            }
        }
    }
}
