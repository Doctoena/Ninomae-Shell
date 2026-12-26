import qs.modules.common
import qs.modules.common.functions
import qs.services
import QtQuick

/**
 * How far through a track, in steps (the media drawer, the bar's player): `count` of them lit to `fraction`, the newest
 * solid with a soft glow that glides to it and goes out while paused. Whole pixels, so every step is as sharp.
 * With `moves` they're a visualizer too: each as tall as its part of the player's sound (AudioBars), the bass in the
 * middle and the treble at both ends, back to full steps once it stops.
 */
Item {
    id: root
    property int count: 10
    property real fraction: 0
    property color accent: Appearance.colors.colPrimary
    property color unlit: Qt.rgba(1, 1, 1, 0.12) // For a dark card, whatever the theme
    property bool playing: true
    property bool moves: false
    property real loudHeight: 24 // The tallest a moving step gets
    readonly property int spacing: 3
    readonly property int pitch: 7 // A step and its gap
    readonly property int lit: Math.max(1, Math.round(count * fraction))
    implicitWidth: count * pitch - spacing
    implicitHeight: 16

    SoundWatch { active: root.moves }
    // From full steps to the sound's heights and back; full until the first sound comes in
    property alias moving: glide.width
    Item {
        id: glide
        visible: false
        width: root.moves && AudioBars.levels.length > 0 ? 1 : 0
        Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    }
    function stepHeight(index) {
        if (moving === 0) return height;
        const rest = pitch - spacing; // A dot
        const outward = Math.abs(2 * index - (count - 1)) / Math.max(1, count - 1);
        return height + (rest + (loudHeight - rest) * AudioBars.levelAt(outward) - height) * moving;
    }

    Rectangle { // The newest step's glow (one, gliding to it)
        x: (root.lit - 1) * root.pitch - 3
        y: (root.height - height) / 2
        width: root.pitch - root.spacing + 6
        height: root.stepHeight(root.lit - 1) + 6
        radius: width / 2
        color: ColorUtils.transparentize(root.accent, 0.7)
        opacity: root.playing ? 1 : 0
        Behavior on x { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Behavior on opacity { NumberAnimation { duration: 200 } }
    }
    Repeater {
        model: root.count
        Rectangle {
            required property int index
            x: index * root.pitch
            y: (root.height - height) / 2
            width: root.pitch - root.spacing
            height: root.stepHeight(index)
            radius: width / 2
            color: index >= root.lit ? root.unlit
                : index === root.lit - 1 ? root.accent : ColorUtils.transparentize(root.accent, 0.4)
        }
    }
}
