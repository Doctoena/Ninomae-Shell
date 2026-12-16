import qs.services
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Bluetooth
AndroidQuickToggleButton {
    id: root
    name: Translation.tr("Bluetooth")
    // Off, what's connected (its name out of capitals), or not connected
    statusText: !BluetoothStatus.enabled ? Translation.tr("Off")
        : BluetoothStatus.firstActiveDevice ? StringUtils.quietCaps(BluetoothStatus.firstActiveDevice.name) : Translation.tr("Not connected")
    toggled: BluetoothStatus.enabled
    inUse: BluetoothStatus.connected // Tinted while on with nothing connected
    buttonIcon: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
    mainAction: () => {
        if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled; // None: nothing to switch
    }
    altAction: () => {
        root.openMenu()
    }
    StyledToolTip {
        text: (BluetoothStatus.firstActiveDevice ? StringUtils.quietCaps(BluetoothStatus.firstActiveDevice.name) : Translation.tr("Bluetooth"))
            + (BluetoothStatus.activeDeviceCount > 1 ? ` +${BluetoothStatus.activeDeviceCount - 1}` : "")
    }
}
