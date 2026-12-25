import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * How far through a track, in steps (the media drawer, the bar's player): `count` of them lit to `fraction`, the newest
 * solid with a soft glow that glides to it and goes out while paused. Whole pixels, so every step is as sharp.
 */
Item {
    id: root
    property int count: 10
    property real fraction: 0
    property color accent: Appearance.colors.colPrimary
    property color unlit: Qt.rgba(1, 1, 1, 0.12) // For a dark card, whatever the theme
    property bool playing: true
    readonly property int spacing: 3
    readonly property int pitch: 7 // A step and its gap
    readonly property int lit: Math.max(1, Math.round(count * fraction))
    implicitWidth: count * pitch - spacing
    implicitHeight: 16

    Rectangle { // The newest step's glow (one, gliding to it)
        x: (root.lit - 1) * root.pitch - 3
        y: -3
        width: root.pitch - root.spacing + 6
        height: root.height + 6
        radius: width / 2
        color: ColorUtils.transparentize(root.accent, 0.7)
        opacity: root.playing ? 1 : 0
        Behavior on x { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Behavior on opacity { NumberAnimation { duration: 200 } }
    }
    Row {
        spacing: root.spacing
        Repeater {
            model: root.count
            Rectangle {
                required property int index
                width: root.pitch - root.spacing
                height: root.height
                radius: width / 2
                color: index >= root.lit ? root.unlit
                    : index === root.lit - 1 ? root.accent : ColorUtils.transparentize(root.accent, 0.4)
            }
        }
    }
}
