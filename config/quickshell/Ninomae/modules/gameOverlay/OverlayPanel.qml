import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// The in-game overlay's panel: near-solid glass with the bar's edge light (no blur behind it: that would cost the
// game a little every frame). Clicks on it don't reach the backdrop (which closes the overlay)
Rectangle {
    radius: 26
    color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.08)
    border { width: 1; color: Qt.rgba(1, 1, 1, 0.1) }
    EdgeLight {
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 26; rightMargin: 26 }
        strength: 0.35
    }
    MouseArea { anchors.fill: parent }
}
