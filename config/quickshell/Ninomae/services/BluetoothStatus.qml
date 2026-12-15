pragma Singleton
pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Bluetooth
import QtQuick
/**
 * Bluetooth status service.
 */
Singleton {
    id: root
    readonly property bool available: Bluetooth.adapters.values.length > 0
    readonly property bool enabled: Bluetooth.defaultAdapter?.enabled ?? false
    readonly property BluetoothDevice firstActiveDevice: Bluetooth.defaultAdapter?.devices.values.find(device => device.connected) ?? null
    readonly property int activeDeviceCount: Bluetooth.defaultAdapter?.devices.values.filter(device => device.connected).length ?? 0
    readonly property bool connected: Bluetooth.devices.values.some(d => d.connected)

    // What a device is, from BlueZ's icon name: [symbol, kind], or null for one it doesn't say (lights, a treadmill)
    readonly property var kinds: [
        ["audio-headset", "headset_mic", Translation.tr("Headset")], ["audio-headphones", "headphones", Translation.tr("Headphones")],
        ["audio", "speaker", Translation.tr("Speaker")], ["input-keyboard", "keyboard", Translation.tr("Keyboard")],
        ["input-mouse", "mouse", Translation.tr("Mouse")], ["input-gaming", "sports_esports", Translation.tr("Controller")],
        ["input-tablet", "stylus", Translation.tr("Tablet")], ["phone", "smartphone", Translation.tr("Phone")],
        ["computer", "computer", Translation.tr("Computer")], ["video-display", "tv", Translation.tr("Display")],
        ["camera", "photo_camera", Translation.tr("Camera")], ["printer", "print", Translation.tr("Printer")],
    ]
    function kindOf(device) {
        const icon = device?.icon ?? "";
        const match = kinds.find(k => icon.startsWith(k[0]));
        return match ? [match[1], match[2]] : null;
    }
}
