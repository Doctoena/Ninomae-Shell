import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * The sidebar's sliders (S2b): each the shared thick capsule slider (LitSlider), for the volume, brightness and mic
 * as Settings → Sidebar picks. The volume and mic symbols are Mute (the fill dims while muted).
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

    // A row: the shared capsule slider (LitSlider), its symbol Mute when it's a sound device
    component SliderLine: LitSlider {
        id: line
        figureSize: Appearance.font.pixelSize.small // A size down: the bars read first
        property var node: null // A PipeWire device: volume and mute come from it
        readonly property bool muted: node?.audio?.muted ?? false
        // What a drag sets: the device's volume, unless a row says otherwise (brightness)
        property var apply: value => { if (line.node?.audio) line.node.audio.volume = value; }
        level: node?.audio?.volume ?? 0
        dimmed: muted
        canMute: node !== null
        onMoved: value => line.apply(value)
        onMuteClicked: if (line.node?.audio) line.node.audio.muted = !line.node.audio.muted
    }
}
