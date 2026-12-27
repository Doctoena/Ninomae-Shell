import qs.modules.common
import QtQuick

// One of the clock drawer's pages (Week, Month) under its small header: made when it's first looked at, kept until the
// drawer has slid away, fading in and out. In its own file, not in the drawer's: a running shell doesn't take a new
// inline component in a file it has loaded before, so an update would have failed to reload. `clock`: the drawer
Loader {
    id: page
    required property var clock
    required property string name
    readonly property bool on: clock.page === name
    readonly property bool seen: on && (clock.wanted || clock.active) // The drawer can be left on it, closed
    property bool wasOn: false
    onSeenChanged: if (seen) wasOn = true
    Connections {
        target: page.clock
        function onActiveChanged() { if (!page.clock.active) page.wasOn = false; }
    }
    active: seen || wasOn
    y: 78
    width: parent.width
    // In from the side its name is on
    readonly property int place: clock.pages.findIndex(p => p[0] === name)
    readonly property int shown: clock.pages.findIndex(p => p[0] === clock.page)
    x: on ? 0 : place > shown ? 24 : -24
    Behavior on x { enabled: page.opacity > 0 || page.on; NumberAnimation { duration: Appearance.durations.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel } }
    height: parent.height - y
    opacity: on ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Appearance.durations.quick } }
}
