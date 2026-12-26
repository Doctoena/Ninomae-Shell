import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
// Settings → Advanced: the apps things open in, expert switches, and a copy of your settings
ContentPage {
    id: page
    DefaultAppsSection {
        Layout.fillWidth: true
    }
    ContentSection {
        title: Translation.tr("Behind the scenes")
        GridLayout {
            Layout.fillWidth: true
            columns: page.width >= 1100 ? 2 : 1
            columnSpacing: 24
            rowSpacing: 0
            uniformCellWidths: true
            ConfigSwitch {
                Layout.fillWidth: true
                text: Translation.tr("Stop other notification daemons")
                option: "conflictKiller.autoKillNotificationDaemons"
                description: Translation.tr("Like dunst or mako: only one can run")
            }
            ConfigSwitch {
                Layout.fillWidth: true
                text: Translation.tr("Stop other system trays")
                option: "conflictKiller.autoKillTrays"
                description: Translation.tr("They'd take the icons from the bar")
            }
            ConfigSwitch {
                Layout.fillWidth: true
                text: Translation.tr("Keep the sidebar loaded")
                option: "sidebar.keepRightSidebarLoaded"
                description: Translation.tr("Opens faster, uses a little more memory")
            }
            ConfigSwitch {
                Layout.fillWidth: true
                text: Translation.tr("Show tray item IDs in tooltips")
                description: Translation.tr("For writing tray rules")
                option: "bar.tray.showItemId"
            }
        }
    }
    ContentSection {
        title: Translation.tr("Your settings")
        BackupRow {}
        SettingRow {
            text: Translation.tr("Settings file")
            description: Translation.tr("Every option, including ones not shown here")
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
