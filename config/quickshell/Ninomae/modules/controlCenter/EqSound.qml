import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell.Hyprland

/**
 * What's playing, in soft bars behind the equalizer's curve (EqGraph), each at its own frequency along it. It's heard
 * before the equalizer (AudioBars, the bar's visualizer), so the curve is put on it here: a point pulled up lifts the
 * bars over it. It listens only while the page is on screen and something plays.
 */
Item {
    id: root
    required property var graph // EqGraph: where the frequencies are, and its curve
    // What AudioBars' bands run over (cava's own ends): past them the bars die away to the graph's edges
    readonly property real lowest: 50
    readonly property real highest: 10000
    readonly property int pitch: 14 // A bar and its gap, about
    readonly property int count: Math.max(1, Math.floor(width / pitch))
    readonly property real step: width / count
    // Each bar's place among the bands (0 the bass, 1 the treble) and how much of it shows, by the curve
    readonly property var places: {
        const filters = graph.bands.map(graph.coefficients).filter(k => k !== null);
        return Array.from({ length: count }, (_, i) => {
            const frequency = graph.frequencyAt(x + (i + 0.5) * step);
            const place = Math.log(frequency / lowest) / Math.log(highest / lowest);
            const past = Math.max(0, -place, place - 1);
            return { at: place, share: Math.max(0, 1 - past / 0.2) * Math.pow(10, graph.curveAt(filters, frequency) / 40) };
        });
    }

    // Not with the control centre left open on another workspace
    readonly property bool onScreen: {
        const own = HyprlandData.windowList.find(w => w.title === GlobalStates.controlCenterTitle);
        return !own || Hyprland.monitors.values.some(m => m.activeWorkspace?.id === own.workspace?.id);
    }
    readonly property bool listening: GlobalStates.controlCenterOpen && visible && onScreen
        && (MprisController.activePlayer?.isPlaying ?? false) && AudioBars.usable
    SoundWatch { active: root.listening }

    // All set in one go for each frame of the sound, not a binding each
    function show() {
        for (let i = 0; i < bars.count; i++) {
            const bar = bars.itemAt(i), place = places[i];
            if (bar && place) bar.level = listening ? Math.min(1, AudioBars.levelAt(place.at) * place.share) : 0;
        }
    }
    onListeningChanged: show()
    onPlacesChanged: if (listening) show()
    Connections {
        target: AudioBars
        enabled: root.listening
        function onLevelsChanged() { root.show(); }
    }

    Repeater {
        id: bars
        model: root.count
        Rectangle {
            required property int index
            property real level: 0
            visible: level > 0.01
            x: index * root.step + (root.step - width) / 2
            y: root.height - height
            width: 8
            height: width + (root.height - width) * level
            radius: width / 2
            color: Appearance.colors.colPrimary
            opacity: 0.1 + 0.18 * level
        }
    }
}
