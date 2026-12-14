import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

/**
 * A magnifier: 15 × 15 of the frozen frame's pixels at nearly 10 times, a fine grid, the pixel at `at` framed, and
 * under them where it is (the image's pixels) and, when known, its colour as hex and RGB
 */
Item {
    id: root
    property string source // The frame, as a file URL
    property point at // In the screen's points
    property real pixelRatio: 1
    property string hex: ""
    readonly property int px: Math.round(at.x * pixelRatio)
    readonly property int py: Math.round(at.y * pixelRatio)
    readonly property real cell: 144 / 15
    width: 160
    height: hex !== "" ? 216 : 194
    Rectangle {
        anchors.fill: parent
        radius: 22
        color: Appearance.colors.colGlassUnblurred
        border { width: 1; color: Appearance.colors.colGlassFieldRim }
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
    Row {
        x: 12
        y: 160
        spacing: 7
        Rectangle {
            visible: root.hex !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            radius: 7
            color: root.hex !== "" ? root.hex : "transparent"
            border { width: 1; color: Appearance.ink(0.3) }
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: `${root.px}, ${root.py}`
            font.family: Appearance.font.family.numbers
            font.features: { "tnum": 1 }
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colInk
        }
        StyledText {
            visible: root.hex !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.hex
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
    }
    StyledText { // The colour as RGB, under the hex
        visible: root.hex !== ""
        x: 33
        y: 186
        text: root.hex === "" ? "" : Translation.tr("RGB %1, %2, %3").arg(parseInt(root.hex.slice(1, 3), 16))
            .arg(parseInt(root.hex.slice(3, 5), 16)).arg(parseInt(root.hex.slice(5, 7), 16))
        font.family: Appearance.font.family.numbers
        font.features: { "tnum": 1 }
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtextGlass
    }
}
