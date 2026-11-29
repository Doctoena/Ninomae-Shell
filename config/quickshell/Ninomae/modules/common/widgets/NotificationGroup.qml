import qs.services
import qs.modules.common
import "notification_utils.js" as NotificationUtils
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
/**
 * A group of notifications from the same app.
 * Collapsed it shows the newest two (one in popups), expanded all of them. Pop-ups and the sidebar alike (C4, V1): each
 * group a well of its own, washed from the left in its app's colour (its icon's, IconColours; red when urgent), 6 px
 * apart. A lone notification names its app in its title's chip instead of a header line.
 */
MouseArea { // Notification group area
    id: root
    property var notificationGroup
    property var notifications: notificationGroup?.notifications ?? []
    property int notificationCount: notifications.length
    property bool multipleNotifications: notificationCount > 1
    property bool expanded: false
    property bool popup: false
    readonly property bool compact: !popup // The sidebar: shorter bodies on collapsed rows
    // Collapsed, a popup is a heads-up: just the newest. The sidebar shows the newest two
    readonly property int collapsedRows: popup ? 1 : 2
    readonly property bool moreHidden: !expanded && notificationCount > collapsedRows
    readonly property var newestFirst: notifications.slice().reverse()
    // A view transition still moving the cards below won't notice this one grew (see NotificationListView)
    onImplicitHeightChanged: root.ListView.view?.requestRelayout?.()
    property real padding: 4 // Rows carry their own padding (and hover highlight)
    implicitHeight: background.implicitHeight
    property real dragConfirmThreshold: 70
    property real dismissOvershoot: 20
    property var qmlParent: root?.parent?.parent
    property var parentDragIndex: qmlParent?.dragIndex
    property var parentDragDistance: qmlParent?.dragDistance
    property var dragIndexDiff: Math.abs(parentDragIndex - index)
    property real xOffset: dragIndexDiff == 0 ? parentDragDistance :
        Math.abs(parentDragDistance) > dragConfirmThreshold ? 0 :
        dragIndexDiff == 1 ? (parentDragDistance * 0.3) :
        dragIndexDiff == 2 ? (parentDragDistance * 0.1) : 0
    readonly property bool isUrgent: notifications.some(n => n.urgency === NotificationUrgency.Critical.toString())
    readonly property string appIconName: notificationGroup?.appIcon ?? ""
    onAppIconNameChanged: IconColours.request(appIconName)
    Component.onCompleted: IconColours.request(appIconName)
    property color tint: isUrgent ? Appearance.colors.colError : IconColours.colourFor(appIconName)
    Behavior on tint { ColorAnimation { duration: 300 } }
    function destroyWithAnimation(left = false) {
        root.qmlParent.resetDrag()
        background.anchors.leftMargin = background.anchors.leftMargin;
        destroyAnimation.left = left;
        destroyAnimation.running = true;
    }
    hoverEnabled: true
    onContainsMouseChanged: {
        if (!root.popup) return;
        if (root.containsMouse) root.notifications.forEach(notif => {
            Notifications.cancelTimeout(notif.notificationId);
        });
        else root.notifications.forEach(notif => {
            Notifications.restartTimeout(notif.notificationId);
        });
    }
    SequentialAnimation {
        id: destroyAnimation
        property bool left: true
        running: false
        NumberAnimation {
            target: background.anchors
            property: "leftMargin"
            to: (root.width + root.dismissOvershoot) * (destroyAnimation.left ? -1 : 1)
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
        }
        onFinished: () => {
            root.notifications.forEach((notif) => {
                Qt.callLater(() => {
                    Notifications.discardNotification(notif.notificationId);
                });
            });
        }
    }
    function toggleExpanded() {
        root.expanded = !root.expanded;
    }
    DragManager {
        id: dragManager
        anchors.fill: parent
        interactive: !expanded
        automaticallyReset: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton)
                root.toggleExpanded();
        }
        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton)
                root.destroyWithAnimation();
        }
        onDraggingChanged: () => {
            if (dragging) {
                root.qmlParent.dragIndex = root.index ?? root.parent.children.indexOf(root);
            }
        }
        onDragDiffXChanged: () => {
            root.qmlParent.dragDistance = dragDiffX;
        }
        onDragReleased: (diffX, diffY) => {
            if (Math.abs(diffX) > root.dragConfirmThreshold)
                root.destroyWithAnimation(diffX < 0);
            else
                dragManager.resetDrag();
        }
    }
    Rectangle {
        id: background
        anchors.left: parent.left
        width: parent.width
        radius: 22
        anchors.leftMargin: root.xOffset
        clip: true
        Behavior on anchors.leftMargin {
            enabled: !dragManager.dragging
            NumberAnimation {
                duration: Appearance.animation.elementMove.duration
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        color: "transparent"
        GlassWell { // A well of its own, washed from the left in its app's colour (C4)
            anchors.fill: parent
            radius: background.radius
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                border { width: 1; color: ColorUtils.transparentize(root.tint, 0.8) }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: ColorUtils.transparentize(root.tint, 0.8) }
                    GradientStop { position: 0.6; color: ColorUtils.transparentize(root.tint, 0.95) }
                    GradientStop { position: 1; color: ColorUtils.transparentize(root.tint, 0.97) }
                }
            }
            EdgeLight {
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 30; rightMargin: 30 }
                strength: 0.3
            }
        }
        // Sized by its rows (a fixed cap cut rows off once they got thumbnails). Animated both ways, and
        // clipped, so expanding reveals the extra rows as the card grows
        implicitHeight: contentCol.implicitHeight + padding * 2
        Behavior on implicitHeight {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        ColumnLayout {
            id: contentCol
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: root.padding
            }
            spacing: 2
            // ── Header: app icon, name and time, plus the count / expand chip for groups ──
            RowLayout {
                visible: root.multipleNotifications // A lone one: its row says it
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 4
                Layout.topMargin: root.compact ? 2 : 4
                spacing: 6
                NotificationAppIcon {
                    implicitSize: 18
                    radius: 6
                    materialIconScale: 0.8
                    appIconScale: 0.9
                    image: ""
                    appIcon: notificationGroup?.appIcon || ""
                    appName: notificationGroup?.appName || ""
                    summary: notificationGroup?.notifications[root.notificationCount - 1]?.summary || ""
                    body: notificationGroup?.notifications[root.notificationCount - 1]?.body || ""
                    urgency: root.isUrgent ? NotificationUrgency.Critical : NotificationUrgency.Normal
                    color: "transparent"
                }
                StyledText {
                    elide: Text.ElideRight
                    Layout.fillWidth: false
                    Layout.maximumWidth: 240
                    text: notificationGroup?.appName || ""
                    textFormat: Text.PlainText
                    color: Appearance.colors.colOnSurfaceVariant
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                }
                StyledText {
                    readonly property string time: NotificationUtils.getFriendlyNotifTimeString(notificationGroup?.time)
                    visible: time !== ""
                    text: "· " + time
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.family: Appearance.font.family.numbers
                    font.variableAxes: ({}) // Not Roboto Flex's tuning (its light wght would win over font.weight)
                    color: root.popup ? Appearance.colors.colSubtext : Appearance.colors.colSubtextGlass
                }
                Item { Layout.fillWidth: true }
                NotificationGroupExpandButton {
                    id: expandButton
                    visible: root.multipleNotifications
                    Layout.alignment: Qt.AlignVCenter
                    count: root.notificationCount
                    expanded: root.expanded
                    fontSize: Appearance.font.pixelSize.smallest
                    onClicked: { root.toggleExpanded() }
                    altAction: () => { root.toggleExpanded() }
                    StyledToolTip {
                        text: Translation.tr("Tip: right-clicking a group\nalso expands it")
                    }
                }
            }
            // ── Notification items list ──
            StyledListView {
                id: notificationsColumn
                implicitHeight: contentHeight
                Layout.fillWidth: true
                spacing: 0
                interactive: false
                model: ScriptModel {
                    values: root.expanded ? root.newestFirst : root.newestFirst.slice(0, root.collapsedRows)
                }
                delegate: NotificationItem {
                    required property int index
                    required property var modelData
                    notificationObject: modelData
                    expanded: root.expanded
                    compact: root.compact
                    tint: root.tint
                    onlyNotification: (root.notificationCount === 1)
                    appLabel: !root.multipleNotifications ? (notificationGroup?.appName ?? "") : ""
                    // The last collapsed row fades when more are hidden below it (not a lone row in popups)
                    opacity: root.moreHidden && root.collapsedRows > 1 && index === root.collapsedRows - 1 ? 0.5 : 1
                    anchors.left: parent?.left
                    anchors.right: parent?.right
                }
            }
        }
    }
}
