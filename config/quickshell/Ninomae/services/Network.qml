pragma Singleton
pragma ComponentBehavior: Bound
// Took many bits from https://github.com/caelestia-dots/shell (GPLv3)
import Quickshell
import Quickshell.Networking
import QtQuick
import qs
import qs.services.network
/**
 * Network state and Wi-Fi control, from Quickshell.Networking (NetworkManager over D-Bus). Event
 * driven: no nmcli processes. Wi-Fi scanning only runs while the Wi-Fi dialog is open.
 */
Singleton {
    id: root
    readonly property WifiDevice wifiDevice: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property WiredDevice wiredDevice: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected)
        ?? null
    // A cable plugged in, connected or not (the control centre's Network page shows it), and its speed in words
    readonly property WiredDevice wiredCable: wiredDevice
        ?? Networking.devices.values.find(d => d.type === DeviceType.Wired && d.hasLink) ?? null
    function linkSpeedText(mbps) {
        return !(mbps > 0) ? "" : mbps >= 1000 ? `${Math.round(mbps / 100) / 10} Gb/s` : `${mbps} Mb/s`;
    }
    readonly property bool limited: Networking.connectivity === NetworkConnectivity.Limited
        || Networking.connectivity === NetworkConnectivity.Portal

    readonly property bool ethernet: wiredDevice !== null
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifi: (wifiDevice?.connected ?? false) && !limited
    property bool wifiScanning: false
    property WifiAccessPoint wifiConnectTarget
    readonly property list<WifiAccessPoint> wifiNetworks: networkVariants.instances
    readonly property WifiAccessPoint active: wifiNetworks.find(n => n.active) ?? null
    readonly property string wifiStatus: !Networking.wifiEnabled || !wifiDevice ? "disabled"
        : wifiDevice.connected ? (limited ? "limited" : "connected")
        : wifiDevice.state === ConnectionState.Connecting ? "connecting"
        : "disconnected"
    readonly property string networkName: ethernet ? (wiredDevice.network?.name ?? "") : (active?.ssid ?? "")
    readonly property int networkStrength: active?.strength ?? 0
    // The bars for a signal (0–100): the sidebar's toggle, and each network in the control centre
    function wifiBars(strength) {
        return strength > 83 ? "signal_wifi_4_bar" : strength > 67 ? "network_wifi" : strength > 50 ? "network_wifi_3_bar"
            : strength > 33 ? "network_wifi_2_bar" : strength > 17 ? "network_wifi_1_bar" : "signal_wifi_0_bar";
    }
    // The same as arcs lit over faint ones, which stay clean when small (the bar's icon). Nothing lit without a signal
    readonly property bool showsBars: !root.ethernet && root.wifiEnabled
    readonly property string wifiArcs: networkStrength > 67 ? "wifi" : networkStrength > 33 ? "wifi_2_bar" : networkStrength > 0 ? "wifi_1_bar" : ""
    property string materialSymbol: root.ethernet
        ? "lan"
        : root.wifiEnabled
            ? root.wifiBars(root.networkStrength)
            : (root.wifiStatus === "connecting")
                ? "signal_wifi_statusbar_not_connected"
                : (root.wifiStatus === "disconnected")
                    ? "wifi_find"
                    : (root.wifiStatus === "disabled")
                        ? "signal_wifi_off"
                        : "signal_wifi_bad"

    // Control
    function enableWifi(enabled = true): void {
        Networking.wifiEnabled = enabled;
    }
    function toggleWifi(): void {
        enableWifi(!wifiEnabled);
    }
    // Scans while the control centre's Wi-Fi page is open (NetworkManager rescans on its own while the scanner is on);
    // the progress bar shows for the first pass
    property bool scanRequested: false
    function rescanWifi(): void {
        root.scanRequested = true;
        root.wifiScanning = true;
        scanningTimer.restart();
    }
    function stopScan(): void {
        root.scanRequested = false;
        root.wifiScanning = false;
    }
    Binding {
        target: root.wifiDevice
        when: root.wifiDevice !== null
        property: "scannerEnabled"
        value: root.scanRequested && (GlobalStates?.controlCenterOpen ?? false) // While its Wi-Fi page is open
    }
    Timer {
        id: scanningTimer
        interval: 4000
        onTriggered: root.wifiScanning = false
    }
    function connectToWifiNetwork(accessPoint: WifiAccessPoint): void {
        accessPoint.askingPassword = false;
        // A secured network with no saved profile can't connect without its password: ask first
        if (accessPoint.isSecure && !accessPoint.known) {
            accessPoint.askingPassword = true;
            return;
        }
        root.wifiConnectTarget = accessPoint;
        accessPoint.network.connect();
    }
    function openPublicWifiPortal() {
        Quickshell.execDetached(["xdg-open", "https://nmcheck.gnome.org/"]) // From some StackExchange thread, seems to work
    }
    // Connects with this password (saved with the network's profile, or a new one)
    function changePassword(accessPoint: WifiAccessPoint, password: string, username = ""): void {
        accessPoint.askingPassword = false;
        root.wifiConnectTarget = accessPoint;
        accessPoint.network.connectWithPsk(password);
    }

    Variants {
        id: networkVariants
        model: (root.wifiDevice?.networks.values ?? []).filter(n => n.name.length > 0) // Hidden networks have no name
        WifiAccessPoint {
            id: accessPoint
            required property WifiNetwork modelData
            network: modelData
            onConnectFinished: needsPassword => {
                if (root.wifiConnectTarget === accessPoint) root.wifiConnectTarget = null;
                accessPoint.askingPassword = needsPassword;
            }
        }
    }
}
