import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick.Effects
// A tray app: its icon on a small disc, so that different ones look like a set. A click opens the app, a right click
// its menu. `calling`: it has something unread, and gets a dot
MouseArea {
    id: root
    required property SystemTrayItem item
    property bool calling: false
    signal activated()
    signal menuOpened(qsWindow: var)
    signal menuClosed()
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    implicitWidth: 22
    implicitHeight: 22
    cursorShape: Qt.PointingHandCursor
    onPressed: (event) => {
        switch (event.button) {
        case Qt.LeftButton:
            item.activate();
            root.activated();
            break;
        case Qt.RightButton:
            if (item.hasMenu) menu.open();
            break;
        }
        event.accepted = true;
    }
    onEntered: {
        tooltip.text = item.tooltipTitle.length > 0 ? item.tooltipTitle
                : (item.title.length > 0 ? item.title : item.id);
        if (item.tooltipDescription.length > 0) tooltip.text += " • " + item.tooltipDescription;
        if (Config.options.bar.tray.showItemId) tooltip.text += "\n[" + item.id + "]";
    }
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Appearance.ink(root.containsPress ? 0.2 : root.containsMouse ? 0.16 : 0.09)
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }
    Loader {
        id: menu
        function open() {
            if (menu.active) {
                // Already loaded — just call open on the loaded item
                menu.item.open();
            } else {
                menu.active = true;
            }
        }
        active: false
        sourceComponent: SysTrayMenu {
            Component.onCompleted: this.open();
            trayItemMenuHandle: root.item.menu
            appTitle: root.item.tooltipTitle || root.item.title || root.item.id
            appIcon: root.item.icon
            appStatus: root.item.tooltipDescription ?? ""
            trayItem: root.item
            screen: root.QsWindow.window?.screen ?? null
            centerX: root.QsWindow.window ? root.QsWindow.mapFromItem(root, root.width / 2, 0).x : 0
            onMenuOpened: (window) => root.menuOpened(window);
            onMenuClosed: {
                root.menuClosed();
                menu.active = false;
            }
        }
    }
    IconImage {
        id: trayIcon
        visible: !Config.options.bar.tray.monochromeIcons
        source: root.item.icon
        anchors.centerIn: parent
        width: 14
        height: 14
    }
    Loader {
        active: Config.options.bar.tray.monochromeIcons
        anchors.fill: trayIcon
        sourceComponent: MultiEffect { // Desaturate + 10% tint in one pass
            source: trayIcon
            saturation: -0.8
            colorization: 0.1
            colorizationColor: Appearance.colors.colOnLayer0
        }
    }
    Rectangle { // Something unread
        visible: root.calling
        anchors { right: parent.right; top: parent.top; topMargin: -1 }
        width: 8
        height: 8
        radius: 4
        color: Appearance.colors.colError
        border { width: 1.5; color: Appearance.colors.colLayer0 }
    }
    StyledToolTip {
        id: tooltip
        extraVisibleCondition: root.containsMouse
    }
}
