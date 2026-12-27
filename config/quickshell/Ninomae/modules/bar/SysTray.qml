import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
// The tray's icons, left of its button (BarContent). `open`: all of them. Folded, just those of apps with something
// unread, two at most, until you look at the app or open the sidebar
Item {
    id: root
    property bool open: false
    implicitWidth: icons.implicitWidth
    implicitHeight: icons.implicitHeight
    property bool trayOverflowOpen: false
    property var activeMenu: null
    property bool smartTray: Config.options.bar.tray.filterPassive
    // What the tray shows: not the hidden ones (Config's hiddenItems), nor passive ones with `smartTray`
    readonly property list<var> shownItems: SystemTray.items.values.filter(i => !Config.options.bar.tray.hiddenItems.includes(i.id)
        && (!smartTray || i.status !== Status.Passive))
    property list<var> itemsInUserList: shownItems.filter(i => Config.options.bar.tray.pinnedItems.includes(i.id))
    property list<var> itemsNotInUserList: shownItems.filter(i => !Config.options.bar.tray.pinnedItems.includes(i.id))
    property bool invertPins: Config.options.bar.tray.invertPinnedItems
    property list<var> pinnedItems: invertPins ? itemsNotInUserList : itemsInUserList
    property list<var> unpinnedItems: invertPins ? itemsInUserList : itemsNotInUserList
    // ── Which app is which: a tray item, a notification and a window each name theirs their own way ──
    function plain(name) { // "vesktop_status_icon_1", "dev.vencord.Vesktop": "vesktop"
        return String(name ?? "").toLowerCase().replace(/_status_icon_\d+$/, "").split(".").pop().replace(/[^a-z0-9]/g, "");
    }
    function sameApp(names, name) {
        const wanted = plain(name);
        return wanted !== "" && names.some(n => plain(n) === wanted);
    }
    function isFrom(item, appName) { return sameApp([item.id, item.title, item.tooltipTitle], appName); }
    readonly property var callers: Notifications.silent ? []
        : pinnedItems.filter(i => Notifications.unreadApps.some(name => isFrom(i, name))).slice(0, 2)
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
    onUnpinnedItemsChanged: {
        if (unpinnedItems.length == 0) root.closeOverflowMenu();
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
    function closeOverflowMenu() {
        focusGrab.active = false;
    }
    onTrayOverflowOpenChanged: {
        if (root.trayOverflowOpen) {
            root.grabFocus();
        }
    }
    HyprlandFocusGrab {
        id: focusGrab
        active: false
        windows: [trayOverflowLayout.QsWindow?.window, root.activeMenu]
        onCleared: {
            root.trayOverflowOpen = false;
            if (root.activeMenu) {
                root.activeMenu.close();
                root.activeMenu = null;
            }
        }
    }
    Row {
        id: icons
        TraySlot { // The ones kept off the bar: a … with a drawer of them
            shown: root.open && root.unpinnedItems.length > 0
            RippleButton {
                id: trayOverflowButton
                width: 22
                height: 30
                toggled: root.trayOverflowOpen
                property bool containsMouse: hovered
                downAction: () => root.trayOverflowOpen = !root.trayOverflowOpen
                background.implicitWidth: 22
                background.implicitHeight: 22
                background.anchors.centerIn: this
                buttonRadius: 8
                colBackground: "transparent"
                colBackgroundHover: "transparent"
                colRipple: "transparent"
                colBackgroundToggled: "transparent"
                colBackgroundToggledHover: "transparent"
                colRippleToggled: "transparent"
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    iconSize: Appearance.font.pixelSize.normal
                    text: "more_horiz"
                    horizontalAlignment: Text.AlignHCenter
                    color: Appearance.colors.colSubtext
                    opacity: root.trayOverflowOpen || trayOverflowButton.hovered ? 1.0 : 0.6
                    Behavior on opacity {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }
                }
                BarDrawerPopup { // Drops out of the bar like the other bar drawers; opened by clicking the button
                    hangsFrom: trayOverflowButton
                    wanted: root.trayOverflowOpen && root.unpinnedItems.length > 0
                    GridLayout {
                        id: trayOverflowLayout
                        anchors.centerIn: parent
                        columns: Math.ceil(Math.sqrt(root.unpinnedItems.length))
                        columnSpacing: 6
                        rowSpacing: 6
                        Repeater {
                            model: root.unpinnedItems
                            delegate: SysTrayItem {
                                required property SystemTrayItem modelData
                                item: modelData
                                Layout.fillHeight: true
                                onMenuClosed: root.releaseFocus();
                                onMenuOpened: (qsWindow) => root.setExtraWindowAndGrabFocus(qsWindow);
                            }
                        }
                    }
                }
            }
        }
        // Pinned tray icons
        Repeater {
            model: ScriptModel {
                values: root.pinnedItems
            }
            delegate: TraySlot {
                id: slot
                required property SystemTrayItem modelData
                readonly property bool calling: root.callers.includes(modelData)
                shown: root.open || calling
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
