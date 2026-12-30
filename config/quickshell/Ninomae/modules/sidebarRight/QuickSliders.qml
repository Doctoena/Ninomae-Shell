import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common.functions

/**
 * The sidebar's sliders, for the volume, brightness and mic as Settings → Sidebar picks: each a box joined to the
 * next, with the accent-tinted circle (Mute for the volume and the mic, grey while muted), then the CapsuleSlider
 * (its % joined to the end, typed in on a click). Scrolling a row steps it 5 %.
 */
Item {
    id: root
    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    readonly property var options: Config.options.sidebar.quickSliders
    readonly property bool showBrightness: options.showBrightness && !!brightnessMonitor
    property bool joinedAbove: false // Something in the stack right over them
    implicitHeight: rows.implicitHeight

    ColumnLayout {
        id: rows
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 2
        SliderLine {
            visible: root.options.showVolume
            first: true
            last: !root.showBrightness && !root.options.showMic
            node: Audio.sink
            symbol: muted ? "volume_off" : "volume_up"
            tip: muted ? Translation.tr("Unmute") : Translation.tr("Mute")
        }
        SliderLine {
            // Only once there's a monitor to control (none yet while Brightness is still finding them)
            visible: root.showBrightness
            first: !root.options.showVolume
            last: !root.options.showMic
            symbol: "light_mode"
            level: root.brightnessMonitor?.brightness ?? 0
            apply: value => root.brightnessMonitor?.setBrightness(value)
        }
        SliderLine {
            visible: root.options.showMic
            first: !root.options.showVolume && !root.showBrightness
            last: true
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
        property bool first: false
        property bool last: false
        property real level: node?.audio?.volume ?? 0
        readonly property bool muted: node?.audio?.muted ?? false
        readonly property bool canMute: node !== null
        // What a drag sets: the device's volume, unless a row says otherwise (brightness)
        property var apply: value => { if (line.node?.audio) line.node.audio.volume = value; }
        // While dragged, the slider follows the pointer, not the value's echo (PipeWire rounds it)
        property real dragLevel: 0
        readonly property real shownLevel: slider.pressed ? dragLevel : level
        Layout.fillWidth: true
        implicitHeight: 46

        WheelHandler { // Scrolling anywhere on the row steps it
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => line.apply(Math.max(0, Math.min(1, line.level + (event.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
        Rectangle { // Its box, round at the stack's ends
            anchors.fill: parent
            topLeftRadius: line.first && !root.joinedAbove ? Appearance.rounding.joinedEnd : Appearance.rounding.joined
            topRightRadius: topLeftRadius
            bottomLeftRadius: line.last ? Appearance.rounding.joinedEnd : Appearance.rounding.joined
            bottomRightRadius: bottomLeftRadius
            color: Appearance.ink(0.045)
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 7; rightMargin: 7 }
            spacing: 12
            Rectangle { // The circle: the accent tint, deeper on hover and press, grey while muted
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: ColorUtils.transparentize(line.muted ? Appearance.colors.colOnLayer3 : Appearance.colors.colPrimary,
                    muteArea.containsPress ? 0.7 : muteArea.containsMouse ? 0.78 : line.muted ? 0.92 : 0.84)
                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: line.symbol
                    iconSize: 18
                    fill: 1
                    color: line.muted ? Appearance.colors.colOnLayer3 : Appearance.colors.colPrimary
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
