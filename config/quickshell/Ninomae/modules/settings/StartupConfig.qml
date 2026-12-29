import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Settings → Startup: the apps that start when you log in (services/StartupApps.qml), then the ones you could add
ContentPage {
    id: page
    property string opened: "" // The app whose row is open
    property var newTarget: null // What's typed in the search (KeybindTarget's)
    function choose(target, typed) { page.newTarget = target ? Object.assign({}, target, { typed: typed }) : null; } // For KeybindTarget
    function add(id) {
        StartupApps.add(id);
        page.opened = id;
        page.newTarget = null;
    }
    Component.onCompleted: StartupApps.watching = true
    Component.onDestruction: StartupApps.watching = false

    ContentSection {
        title: Translation.tr("Starts when you log in")
        Repeater {
            model: ScriptModel { values: StartupApps.apps.map(a => a.id) } // By id: a row stays itself as what it says changes
            StartupRow {
                required property string modelData
                app: StartupApps.apps.find(a => a.id === modelData) ?? { id: modelData, on: false, how: "window", workspace: 1, offered: false, installed: true, tray: false, running: false, went: "" }
                open: page.opened === modelData
                onClicked: page.opened = open ? "" : modelData
            }
        }
        SettingRow {
            text: "Easy Effects"
            description: Translation.tr("Always starts. The shell needs it for your sound and mic")
            leading: KeybindIcon { size: 32; picture: KeybindInfo.appIcon("com.github.wwmm.easyeffects") }
            MaterialSymbol { Layout.rightMargin: 8; text: "lock"; iconSize: 18; color: Appearance.colors.colSubtextGlass }
        }
    }
    ContentSection {
        title: Translation.tr("Add an app")
        KeybindTarget {
            Layout.fillWidth: true
            Layout.margins: 12
            owner: page
            sites: false
            commands: false
            without: StartupApps.apps.map(a => a.id)
            onPicked: tile => page.add(tile.app)
        }
    }
}
