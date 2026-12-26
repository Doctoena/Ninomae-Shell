import qs.modules.common
import QtQuick
import QtQuick.Layouts

/**
 * A slider and its figure as joined pieces (Settings, the control centre): the slim knob slider (InsetSlider) in a
 * soft capsule, round on the left, and its figure (InsetFigure, typed in on a click) in a pill joined to its end, 3 px
 * apart with 5 px corners where they meet, as the bar's pieces join. The capsule takes what the figure leaves, so rows
 * of one width line up. moved(level) at every step, accepted(figure) for a typed figure (in the figure's own units:
 * `figureValue` and the like, by default the level times `figureScale`).
 */
RowLayout {
    id: root
    property real level: 0
    property string zeroText: "" // The figure's, for a 0 that means something (InsetFigure's)
    property real from: 0
    property real to: 1
    property real stepSize: 0
    property string unit: ""
    property int decimals: 0
    property real figureWidth: 78 // Room for "1000 ms". Fixed: one that grew once laid out ("100 %") squeezed the slider to nothing
    property bool dimmed: false // Muted
    property real meter: -1 // A live level on the track (InsetSlider's)
    property alias trackGradient: slider.trackGradient // Colours on the track instead of a fill (InsetSlider's)
    property alias knobRing: slider.knobRing
    property real figureScale: 1 // 100: a 0–1 level shown as a percentage
    property real figureValue: Math.round(level * figureScale * Math.pow(10, decimals)) / Math.pow(10, decimals)
    property real figureFrom: from * figureScale
    property real figureTo: to * figureScale
    property real figureStep: stepSize > 0 ? stepSize * figureScale : 1
    readonly property alias pressed: slider.pressed
    signal moved(real value)
    signal accepted(real figure)
    Layout.fillWidth: true
    spacing: 3

    Rectangle { // The slider's capsule
        Layout.fillWidth: true
        implicitHeight: 32
        topLeftRadius: 16
        bottomLeftRadius: 16
        topRightRadius: 5 // Where it meets the figure's pill
        bottomRightRadius: 5
        color: Appearance.ink(0.045)
        border { width: 1; color: Appearance.ink(0.08) }
        InsetSlider {
            id: slider
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 10; rightMargin: 10 }
            level: root.level
            from: root.from
            to: root.to
            stepSize: root.stepSize
            dimmed: root.dimmed
            meter: root.meter
            onMoved: value => root.moved(value)
        }
    }
    InsetFigure {
        Layout.fillWidth: false
        Layout.preferredWidth: root.figureWidth
        joined: true
        unit: root.unit
        zeroText: root.zeroText
        value: root.figureValue
        from: root.figureFrom
        to: root.figureTo
        stepSize: root.figureStep
        decimals: root.decimals
        dimmed: root.dimmed
        onAccepted: newValue => root.accepted(newValue)
    }
}
