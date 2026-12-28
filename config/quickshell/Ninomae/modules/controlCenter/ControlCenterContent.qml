import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.UPower

/**
 * The control centre window's content: its page list on the left (PageMenu: its name at the top, a page each with
 * where it stands, Settings and Collapse at the foot), the open page on the right under Settings' header, with the
 * on/off switch beside Close for Wi-Fi and Bluetooth.
 * A page is a ColumnLayout that can set `subtitle`, and `hasSwitch` / `switchChecked` / setSwitch(on), and `card`, a
 * PageCard to show over it all
 */
Item {
    id: root
    property bool shown: true // Its page is only built while it's shown: Wi-Fi and Bluetooth search while theirs exists
    onShownChanged: if (shown) forceActiveFocus()

    // The pages, fixed: where each stands is kept apart (`statuses`), so a volume step doesn't build the list again
    readonly property var sections: [
        { id: "sound", name: Translation.tr("Sound"), icon: "volume_up", page: "SoundPage.qml" },
        { id: "wifi", name: Translation.tr("Network"), icon: "wifi", page: "WifiPage.qml" }, // Wired, then Wi-Fi
        { id: "bluetooth", name: Translation.tr("Bluetooth"), icon: "bluetooth", page: "BluetoothPage.qml" },
        { id: "display", name: Translation.tr("Display"), icon: "brightness_6", page: "DisplayPage.qml" },
        { id: "power", name: Translation.tr("Power"), icon: "bolt", page: "PowerPage.qml" },
    ]
    // Where each page stands, under its name in the list
    readonly property var statuses: [soundStatus, wifiStatus, bluetoothStatus,
        Hyprsunset.active ? Translation.tr("Night light on") : Translation.tr("Night light off"), powerStatus]
    readonly property string soundStatus: {
        const sink = Audio.sink;
        if (sink?.audio?.muted) return Translation.tr("Muted");
        const name = (sink?.description || sink?.nickname || "").replace(/\s+(Analog|Digital) Stereo.*$/i, "");
        const volume = `${Math.round((sink?.audio?.volume ?? 0) * 100)} %`;
        return /^Built-in Audio/i.test(name) || name === "" ? volume : `${name} · ${volume}`;
    }
    readonly property string wifiStatus: Network.ethernet
        ? [Translation.tr("Wired"), Network.linkSpeedText(Network.wiredDevice.linkSpeed)].filter(s => s).join(" · ")
        : !Network.wifiEnabled ? Translation.tr("Off")
        : Network.networkName || Translation.tr("Not connected")
    readonly property string bluetoothStatus: {
        if (!(Bluetooth.defaultAdapter?.enabled ?? false)) return Translation.tr("Off");
        const on = Bluetooth.devices.values.filter(d => d.connected);
        return on.length === 1 ? on[0].name : on.length > 1 ? Translation.tr("%1 connected").arg(on.length) : Translation.tr("Not connected");
    }
    readonly property string powerStatus: {
        const mode = PowerProfiles.profile === PowerProfile.PowerSaver ? Translation.tr("Power saver")
            : PowerProfiles.profile === PowerProfile.Performance ? Translation.tr("Performance") : Translation.tr("Balanced");
        return Battery.available ? `${mode} · ${Battery.percent} %` : mode;
    }
    readonly property int currentIndex: Math.max(0, sections.findIndex(s => s.id === GlobalStates.controlCenterSection))
    readonly property var current: sections[currentIndex]
    readonly property var page: pageLoader.item
    function close() { GlobalStates.controlCenterOpen = false; }
    function go(step) {
        GlobalStates.controlCenterSection = sections[(currentIndex + step + sections.length) % sections.length].id;
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) root.close();
        else if (event.key === Qt.Key_Tab && event.modifiers & Qt.ControlModifier) root.go(1);
        else if (event.key === Qt.Key_Backtab && event.modifiers & Qt.ControlModifier) root.go(-1);
        else return;
        event.accepted = true;
    }

    RowLayout {
        anchors { fill: parent; margins: 10 }
        spacing: 8

        PageMenu {
            pages: root.sections
            statuses: root.statuses
            currentPage: root.currentIndex
            stateFile: `${FileUtils.trimFileProtocol(Directories.state)}/user/control_centre.json`
            narrow: root.width <= 760
            title: Translation.tr("Control centre")
            subtitle: Translation.tr("Quick settings")
            badgeIcon: "tune"
            footLinks: [{ symbol: "settings", label: Translation.tr("Settings") }]
            onPageChosen: index => GlobalStates.controlCenterSection = root.sections[index].id
            onFootClicked: {
                Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh")]);
                root.close();
            }
        }

        Item { // The open page, straight on the window as Settings'
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            SettingsHeader {
                id: header
                z: 1
                anchors { top: parent.top; topMargin: 20 - 10 * slim } // Close sits as far from the top edge as from the right
                // Draws in to one line as the page scrolls under it, naming the section you're in, as Settings'. Another page: it glides
                slim: Math.max(0, Math.min(1, flick.contentY / flick.headerRoom))
                Behavior on slim { enabled: pageLoader.status !== Loader.Ready; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                section: {
                    let now = "";
                    for (const child of root.page?.children ?? [])
                        if (child instanceof ContentSection && child.visible && pageLoader.y + child.y + 14 < flick.contentY) now = child.title;
                    return now;
                }
                width: Appearance.pageColumnWidth(parent.width - 40)
                x: (parent.width - width) / 2
                page: ({ name: root.current.name, icon: root.current.icon,
                    description: root.page?.subtitle ?? "" })
                searchable: false
                onCloseClicked: root.close()
                StyledSwitch {
                    visible: root.page?.hasSwitch ?? false
                    checked: root.page?.switchChecked ?? false
                    onClicked: root.page.setSwitch(checked)
                }
            }
            StyledFlickable {
                id: flick
                readonly property real headerRoom: 28 // How much lower the header is before the page scrolls
                anchors { top: parent.top; left: parent.left; right: parent.right; bottom: parent.bottom; topMargin: 10 + header.slimHeight + 10 } // Under it at its slimmest
                contentHeight: {
                    const all = headerRoom + pageLoader.height + 24;
                    return all > height ? Math.max(all, height + headerRoom) : all; // Scrolls at all: far enough for the header to draw in
                }
                clip: true
                Loader {
                    id: pageLoader
                    x: (flick.width - width) / 2
                    y: flick.headerRoom
                    width: Appearance.pageColumnWidth(flick.width - 40)
                    active: root.shown
                    // Built in the background: the window shows at once and the page fades in as it's ready (Wi-Fi's
                    // list of networks could hold the window back for a quarter of a second)
                    asynchronous: true
                    opacity: status === Loader.Ready ? 1 : 0
                    Behavior on opacity {
                        enabled: pageLoader.status === Loader.Ready
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }
                    source: root.current.page
                    onSourceChanged: flick.contentY = 0
                }
            }
            Rectangle { // The page has gone under the header: a fine line between them
                anchors { top: flick.top; horizontalCenter: parent.horizontalCenter }
                width: header.width
                height: 1
                color: Appearance.ink(0.12)
                opacity: Math.max(0, Math.min(1, (flick.contentY - flick.headerRoom) / 20))
                visible: opacity > 0
            }
        }
    }
    Loader { // The page's card, over it all
        id: cardLoader
        anchors.fill: parent
        focus: true
        sourceComponent: root.page?.card ?? null
        onLoaded: item.forceActiveFocus()
        onItemChanged: if (!item && root.shown) root.forceActiveFocus()
        Connections {
            target: cardLoader.item
            function onClosed() { if (root.page) root.page.card = null; }
        }
    }
}
