import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * What a window rule does, on a little screen: your wallpaper, the bar, your layout's windows, and the rule's own
 * where it opens, as big and as see-through as it will be. Drawn as a 16:9 screen, as the rule's % are (a wide
 * screen's 16:9 middle, services/WindowRules.qml). The line under it says the same in words.
 */
ColumnLayout {
    id: root
    property var effects: ({})
    property string icon: "" // The app's
    property string caption: ""
    spacing: 8

    readonly property bool floats: !!(effects.float || effects.size || effects.move || effects.center) && !effects.tile
    readonly property bool full: !!effects.fullscreen
    // A width or height, a left or top, as a part of the screen: from % or pixels, else null
    function part(token, whole) {
        const m = /^(\d+(?:\.\d+)?)(%?)$/.exec(token ?? "");
        return m ? Number(m[1]) / (m[2] ? 100 : whole) : null;
    }
    readonly property var share: {
        const [w, h] = String(effects.size ?? "").trim().split(/\s+/);
        return [Math.min(1, part(w, 2560) ?? 0.5), Math.min(1, part(h, 1440) ?? 0.55)];
    }

    ClippingRectangle {
        id: screen
        Layout.fillWidth: true
        implicitHeight: Math.round(width * 9 / 16)
        radius: Appearance.rounding.inWell
        color: Appearance.colors.colLayer0
        StyledImage {
            anchors.fill: parent
            source: Config.wallpaperPath
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 900 // Fixed: never bound to a size that changes
        }
        Rectangle {
            id: bar
            x: 6
            y: 6
            width: parent.width - 12
            height: 9
            radius: height / 2
            color: Appearance.colors.colLayer0
            opacity: 0.92
        }
        Item {
            id: area
            x: 6
            y: 21
            width: parent.width - 12
            height: parent.height - 27
            Repeater { // The other windows. The main one's place is the rule's own, when it's tiled
                model: TilingLayouts.windows[TilingLayouts.drawn(TilingLayouts.chosen)]
                Rectangle {
                    required property var modelData
                    visible: root.floats || !modelData[4]
                    x: modelData[0] * area.width + 2
                    y: modelData[1] * area.height + 2
                    width: modelData[2] * area.width - 4
                    height: modelData[3] * area.height - 4
                    radius: 6
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.45)
                }
            }
        }
        Rectangle { // The rule's window
            readonly property var main: TilingLayouts.windows[TilingLayouts.drawn(TilingLayouts.chosen)].find(w => w[4])
            readonly property var place: { // x, y, width, height
                const W = screen.width, H = screen.height;
                if (root.full) return [0, 0, W, H];
                if (root.effects.maximize) return [area.x, area.y, area.width, area.height];
                if (!root.floats) return [area.x + main[0] * area.width + 2, area.y + main[1] * area.height + 2, main[2] * area.width - 4, main[3] * area.height - 4];
                const w = root.share[0] * W, h = root.share[1] * H;
                const middle = [(W - w) / 2, (H - h) / 2, w, h];
                if (root.effects.center || !root.effects.move) return middle;
                const [left, top] = String(root.effects.move).trim().split(/\s+/);
                const at = (token, whole, size, pixels, first) => /window_[wh]/.test(token ?? "") ? whole - size - 6
                    : (p => p === null ? (whole - size) / 2 : Math.max(first, p * whole))(root.part(token, pixels));
                return [at(left, W, w, 2560, 6), at(top, H, h, 1440, 21), w, h];
            }
            x: place[0]
            y: place[1]
            width: place[2]
            height: place[3]
            radius: root.full || root.effects.rounding === 0 ? 0 : 8
            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 1 - (parseFloat(root.effects.opacity) || 1))
            border { width: root.full ? 0 : 2; color: Appearance.colors.colPrimary }
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            IconImage {
                anchors.centerIn: parent
                visible: root.icon !== ""
                implicitSize: Math.max(16, Math.min(40, parent.height * 0.4))
                source: root.icon
            }
        }
    }
    StyledText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.caption
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtextGlass
    }
}
