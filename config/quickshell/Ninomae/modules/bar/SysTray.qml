import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
// The tray's icons, left of its button (BarContent). `open`: all of them. Folded, just those of apps with something
// unread, two at most, until you look at the app or open the sidebar (none with Config's showUnread off)
Item {
    id: root
    property bool open: false
    implicitWidth: icons.implicitWidth
    implicitHeight: icons.implicitHeight
    property var activeMenu: null
    // What the tray shows: not the hidden ones (Config's hiddenItems), nor passive ones with its filterPassive
    readonly property list<var> shownItems: SystemTray.items.values.filter(i => !Config.options.bar.tray.hiddenItems.includes(i.id)
        && (!Config.options.bar.tray.filterPassive || i.status !== Status.Passive))
    // ── Which app is which: a tray item, a notification and a window each name theirs their own way ──
    function plain(name) { // "vesktop_status_icon_1", "dev.vencord.Vesktop": "vesktop"
        return String(name ?? "").toLowerCase().replace(/_status_icon_\d+$/, "").split(".").pop().replace(/[^a-z0-9]/g, "");
    }
    function sameApp(names, name) {
        const wanted = plain(name);
        return wanted !== "" && names.some(n => plain(n) === wanted);
    }
    function isFrom(item, appName) { return sameApp([item.id, item.title, item.tooltipTitle], appName); }
    // With something unread: each has a dot, and the first two are out while it's folded
    readonly property var callers: Notifications.silent || !Config.options.bar.tray.showUnread ? []
        : shownItems.filter(i => Notifications.unreadApps.some(name => isFrom(i, name)))
    // Its window in front counts as looking at it
    readonly property string frontApp: ToplevelManager.activeToplevel?.appId ?? ""
    function lookedAt() {
        Notifications.unreadApps.filter(name => sameApp([frontApp], name)).forEach(name => Notifications.markSeen(name));
    }
    onFrontAppChanged: lookedAt()
    Connections {
        target: Notifications
        function onUnreadAppsChanged() { Qt.callLater(root.lookedAt); } // Not while it's being worked out
    }
    function grabFocus() {
        focusGrab.active = true;
    }
    function setExtraWindowAndGrabFocus(window) {
        root.activeMenu = window;
        root.grabFocus();
    }
    function releaseFocus() {
        focusGrab.active = false;
    }
    HyprlandFocusGrab {
        id: focusGrab
        active: false
        windows: [root.activeMenu]
        onCleared: {
            if (root.activeMenu) {
                root.activeMenu.close();
                root.activeMenu = null;
            }
        }
    }
    Row {
        id: icons
        Repeater {
            model: ScriptModel {
                values: root.shownItems
            }
            delegate: TraySlot {
                id: slot
                required property SystemTrayItem modelData
                readonly property bool calling: root.callers.includes(modelData)
                shown: root.open || root.callers.slice(0, 2).includes(modelData)
                SysTrayItem {
                    anchors.verticalCenter: parent.verticalCenter
                    item: slot.modelData
                    calling: slot.calling
                    onActivated: Notifications.unreadApps.filter(name => root.isFrom(item, name)).forEach(name => Notifications.markSeen(name))
                    onMenuClosed: root.releaseFocus()
                    onMenuOpened: qsWindow => root.setExtraWindowAndGrabFocus(qsWindow)
                }
            }
        }
    }
}
