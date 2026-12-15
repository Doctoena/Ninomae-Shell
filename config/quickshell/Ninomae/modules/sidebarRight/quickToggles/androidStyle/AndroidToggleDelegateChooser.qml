pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common.widgets
import QtQuick
DelegateChooser {
    id: root
    property var panel: null // The AndroidQuickPanel: dragging in edit mode
    property bool editMode: false
    property bool unused: false // In edit mode's list of toggles not in use
    // How big its tiles are (AndroidQuickPanel)
    required property real cellWidth
    required property real cellHeight
    signal openAudioOutputPage()
    signal openAudioInputPage()
    signal openBluetoothPage()
    signal openNightLightPage()
    signal openWifiPage()
    signal openMore(var from)
    role: "type"
    // Each tile reads its size and edit mode from this chooser (AndroidQuickToggleButton)
    DelegateChoice { roleValue: "network"; AndroidNetworkToggle { chooser: root; onOpenMenu: root.openWifiPage() } }
    DelegateChoice { roleValue: "bluetooth"; AndroidBluetoothToggle { chooser: root; onOpenMenu: root.openBluetoothPage() } }
    DelegateChoice { roleValue: "idleInhibitor"; AndroidIdleInhibitorToggle { chooser: root } }
    DelegateChoice { roleValue: "nightLight"; AndroidNightLightToggle { chooser: root; onOpenMenu: root.openNightLightPage() } }
    DelegateChoice { roleValue: "gameMode"; AndroidGameModeToggle { chooser: root } }
    DelegateChoice { roleValue: "screenSnip"; AndroidScreenSnipToggle { chooser: root } }
    DelegateChoice { roleValue: "colorPicker"; AndroidColorPickerToggle { chooser: root } }
    DelegateChoice { roleValue: "mic"; AndroidMicToggle { chooser: root; onOpenMenu: root.openAudioInputPage() } }
    DelegateChoice { roleValue: "audio"; AndroidAudioToggle { chooser: root; onOpenMenu: root.openAudioOutputPage() } }
    DelegateChoice { roleValue: "notifications"; AndroidNotificationToggle { chooser: root } }
    DelegateChoice { roleValue: "powerProfile"; AndroidPowerProfileToggle { chooser: root } }
    DelegateChoice { roleValue: "antiFlashbang"; AndroidAntiFlashbangToggle { chooser: root; onOpenMenu: root.openNightLightPage() } }
    // Outside edit mode the small toggles end with this: the sidebar's menu (Edit quick toggles, the control centre, Settings, Reload)
    DelegateChoice {
        roleValue: "more"
        AndroidQuickToggleButton {
            id: moreButton
            chooser: root
            name: Translation.tr("More")
            buttonIcon: "more_horiz"
            toggled: GlobalStates.sidebarMoreOpen
            mainAction: () => root.openMore(moreButton)
            StyledToolTip { text: Translation.tr("More") }
        }
    }
}
