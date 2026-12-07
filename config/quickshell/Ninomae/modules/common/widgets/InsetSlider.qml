import qs.modules.common
import QtQuick
import QtQuick.Layouts
/**
 * The control centre's and Settings' slider (L2): a slim track filled in the accent to its level, a round knob ringed in the accent
 * at the fill's end, a little bigger while it's held. Drag or click anywhere on it; every step comes out in moved(),
 * and `pressed` says when a drag ends. `meter` (0–1 of the track, −1 for none) puts a live level on it, a gate's
 * threshold being the knob: the fill to it goes faint (what's cut), the level is lit past it (let through), grey short of it.
 * With `meterInFill` the level is a darker patch inside the fill instead (a volume with the sound coming through it).
 */
Item {
    id: root
    property real level: 0
    property real from: 0
    property real to: 1
    property real stepSize: 0 // Snaps to it (0: smooth)
    property bool dimmed: false // Muted
    property real meter: -1
    property bool meterInFill: false
    readonly property bool metered: meter >= 0
    readonly property alias pressed: dragArea.pressed
    signal moved(real value)
    Layout.fillWidth: true
    implicitHeight: 24
    readonly property real fraction: to > from ? Math.max(0, Math.min(1, (level - from) / (to - from))) : 0
    readonly property real knob: dragArea.pressed ? 20 : 18
    readonly property real travel: width - 18 // The knob's centre stays on the track

    function snap(v) { return stepSize > 0 ? Math.round(v / stepSize) * stepSize : v; }
    function set(x) {
        const f = Math.max(0, Math.min(1, (x - 9) / travel));
        root.moved(snap(from + f * (to - from)));
    }

    Rectangle { // The track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 6
        radius: 3
        color: Appearance.ink(dragArea.containsMouse ? 0.16 : 0.11)
    }
    Rectangle { // The fill
        anchors.verticalCenter: parent.verticalCenter
        width: 9 + root.travel * root.fraction
        height: 6
        radius: 3
        color: Appearance.colors.colPrimary
        opacity: root.dimmed ? 0.4 : root.metered && !root.meterInFill ? 0.3 : 1
    }
    Rectangle { // The live level, over the fill
        visible: root.metered
        anchors.verticalCenter: parent.verticalCenter
        readonly property real reach: Math.max(0, Math.min(root.meterInFill ? root.fraction : 1, root.meter))
        width: root.travel * reach + (reach > 0 ? 9 : 0)
        height: 6
        radius: 3
        color: root.meterInFill ? Appearance.colors.colOnPrimary
            : root.meter > root.fraction ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
        opacity: root.meterInFill ? 0.35 : 1
        Behavior on width { NumberAnimation { duration: 70 } }
    }
    Rectangle { // The knob
        x: 9 + root.travel * root.fraction - width / 2
        anchors.verticalCenter: parent.verticalCenter
        width: root.knob
        height: width
        radius: width / 2
        color: "white"
        border { width: 3; color: root.dimmed ? Appearance.colors.colSubtext : Appearance.colors.colPrimary }
        Behavior on width { NumberAnimation { duration: 100 } }
    }
    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: mouse => root.set(mouse.x)
        onPositionChanged: mouse => { if (pressed) root.set(mouse.x); }
    }
}
