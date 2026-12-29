import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/** A small screen on Settings → Startup: a window under the bar, a dot in the bar's tray, or a workspace's `number`. */
Rectangle {
    id: root
    property string kind: "window" // window, tray or workspace
    property int number: 0
    property bool chosen: false
    property bool hovered: false
    readonly property color tone: chosen ? Appearance.colors.colPrimary : Appearance.ink(hovered ? 0.6 : 0.42)
    implicitWidth: kind === "workspace" ? 42 : 58
    implicitHeight: kind === "workspace" ? 28 : 34
    radius: 7
    color: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : ColorUtils.transparentize(Appearance.m3colors.m3background, 0.35)
    border { width: chosen ? 1.5 : 1; color: chosen ? Appearance.colors.colPrimary : Appearance.ink(hovered ? 0.3 : 0.16) }
    Behavior on color { ColorAnimation { duration: 120 } }
    Rectangle { // The bar
        visible: root.kind !== "workspace"
        x: 5; y: 4
        width: parent.width - 10
        height: 4
        radius: 2
        color: Appearance.ink(0.18)
    }
    Rectangle {
        visible: root.kind === "tray"
        x: parent.width - 17; y: 3
        width: 6; height: 6; radius: 3
        color: root.tone
    }
    Rectangle {
        visible: root.kind === "window"
        x: 13; y: 12
        width: parent.width - 26
        height: parent.height - 17
        radius: 3
        color: root.tone
    }
    StyledText {
        visible: root.kind === "workspace"
        anchors.centerIn: parent
        text: root.number
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: root.chosen ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
    }
}
