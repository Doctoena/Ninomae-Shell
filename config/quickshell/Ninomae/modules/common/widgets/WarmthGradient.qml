import qs.modules.common.functions
import QtQuick

// Night light's colours along a slider's track, daylight on the left to candle on the right (6500 K → 1200 K):
// a CapsuleSlider's `trackGradient` in Settings and the control centre. colourAt(fraction) is the colour at a point
// on it, for the knob's ring
Gradient {
    id: root
    orientation: Gradient.Horizontal
    readonly property var colours: [[0, "#fff6ef"], [0.28, "#ffe2c6"], [0.57, "#ffbb7f"], [0.85, "#ff8b27"], [1, "#ff6a00"]]
    function colourAt(f) { // Between the two stops around it
        for (let i = 1; i < colours.length; i++) {
            if (f <= colours[i][0]) {
                const [p0, c0] = colours[i - 1], [p1, c1] = colours[i];
                return Qt.tint(c0, ColorUtils.transparentize(c1, 1 - (f - p0) / (p1 - p0)));
            }
        }
        return colours[colours.length - 1][1];
    }
    GradientStop { position: 0; color: "#fff6ef" }    // 6500 K
    GradientStop { position: 0.28; color: "#ffe2c6" } // 5000 K
    GradientStop { position: 0.57; color: "#ffbb7f" } // 3500 K
    GradientStop { position: 0.85; color: "#ff8b27" } // 2000 K
    GradientStop { position: 1; color: "#ff6a00" }    // 1200 K
}
