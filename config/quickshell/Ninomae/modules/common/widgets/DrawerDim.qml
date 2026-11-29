import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Wayland

/**
 * Dims the screen behind a bar drawer (the power menu, the password prompt). Its own window, under the bar: in the
 * drawer's window it lay under the drawer's glass but not the bar's, so the two didn't match (the drawer's blur is the
 * bar's, only the wallpaper: GlassBlur). Clicks are the drawer window's.
 * Make the drawer's window once `ready`: over a fullscreen window both are on the overlay level, where the later one
 * is on top, so the dim goes first.
 */
Scope {
    id: root
    property bool active: false
    property var screen: null
    property real strength: 0.65 // How dark, all the way out
    property real shown: 0 // 0–1, in step with the drawer
    readonly property bool barShown: GlobalStates.barShownOn(root.screen)
    readonly property bool ready: root.active && (root.barShown || (loader.item?.backingWindowVisible ?? false))
    Loader {
        id: loader
        active: root.active
        sourceComponent: PanelWindow {
            screen: root.screen
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:drawerDim"
            WlrLayershell.layer: root.barShown ? WlrLayer.Top : WlrLayer.Overlay
            color: "transparent"
            mask: Region {}
            anchors { top: true; bottom: true; left: true; right: true }
            Rectangle {
                anchors.fill: parent
                color: ColorUtils.transparentize(Appearance.m3colors.m3background, 1 - root.strength)
                opacity: root.shown
            }
        }
    }
}
