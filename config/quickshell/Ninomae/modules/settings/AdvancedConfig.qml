import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
// Settings → Advanced: the apps the shell's buttons open, and expert switches
ContentPage {
    // An app the shell opens, as the command it runs. A shipped "launch_first_available.sh a b" (the first of
    // those that's installed) shows as its first app: typing another command replaces the whole thing
    component AppRow: SettingRow {
        id: appRow
        required property string key // In apps
        property string alsoKey: "" // Set to the same command too
        readonly property string command: Config.options.apps[key] ?? ""
        readonly property string shown: command.includes("launch_first_available.sh")
            ? (command.match(/"([^"]+)"/)?.[1] ?? command) : command
        Layout.fillWidth: true
        ChipField {
            icon: "terminal"
            Layout.preferredWidth: 320
            text: appRow.shown
            onEditingFinished: {
                const typed = text.trim();
                if (typed !== "" && typed !== appRow.shown) {
                    Config.options.apps[appRow.key] = typed;
                    if (appRow.alsoKey) Config.options.apps[appRow.alsoKey] = typed;
                }
                cursorPosition = 0;
            }
            Component.onCompleted: cursorPosition = 0
        }
    }
    ContentSection {
        title: Translation.tr("Default apps")
        icon: "apps"
        spacing: 10
        AppRow {
            key: "network"
            alsoKey: "networkEthernet" // The same button on a wired connection
            text: Translation.tr("Network settings")
            description: Translation.tr("What the control centre's Network settings link opens")
        }
        AppRow {
            key: "bluetooth"
            text: Translation.tr("Bluetooth settings")
            description: Translation.tr("What the control centre's Bluetooth settings link opens")
        }
        AppRow {
            key: "volumeMixer"
            text: Translation.tr("Volume mixer")
            description: Translation.tr("What the control centre's Advanced mixer link opens")
        }
        AppRow {
            key: "taskManager"
            text: Translation.tr("Task manager")
            description: Translation.tr("What the session screen's Tasks opens")
        }
    }
    ContentSection {
        title: Translation.tr("Expert")
        icon: "code"
        spacing: 10
        ConfigSwitch {
            text: Translation.tr("Stop other notification daemons")
            option: "conflictKiller.autoKillNotificationDaemons"
            tooltip: Translation.tr("Only one app can show notifications, so others (dunst, mako…) are closed")
        }
        ConfigSwitch {
            text: Translation.tr("Stop other system trays")
            option: "conflictKiller.autoKillTrays"
            tooltip: Translation.tr("Other tray apps would take the tray icons away from the bar")
        }
        ConfigSwitch {
            text: Translation.tr("Keep the sidebar loaded")
            option: "sidebar.keepRightSidebarLoaded"
            tooltip: Translation.tr("Opens faster, uses a little more memory")
        }
        ConfigSwitch {
            text: Translation.tr("Show tray item IDs in tooltips")
            description: Translation.tr("Each icon's ID when you point at it, for writing tray rules")
            option: "bar.tray.showItemId"
        }
        SettingRow {
            text: Translation.tr("Shell config file")
            tooltip: Translation.tr("Every option, including ones not shown here")
            RippleButtonWithIcon { // Copied: says so for a moment
                id: copyButton
                property bool copied: false
                materialIcon: copied ? "check" : "content_copy"
                mainText: copied ? Translation.tr("Copied") : Translation.tr("Copy path")
                onClicked: { Quickshell.clipboardText = Directories.shellConfigPath; copied = true; copiedTimer.restart(); }
                Timer { id: copiedTimer; interval: 1500; onTriggered: copyButton.copied = false }
            }
            RippleButtonWithIcon {
                materialIcon: "edit"
                mainText: Translation.tr("Open")
                onClicked: Qt.openUrlExternally(Directories.shellConfigPath)
            }
        }
    }
}
