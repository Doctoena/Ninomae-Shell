import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.services.network
import QtQuick
import QtQuick.Layouts

// A network in range: its signal on a squircle, its name, a lock when it's secured. The line under the name only
// when it says something (Saved, Open, Connecting…). A click connects; one that needs a password asks for it under the name
RowButton {
    id: root
    required property WifiAccessPoint wifiNetwork
    readonly property int strength: wifiNetwork?.strength ?? 0
    readonly property bool connecting: Network.wifiConnectTarget === wifiNetwork && !wifiNetwork?.active
    enabled: !connecting
    current: wifiNetwork?.active ?? false
    text: wifiNetwork?.ssid ?? Translation.tr("Unknown")
    description: wifiNetwork?.active ? Translation.tr("Connected")
        : connecting ? Translation.tr("Connecting…")
        : wifiNetwork?.known ? Translation.tr("Saved")
        : !(wifiNetwork?.isSecure ?? true) ? Translation.tr("Open") : ""
    leading: RowSquircle {
        accent: root.current
        symbol: Network.wifiArcs(root.strength)
        under: "wifi"
    }
    expanded: wifiNetwork?.askingPassword ?? false
    onClicked: Network.connectToWifiNetwork(wifiNetwork)

    MaterialSymbol {
        visible: (root.wifiNetwork?.isSecure && !root.wifiNetwork?.active) ?? false
        text: "lock"
        iconSize: 16
        color: Appearance.colors.colSubtext
    }

    below: ColumnLayout { // Password: why it's asking again over the box, what you typed kept (and chosen) to fix
        Layout.fillWidth: true
        spacing: 8
        RowLayout {
            visible: root.wifiNetwork?.passwordRejected ?? false
            spacing: 6
            MaterialSymbol {
                text: "error"
                iconSize: 16
                fill: 1
                color: Appearance.colors.colError
            }
            StyledText {
                text: Translation.tr("That password didn't work")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colError
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            StyledTextField {
                id: passwordField
                Layout.fillWidth: true
                placeholderText: Translation.tr("Password")
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData
                onAccepted: Network.changePassword(root.wifiNetwork, passwordField.text)
                Connections {
                    target: root
                    function onExpandedChanged() {
                        if (!root.expanded) return;
                        passwordField.forceActiveFocus();
                        passwordField.selectAll();
                    }
                }
            }
            RippleButtonWithIcon {
                materialIcon: "close"
                mainText: Translation.tr("Cancel")
                onClicked: {
                    passwordField.text = "";
                    root.wifiNetwork.askingPassword = false;
                }
            }
            RippleButtonWithIcon {
                materialIcon: "login"
                mainText: Translation.tr("Connect")
                onClicked: Network.changePassword(root.wifiNetwork, passwordField.text)
            }
        }
    }
}
