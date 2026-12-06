import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A thick capsule slider (the sidebar's and the control centre's): filled to its level in a lit accent gradient with a
 * light along its top, the symbol on the fill's left end and the figure at the right (it can be typed in). Drag,
 * click or scroll anywhere on it to set it; every step comes out in moved(). `canMute` makes the symbol a button
 * (muteClicked); `dimmed` (muted) dims the fill. `factor` turns the level into the figure (100: 0–1 as a %).
 * `colour` lights it (the accent; the media drawer's volume is white on its cover), `ink` is what sits on the fill.
 */
Item {
    id: root
    property real level: 0
    property color colour: Appearance.colors.colPrimary
    property color ink: Appearance.colors.colOnPrimary
    property bool overDark: false // On a dark card whatever the theme: the figure off the fill is white
    property real from: 0
    property real to: 1
    property real factor: 100
    property string unit: factor === 100 ? "%" : ""
    property string symbol
    property bool canMute: false
    property bool dimmed: false
    property string tip: ""
    property bool wheelEnabled: true
    property real stepSize: 0 // Snaps to it (0: smooth)
    property int decimals: 0 // Of the figure
    property bool showFigure: true // false: the figure is shown beside it instead (Settings' value chip)
    // The left end's corners: -1 round, else this radius (the media drawer's volume, joined to the controls beside it)
    property real startRadius: -1
    property int figureSize: 20 // A size down in the sidebar, and in the media drawer to match its seek bar's times
    readonly property alias pressed: dragArea.pressed
    signal moved(real value)
    signal muteClicked()
    readonly property real inner: width - 6
    // The fill is never less than a round end, which stands for the lowest value: it grows from there, so every value
    // shows (from the end's edge, low values all looked the same)
    readonly property real knob: height - 6
    readonly property real fraction: Math.max(0, Math.min(1, (level - from) / (to - from)))
    Layout.fillWidth: true
    implicitHeight: 42

    function snap(v) { return root.stepSize > 0 ? Math.round(v / root.stepSize) * root.stepSize : v; }
    function set(x) {
        const f = Math.max(0, Math.min(1, (x - 3 - knob / 2) / (inner - knob))); // The fill's end follows the pointer
        root.moved(snap(root.from + f * (root.to - root.from)));
    }

    Rectangle { // The capsule
        anchors.fill: parent
        radius: height / 2
        topLeftRadius: root.startRadius >= 0 ? root.startRadius : radius
        bottomLeftRadius: topLeftRadius
        color: root.overDark ? Qt.rgba(1, 1, 1, 0.04) : Appearance.ink(0.04)
        border { width: 1; color: ColorUtils.transparentize(root.colour, 0.7) }
    }
    Rectangle { // The fill
        id: fill
        x: 3
        y: 3
        height: parent.height - 6
        width: root.knob + (root.inner - root.knob) * root.fraction
        radius: height / 2
        topLeftRadius: root.startRadius >= 0 ? Math.max(2, root.startRadius - 2) : radius
        bottomLeftRadius: topLeftRadius
        opacity: root.dimmed ? 0.45 : 1
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: ColorUtils.transparentize(root.colour, 0.45) }
            GradientStop { position: 1; color: root.colour }
        }
        EdgeLight { // Its top light, fading out before the round ends
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
            strength: 0.55
        }
    }
    MouseArea { // Drag or click anywhere to set it, scroll to step it
        id: dragArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: event => root.set(event.x)
        onPositionChanged: event => { if (pressed) root.set(event.x); }
        onWheel: event => {
            if (!root.wheelEnabled) { event.accepted = false; return; }
            const step = (root.stepSize > 0 ? root.stepSize : (root.to - root.from) * 0.05) * (event.angleDelta.y > 0 ? 1 : -1);
            root.moved(Math.max(root.from, Math.min(root.to, root.level + step)));
        }
    }
    MouseArea { // The symbol: Mute, when it can
        id: muteArea
        x: 3
        y: 3
        width: parent.height - 6
        height: width
        enabled: root.canMute
        hoverEnabled: true
        cursorShape: root.canMute ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.muteClicked()
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Appearance.ink(muteArea.containsPress ? 0.2 : muteArea.containsMouse ? 0.12 : 0)
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.symbol
            iconSize: 19
            fill: 1
            color: root.ink
        }
        StyledToolTip { // A MouseArea has no `hovered`: say when it's pointed at (and shown)
            extraVisibleCondition: root.tip !== "" && root.visible && muteArea.containsMouse
            text: root.tip
        }
    }
    Rectangle { // Pointing at the figure: a soft pill behind it, in what's under it (the ink on the fill); typing, a rim
        id: figurePill
        readonly property bool onFillHere: fill.x + fill.width > figure.x + figure.width / 2
        readonly property color tint: onFillHere ? root.ink : (root.overDark || Appearance.m3colors.darkmode ? "white" : "black")
        visible: root.showFigure
        anchors { fill: figure; leftMargin: -4; rightMargin: -4; topMargin: 2; bottomMargin: 2 }
        radius: height / 2
        color: ColorUtils.transparentize(tint, figure.typing ? 0.82 : 0.88)
        border { width: figure.typing ? 1 : 0; color: ColorUtils.transparentize(tint, 0.5) }
        opacity: figure.hovered || figure.typing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    NumberField {
        id: figure
        visible: root.showFigure
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        plain: true
        boxless: true // The pill above shows pointing and typing
        // Typing, the copy in the ink below is gone: on the fill, the typed figure is in the ink itself
        textColor: typing && figurePill.onFillHere ? root.ink : root.overDark ? "white" : Appearance.colors.colOnLayer1
        textSize: root.figureSize
        unit: root.unit
        value: Math.round(root.level * root.factor)
        from: root.from * root.factor
        to: root.to * root.factor
        decimals: root.decimals
        opacity: root.dimmed ? 0.6 : 1
        onFill: root.overDark && !Appearance.m3colors.darkmode
        fillInk: "white"
        onAccepted: newValue => root.moved(newValue / root.factor)
    }
    Item { // The figure again in the ink, only where the fill is under it: it splits cleanly at the fill's edge
        width: fill.x + fill.width
        height: parent.height
        clip: true
        Loader { // Made only while the fill reaches the figure (most of the time it doesn't)
            active: root.showFigure && !root.dimmed && !figure.typing && fill.x + fill.width > figure.x
            x: figure.x
            y: figure.y
            sourceComponent: NumberField {
                width: figure.width
                height: figure.height
                enabled: false
                plain: true
                boxless: true // Its own hover box showed over the pill, dark (its hover still followed the pointer)
                textSize: root.figureSize
                unit: figure.unit
                value: figure.value
                from: figure.from
                to: figure.to
                decimals: figure.decimals
                onFill: true
                fillInk: root.ink
            }
        }
    }
}
