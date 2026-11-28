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
 */
Item {
    id: root
    property real level: 0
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
    readonly property alias pressed: dragArea.pressed
    signal moved(real value)
    signal muteClicked()
    readonly property real inner: width - 6
    readonly property real fraction: Math.max(0, Math.min(1, (level - from) / (to - from)))
    Layout.fillWidth: true
    implicitHeight: 42

    function snap(v) { return root.stepSize > 0 ? Math.round(v / root.stepSize) * root.stepSize : v; }
    function set(x) {
        const f = Math.max(0, Math.min(1, (x - 3) / inner));
        root.moved(snap(root.from + f * (root.to - root.from)));
    }

    Rectangle { // The capsule
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.04)
        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) }
    }
    Rectangle { // The fill
        x: 3
        y: 3
        height: parent.height - 6
        width: Math.max(height, root.inner * root.fraction)
        radius: height / 2
        opacity: root.dimmed ? 0.45 : 1
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) }
            GradientStop { position: 1; color: Appearance.colors.colPrimary }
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
            color: Qt.rgba(1, 1, 1, muteArea.containsPress ? 0.2 : muteArea.containsMouse ? 0.12 : 0)
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.symbol
            iconSize: 19
            fill: 1
            color: Appearance.colors.colOnPrimary
        }
        StyledToolTip { // A MouseArea has no `hovered`: say when it's pointed at (and shown)
            extraVisibleCondition: root.tip !== "" && root.visible && muteArea.containsMouse
            text: root.tip
        }
    }
    NumberField {
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        plain: true
        unit: root.unit
        value: Math.round(root.level * root.factor)
        from: root.from * root.factor
        to: root.to * root.factor
        decimals: root.decimals
        opacity: root.dimmed ? 0.6 : 1
        onFill: !root.dimmed && 3 + root.inner * root.fraction > x - 6 // The fill reaches it
        onAccepted: newValue => root.moved(newValue / root.factor)
    }
}
