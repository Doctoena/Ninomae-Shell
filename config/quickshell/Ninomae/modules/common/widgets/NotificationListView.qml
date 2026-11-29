pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
StyledListView { // Scrollable window
    id: root
    property bool popup: false
    // A card that grows while a view transition is still moving the cards below it leaves them where its
    // old height put them, overlapping it, until something else changes the list. Cards ask for this when
    // they resize; once things settle, every card is re-placed. A spacing change forces that full layout
    // pass (forceLayout() only applies changes the view already knows about), and the nudge is undone
    // straight away, so only the pass runs. Debounced: a burst of resizes costs one pass
    property real spacingNudge: 0
    spacing: 6 + spacingNudge // Each group its own well, 6 px apart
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
    topMargin: root.popup ? 0 : 4 // Below the sidebar's header; a popup drawer's own padding is even all round
    // Where the lowest card's bottom edge is right now, transitions included: the pop-up drawer is this tall
    readonly property real cardsBottom: contentItem.childrenRect.y + contentItem.childrenRect.height

    // Pop-ups (A1b): the newest slides out from under the bar onto the top with a little bounce, pushing the others
    // down on the same curve. One that times out fades where it is, and the ones below close the gap a beat later.
    // The last one stays as it is: the drawer closing over it slides it back up under the bar (NotificationPopup).
    // The sidebar keeps StyledListView's transitions
    Component.onCompleted: {
        if (!root.popup) return;
        root.add = popupAdd;
        root.addDisplaced = popupShift;
        root.displaced = popupShift;
        root.move = popupShift;
        root.moveDisplaced = popupShift;
        root.remove = popupRemove;
        root.removeDisplaced = popupClose;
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
            PauseAnimation { duration: 100 }
            NumberAnimation {
                property: "y"
                duration: 400
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
        }
    }
    model: ScriptModel {
        values: root.popup ? Notifications.popupAppNameList : Notifications.appNameList
    }
    delegate: NotificationGroup {
        required property int index
        required property var modelData
        popup: root.popup
        anchors.left: parent?.left
        anchors.right: parent?.right
        notificationGroup: popup ?
            Notifications.popupGroupsByAppName[modelData] :
            Notifications.groupsByAppName[modelData]
    }
}