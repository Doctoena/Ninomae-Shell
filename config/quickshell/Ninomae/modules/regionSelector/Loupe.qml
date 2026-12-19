import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * A magnifier: 15 × 15 of the frozen frame's pixels at nearly 10 times, a fine grid, the pixel at `at` framed, and
 * under them where it is (the image's pixels)
 */
Item {
    id: root
    property string source // The frame, as a file URL
    property point at // In the screen's points
    property real pixelRatio: 1
    readonly property int px: Math.round(at.x * pixelRatio)
    readonly property int py: Math.round(at.y * pixelRatio)
    readonly property real cell: 144 / 15
    width: 160
    height: 186
    Rectangle {
        anchors.fill: parent
        radius: 22
        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.04)
        border { width: 1; color: Appearance.ink(0.1) }
    }
    Item {
        x: 8
        y: 8
        width: 144
        height: 144
        clip: true
        // The whole frame, loaded once, blown up and slid under the window: a moving clip rect would decode the file
        // again on every mouse move (dragging lagged)
        Image {
            source: root.source
            smooth: false
            mipmap: false
            x: -(root.px - 7) * root.cell
            y: -(root.py - 7) * root.cell
            transform: Scale { xScale: root.cell; yScale: root.cell }
        }
        Repeater { model: 14; Rectangle { required property int index; x: (index + 1) * root.cell; width: 1; height: 144; color: Qt.rgba(0, 0, 0, 0.22) } }
        Repeater { model: 14; Rectangle { required property int index; y: (index + 1) * root.cell; height: 1; width: 144; color: Qt.rgba(0, 0, 0, 0.22) } }
        Rectangle { x: 7 * root.cell - 1; y: 7 * root.cell - 1; width: root.cell + 2; height: root.cell + 2; color: "transparent"; border { width: 2; color: "white" } }
    }
    Rectangle { x: 8; y: 8; width: 144; height: 144; radius: 16; color: "transparent"; border { width: 1; color: Appearance.ink(0.18) } }
    StyledText { // Where it is
        x: 0
        width: root.width
        y: 158
        horizontalAlignment: Text.AlignHCenter
        text: `${root.px}, ${root.py}`
        font.family: Appearance.font.family.numbers
        font.features: { "tnum": 1 }
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: Appearance.colors.colInk
    }
}
