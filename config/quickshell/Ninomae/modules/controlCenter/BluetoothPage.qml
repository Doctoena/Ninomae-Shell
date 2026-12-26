import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Bluetooth: what's connected, what's paired, then what's in range: the things it knows the kind of (headphones, a
// mouse, a phone…), the rest (lights, a treadmill) folded under "N more nearby". It searches while the page is open
ColumnLayout {
    id: page
    spacing: 14
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter?.enabled ?? false
    // Named devices only (some just show a MAC address): connected, then paired, then the rest
    readonly property var devices: [...Bluetooth.devices.values].filter(device => !/^([0-9A-Fa-f]{2}[-:]){5}[0-9A-Fa-f]{2}$/.test(device.name)).sort((a, b) => (b.connected - a.connected) || (page.known(b) - page.known(a)) || a.name.localeCompare(b.name))
    readonly property var connectedDevices: devices.filter(d => d.connected)
    // Paired = remembered by BlueZ: paired, bonded or trusted (a device can be trusted without a pairing)
    function known(d) { return d.paired || d.bonded || d.trusted; }
    readonly property var pairedDevices: devices.filter(d => known(d) && !d.connected)
    readonly property var nearbyDevices: devices.filter(d => !known(d) && !d.connected)
    readonly property var nearbyKnown: nearbyDevices.filter(d => BluetoothStatus.kindOf(d) !== null)
    readonly property int othersCount: nearbyDevices.length - nearbyKnown.length
    property bool showOthers: false

    readonly property string subtitle: !adapter ? Translation.tr("No Bluetooth adapter")
        : !on ? Translation.tr("Off")
        // The rows name what's connected: up here, what else is in range
        : connectedDevices.length > 0 ? (nearbyDevices.length === 1 ? Translation.tr("1 other device nearby")
            : nearbyDevices.length > 1 ? Translation.tr("%1 other devices nearby").arg(nearbyDevices.length) : "")
        // Nearby says when it's searching; up here, what's paired
        : pairedDevices.length === 1 ? Translation.tr("%1 isn't connected").arg(StringUtils.quietCaps(pairedDevices[0].name))
        : pairedDevices.length > 1 ? Translation.tr("%1 paired, none connected").arg(pairedDevices.length)
        : Translation.tr("Nothing paired yet")
    readonly property bool hasSwitch: adapter !== null
    readonly property bool switchChecked: on
    function setSwitch(enabled) { if (adapter) adapter.enabled = enabled; }

    // Search while the page is open (and from the moment it's turned on here)
    function search() { if (adapter?.enabled) adapter.discovering = true; }
    Component.onCompleted: { search(); BluetoothAudio.refresh(); }
    // Which are connected (as text: the list itself changes with every signal reading while it searches)
    readonly property string connectedKey: connectedDevices.map(d => d.address).join(" ")
    onConnectedKeyChanged: refreshAudio.restart()
    Timer { // A headset's audio device shows up in PipeWire a moment after it connects
        id: refreshAudio
        interval: 1500
        onTriggered: BluetoothAudio.refresh()
    }
    Component.onDestruction: if (adapter?.enabled) adapter.discovering = false
    Connections {
        target: page.adapter
        function onEnabledChanged() { page.search(); }
    }

    PagePlaceholder {
        visible: !page.on
        icon: "bluetooth_disabled"
        text: page.adapter ? Translation.tr("Bluetooth is off") : Translation.tr("No Bluetooth adapter")
    }
    DeviceSection { title: Translation.tr("Connected"); devices: page.connectedDevices }
    DeviceSection { title: Translation.tr("Paired"); devices: page.pairedDevices }
    DeviceSection {
        title: Translation.tr("Nearby")
        devices: page.showOthers ? page.nearbyKnown.concat(page.nearbyDevices.filter(d => !page.nearbyKnown.includes(d))) : page.nearbyKnown
        busy: page.adapter?.discovering ?? false
        folded: page.othersCount
    }
    PageLinks {
        links: [{ symbol: "settings_bluetooth", label: Translation.tr("Bluetooth settings"),
            run: () => Quickshell.execDetached(["bash", "-c", `${Config.options.apps.bluetooth}`]) }]
    }

    component DeviceSection: ContentSection {
        id: section
        required property var devices
        property int folded: 0 // Nearby: how many it doesn't know the kind of, under a row that shows them
        visible: page.on && (devices.length > 0 || folded > 0)
        Repeater {
            model: ScriptModel { values: section.devices }
            delegate: ColumnLayout {
                id: deviceItem
                required property BluetoothDevice modelData
                readonly property var audio: modelData.connected ? BluetoothAudio.modes[modelData.address] ?? null : null
                Layout.fillWidth: true
                spacing: 2
                BluetoothDeviceItem { device: deviceItem.modelData }
                SettingRow { // A headset's mode: the best sound, or the mic on (both must be there to choose)
                    visible: deviceItem.audio?.hq != null && deviceItem.audio?.mic != null
                    text: Translation.tr("Audio")
                    description: deviceItem.audio?.mode === "mic" ? Translation.tr("The mic is on, lower quality for calls")
                        : Translation.tr("Best sound, the mic is off")
                    leading: RowSquircle { symbol: deviceItem.audio?.mode === "mic" ? "headset_mic" : "music_note" }
                    ConfigSelectionArray {
                        Layout.fillWidth: false
                        options: [
                            { displayName: Translation.tr("High quality"), icon: "music_note", value: "hq" },
                            { displayName: Translation.tr("With mic"), icon: "headset_mic", value: "mic" },
                        ]
                        currentValue: deviceItem.audio?.mode ?? ""
                        onSelected: mode => BluetoothAudio.set(deviceItem.modelData.address, mode)
                    }
                }
            }
        }
        RowButton { // The rest in range, folded: how many and what they are; clicked, shown above it (or hidden again)
            visible: section.folded > 0
            text: page.showOthers ? Translation.tr("Hide %1 other devices").arg(section.folded)
                : section.folded === 1 ? Translation.tr("1 more nearby") : Translation.tr("%1 more nearby").arg(section.folded)
            description: page.showOthers ? "" : Translation.tr("Ones that don't say what they are, like lights")
            leading: RowSquircle { symbol: "bluetooth_searching" }
            onClicked: page.showOthers = !page.showOthers
            MaterialSymbol {
                text: page.showOthers ? "expand_less" : "expand_more"
                iconSize: 20
                color: Appearance.colors.colSubtext
            }
        }
    }
}
