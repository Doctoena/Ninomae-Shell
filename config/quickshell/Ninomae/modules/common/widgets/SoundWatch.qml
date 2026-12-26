import qs.services
import QtQuick

/** Counted in AudioBars.watchers while `active`: it only listens to the player while something shows its sound. */
QtObject {
    id: root
    property bool active: false
    property bool counted: false
    function count(on) {
        if (on === counted) return;
        counted = on;
        AudioBars.watchers += on ? 1 : -1;
    }
    onActiveChanged: count(active)
    Component.onCompleted: count(active)
    Component.onDestruction: count(false)
}
