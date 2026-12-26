import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick

/**
 * The bar's visualizer: the player's sound in ten bars (AudioBars), the bass in the middle and the treble at both ends,
 * growing up and down, brighter the louder. Dots while it's quiet. As wide as the track's steps (TrackSteps), whose
 * place it takes.
 */
Item {
    id: root
    property bool active: false // Showing, with something playing: it listens only then
    property color accent: Appearance.colors.colPrimary
    readonly property int barWidth: 4
    readonly property int pitch: 7 // A bar and its gap
    readonly property int bands: 5
    readonly property int count: bands * 2 // Each band twice, mirrored
    implicitWidth: count * pitch - (pitch - barWidth)
    implicitHeight: 20

    SoundWatch { active: root.active }

    Repeater {
        model: root.count
        Rectangle {
            required property int index
            readonly property real level: AudioBars.groupLevel(index < root.bands ? root.bands - 1 - index : index - root.bands, root.bands)
            x: index * root.pitch
            y: (root.height - height) / 2
            width: root.barWidth
            height: root.barWidth + (root.height - root.barWidth) * level
            radius: width / 2
            color: ColorUtils.transparentize(root.accent, 0.6 * (1 - level))
        }
    }
}
