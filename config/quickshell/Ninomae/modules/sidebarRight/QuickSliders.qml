import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common.functions

/**
 * The sidebar's sliders (F3a6), for the volume, brightness and mic as Settings → Sidebar picks: each the control
 * centre's level row without its name: the solid accent circle (Mute for the volume and the mic, the light tint while
 * muted), then the CapsuleSlider (the slim knob slider in a soft capsule, its % joined to the end, typed in on a click).
 * A hairline between the rows. Scrolling a row steps it 5 %. Straight on the controls well, or inside the player's
 * card while music plays (SidebarMedia, withSliders).
 */
Item {
    id: root
    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    readonly property var options: Config.options.sidebar.quickSliders
    readonly property bool showBrightness: options.showBrightness && !!brightnessMonitor
    implicitHeight: rows.implicitHeight

    ColumnLayout {
        id: rows
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 0
        SliderLine {
            visible: root.options.showVolume
            first: true
            node: Audio.sink
            symbol: muted ? "volume_off" : "volume_up"
            tip: muted ? Translation.tr("Unmute") : Translation.tr("Mute")
        }
        SliderLine {
            // Only once there's a monitor to control (none yet while Brightness is still finding them)
            visible: root.showBrightness
            first: !root.options.showVolume
            symbol: "light_mode"
            level: root.brightnessMonitor?.brightness ?? 0
            apply: value => root.brightnessMonitor?.setBrightness(value)
        }
        SliderLine {
            visible: root.options.showMic
            first: !root.options.showVolume && !root.showBrightness
            node: Audio.source
            symbol: muted ? "mic_off" : "mic"
            tip: muted ? Translation.tr("Unmute the mic") : Translation.tr("Mute the mic")
        }
    }

    // A row: the circle (Mute when it's a sound device), the slider with its % joined
    component SliderLine: Item {
        id: line
        property var node: null // A PipeWire device: volume and mute come from it
        property string symbol
        property string tip: ""
        property bool first: false // No hairline above it
        property real level: node?.audio?.volume ?? 0
        readonly property bool muted: node?.audio?.muted ?? false
        readonly property bool canMute: node !== null
        // What a drag sets: the device's volume, unless a row says otherwise (brightness)
        property var apply: value => { if (line.node?.audio) line.node.audio.volume = value; }
        // While dragged, the slider follows the pointer, not the value's echo (PipeWire rounds it)
        property real dragLevel: 0
        readonly property real shownLevel: slider.pressed ? dragLevel : level
        Layout.fillWidth: true
        implicitHeight: 52

        WheelHandler { // Scrolling anywhere on the row steps it
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => line.apply(Math.max(0, Math.min(1, line.level + (event.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
        Rectangle { // The hairline between rows, from the slider's start
            visible: !line.first
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 54; rightMargin: 6 }
            height: 1
            color: Appearance.ink(0.08)
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
            spacing: 12
            Rectangle { // The circle, as the control centre's: solid accent with a soft glow, the light tint while muted
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: line.muted ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86)
                    : muteArea.containsPress ? Appearance.colors.colPrimaryActive
                    : muteArea.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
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
                    iconSize: 18
                    fill: 1
                    color: line.muted ? Appearance.colors.colPrimary : Appearance.colors.colOnPrimary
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
            CapsuleSlider {
                id: slider
                level: line.shownLevel
                figureScale: 100
                unit: "%"
                dimmed: line.muted
                onMoved: value => {
                    line.dragLevel = value;
                    line.apply(value);
                }
                onAccepted: figure => line.apply(figure / 100)
            }
        }
    }
}
