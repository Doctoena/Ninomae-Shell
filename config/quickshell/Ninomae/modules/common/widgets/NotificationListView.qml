pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
StyledListView { // Scrollable window
    id: root
    property bool popup: false
    // The sidebar shows one app's card open and folds the rest to a line each: the newest, or the one clicked open
    property string openApp: ""
    readonly property var names: root.popup ? Notifications.popupAppNameList : Notifications.appNameList
    readonly property string shownApp: names.includes(openApp) ? openApp : (names[0] ?? "")
    property string newestApp: ""
    onNamesChanged: { // Something new arrived: it opens, whichever was clicked open before
        if ((names[0] ?? "") !== newestApp) openApp = "";
        newestApp = names[0] ?? "";
    }
    // A card that grows while a view transition is still moving the cards below it leaves them where its
    // old height put them, overlapping it, until something else changes the list. Cards ask for this when
    // they resize; once things settle, every card is re-placed. A spacing change forces that full layout
    // pass (forceLayout() only applies changes the view already knows about), and the nudge is undone
    // straight away, so only the pass runs. Debounced: a burst of resizes costs one pass
    property real spacingNudge: 0
    spacing: (root.popup ? 6 : 2) + spacingNudge // Pop-ups each their own card; the sidebar's join into one stack
    function requestRelayout() {
        relayoutTimer.restart();
    }
    Timer {
        id: relayoutTimer
        interval: Appearance.animation.elementMove.duration + 50
        onTriggered: {
            root.spacingNudge = 0.001;
            root.spacingNudge = 0;
        }
    }
    topMargin: root.popup ? 0 : 2 // Joined under the sidebar's header; a popup drawer's own padding is even all round
    // Where the lowest card's bottom edge is right now, transitions included: the pop-up drawer is this tall
    readonly property real cardsBottom: contentItem.childrenRect.y + contentItem.childrenRect.height

    // Pop-ups: the newest slides out from under the bar onto the top with a little bounce, pushing the others
    // down on the same curve. One that times out fades where it is, and the ones below close the gap a beat later.
    // The last one stays as it is: the drawer closing over it slides it back up under the bar (NotificationPopup).
    // The sidebar keeps StyledListView's transitions, but for one going: it's out of sight by then
    property bool gapNow: false // One was swiped or closed, so the gap needn't wait for a fade
    function closeGapNow() {
        gapNow = true;
        gapNowEnd.restart();
    }
    Timer {
        id: gapNowEnd
        interval: 100
        onTriggered: root.gapNow = false
    }
    Component.onCompleted: {
        if (!root.popup) {
            root.remove = sidebarRemove;
            root.removeDisplaced = sidebarClose;
            return;
        }
        root.add = popupAdd;
        root.addDisplaced = popupShift;
        root.displaced = popupShift;
        root.move = popupShift;
        root.moveDisplaced = popupShift;
        root.remove = popupRemove;
        root.removeDisplaced = popupClose;
    }
    Transition {
        id: sidebarRemove
        NumberAnimation { property: "opacity"; to: 0; duration: Appearance.durations.quick; easing.type: Easing.OutCubic }
    }
    Transition {
        id: sidebarClose
        NumberAnimation {
            property: "y"
            duration: Appearance.durations.normal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
        NumberAnimation { properties: "opacity,scale"; to: 1; duration: Appearance.durations.quick } // In case it was still coming in
    }
    Transition {
        id: popupAdd
        NumberAnimation {
            property: "y"
            from: popupAdd.ViewTransition.destination.y - (popupAdd.ViewTransition.item?.height ?? 0) - 12
            duration: 480
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
        }
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: 120
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
        }
    }
    Transition {
        id: popupShift
        NumberAnimation {
            property: "y"
            duration: 480
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
        }
        NumberAnimation { property: "opacity"; to: 1; duration: 120 } // In case it was still coming in
    }
    Transition {
        id: popupRemove
        NumberAnimation {
            property: "opacity"
            to: root.count === 0 ? 1 : 0 // The last one goes up under the bar with the drawer instead
            duration: root.count === 0 ? 320 : 260 // Kept until the drawer has closed over it
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
        }
    }
    Transition {
        id: popupClose
        SequentialAnimation {
            PauseAnimation { duration: root.gapNow ? 0 : 100 }
            NumberAnimation {
                property: "y"
                duration: Appearance.durations.normal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
        }
    }
    model: ScriptModel {
        values: root.names
    }
    delegate: NotificationGroup {
        required property int index
        required property var modelData
        popup: root.popup
        folded: !root.popup && root.names.length > 1 && modelData !== root.shownApp
        joinedAbove: !root.popup // Under the next card, or the sidebar's header
        joinedBelow: !root.popup && index < root.names.length - 1
        onUnfold: root.openApp = modelData
        anchors.left: parent?.left
        anchors.right: parent?.right
        notificationGroup: popup ?
            Notifications.popupGroupsByAppName[modelData] :
            Notifications.groupsByAppName[modelData]
    }
}