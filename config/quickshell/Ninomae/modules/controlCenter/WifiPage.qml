import qs
import qs.services
import qs.services.network
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking as Networking // Named: its Network type would hide the Network service

// Network: a cable while one's plugged in, then Wi-Fi: the network in use, then the others by signal (a click
// connects, asking for the password in the row). It scans while the page is open. The header's switch is Wi-Fi's
ColumnLayout {
    id: page
    spacing: 14
    readonly property var connected: Network.wifiNetworks.find(n => n.active) ?? null
    readonly property var others: [...Network.wifiNetworks].filter(n => !n.active).sort((a, b) => b.strength - a.strength)
    readonly property var cable: Network.wiredCable
    readonly property bool wired: cable?.connected ?? false
    readonly property string subtitle: wired ? [Translation.tr("Wired"), Network.linkSpeedText(cable.linkSpeed),
            Network.wifiEnabled && connected ? Translation.tr("Wi-Fi on %1").arg(connected.ssid) : ""].filter(s => s).join(" · ")
        : !Network.wifiEnabled ? Translation.tr("Wi-Fi is off")
        // Its row names the network: up here, what else is in range
        : connected ? (others.length === 1 ? Translation.tr("1 other network nearby") : others.length > 1 ? Translation.tr("%1 other networks nearby").arg(others.length)
            : Network.wifiScanning ? "" : Translation.tr("No other networks nearby")) // Available says it's searching
        : Network.wifiScanning ? Translation.tr("Searching…") : Translation.tr("Not connected")
    // The card over the page: the network's QR code, or joining a hidden one
    property Component card: null
    Component { id: shareCard; WifiShareCard { wifiNetwork: page.connected } }
    Component { id: hiddenCard; WifiHiddenCard {} }
    onConnectedChanged: if (card === shareCard) card = null // It was the last network's
    // Everyone has a login of their own (a school's, a company's): no one password to share
    readonly property bool shareable: ![Networking.WifiSecurityType.Wpa3SuiteB192, Networking.WifiSecurityType.Wpa2Eap, Networking.WifiSecurityType.WpaEap,
        Networking.WifiSecurityType.DynamicWep, Networking.WifiSecurityType.Leap].includes(connected?.network?.security)
    readonly property bool hasSwitch: true
    readonly property bool switchChecked: Network.wifiEnabled
    function setSwitch(on) {
        Network.enableWifi(on);
        if (on) Network.rescanWifi();
    }
    Component.onCompleted: if (Network.wifiEnabled) Network.rescanWifi()
    Component.onDestruction: Network.stopScan()

    ContentSection { // The cable: shown while it's plugged in, connected or not
        visible: page.cable !== null
        title: Translation.tr("Wired")
        SettingRow {
            id: wiredRow
            readonly property bool connecting: page.cable?.state === Networking.ConnectionState.Connecting
            text: Translation.tr("Ethernet")
            labelColor: page.wired ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            description: page.wired ? [Translation.tr("Connected"), Network.linkSpeedText(page.cable.linkSpeed)].filter(s => s).join(" · ")
                : connecting ? Translation.tr("Connecting…") : Translation.tr("Plugged in, not connected")
            leading: RowSquircle {
                accent: page.wired
                symbol: "lan"
            }
            LinkButton {
                visible: !wiredRow.connecting
                symbol: page.wired ? "link_off" : "link"
                label: page.wired ? Translation.tr("Disconnect") : Translation.tr("Connect")
                onClicked: page.wired ? page.cable.disconnect() : page.cable.network?.connect()
            }
        }
    }
    PagePlaceholder {
        visible: !Network.wifiEnabled
        icon: "wifi_off"
        text: Translation.tr("Wi-Fi is off")
    }

    ContentSection {
        visible: Network.wifiEnabled && page.connected !== null
        title: page.cable !== null ? Translation.tr("Wi-Fi") : Translation.tr("Connected") // Under Wired: which one
        SettingRow {
            text: page.connected?.ssid ?? ""
            labelColor: Appearance.colors.colPrimary
            description: Translation.tr("%1 % signal · %2").arg(page.connected?.strength ?? 0)
                .arg(page.connected?.isSecure ? page.connected.security : Translation.tr("Open network"))
            leading: RowSquircle {
                accent: true
                symbol: Network.wifiArcs(page.connected?.strength ?? 0)
                under: "wifi"
            }
            Row { // Joined links, Forget in red
                spacing: 2
                LinkButton { // An open network (a café's, a hotel's) may want you to sign in on a web page
                    visible: !(page.connected?.isSecure ?? true)
                    symbol: "open_in_browser"
                    label: Translation.tr("Sign in")
                    onClicked: {
                        Network.openPublicWifiPortal();
                        GlobalStates.controlCenterOpen = false;
                    }
                }
                LinkButton {
                    visible: page.shareable
                    symbol: "qr_code_2"
                    label: Translation.tr("Share")
                    onClicked: page.card = shareCard
                }
                LinkButton {
                    symbol: "link_off"
                    label: Translation.tr("Disconnect")
                    onClicked: page.connected?.network?.disconnect()
                }
                LinkButton {
                    symbol: "delete"
                    label: Translation.tr("Forget")
                    danger: true
                    onClicked: page.connected?.network?.forget()
                }
            }
        }
    }
    ContentSection { // Also while the first search runs, saying so, rather than a gap
        visible: Network.wifiEnabled && (page.others.length > 0 || Network.wifiScanning)
        title: Translation.tr("Available")
        busy: Network.wifiScanning
        StyledText {
            visible: page.others.length === 0
            Layout.margins: 14
            text: Translation.tr("Looking for networks nearby")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtextGlass
        }
        Repeater {
            model: ScriptModel { values: page.others }
            delegate: WifiNetworkItem {
                required property WifiAccessPoint modelData
                wifiNetwork: modelData
            }
        }
    }
    PageLinks {
        links: [{ symbol: "settings_ethernet", label: Translation.tr("Network settings"),
            run: () => Quickshell.execDetached(["bash", "-c", `${Network.ethernet ? Config.options.apps.networkEthernet : Config.options.apps.network}`]) },
            { symbol: "wifi_find", label: Translation.tr("Join a hidden network"), stay: true, run: () => page.card = hiddenCard }]
            .filter(link => !link.stay || Network.wifiEnabled)
    }
}
