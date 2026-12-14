import qs.services
import qs.modules.common
import "notification_utils.js" as NotificationUtils
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
/**
 * A group of notifications from the same app, pop-ups and sidebar alike (Q1): a glass card where the newest
 * notification's picture leads (the app's icon as a badge on it, or the app's icon in a disc), the app's line (name,
 * time, how many, copy and ×) over its title and text, the older ones as one-line rows under hairlines (pointed at, ×
 * dismisses just that one), and the newest's actions on a glass piece joined under the card. The newest group is lit:
 * the accent washes down its card, rims it and its actions piece, fills its disc and its first action. The others are
 * plain cards. Urgent ones light in the error colour.
 */
MouseArea { // Notification group area
    id: root
    property var notificationGroup
    // What it shows: the group, kept while the card leaves. A timed-out pop-up's group is gone from the list at once,
    // which would blank the card while it fades
    property var kept: null
    property bool leftLit: false // Lit when it went, so it stays lit while it leaves (its index is -1 by then)
    onNotificationGroupChanged: {
        if (notificationGroup) kept = notificationGroup;
        else leftLit = root.index === 0;
    }
    readonly property var group: notificationGroup ?? kept
    property var notifications: group?.notifications ?? []
    property int notificationCount: notifications.length
    property bool multipleNotifications: notificationCount > 1
    property bool expanded: false
    property bool popup: false
    readonly property bool lit: notificationGroup ? root.index === 0 : leftLit // The newest group
    // How lit, eased: a new one arriving takes the light over while it slides in, the old newest dimming as it moves down
    property real litness: lit ? 1 : 0
    Behavior on litness {
        NumberAnimation {
            duration: 480 // The pop-ups' slide (NotificationListView)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
    }
    readonly property var newestFirst: notifications.slice().reverse()
    readonly property var newest: newestFirst[0] ?? null
    // The older ones: two rows collapsed, all of them expanded
    readonly property var older: expanded ? newestFirst.slice(1) : newestFirst.slice(1, 3)
    readonly property int actionCount: newest?.actions?.length ?? 0
    // A view transition still moving the cards below won't notice this one grew (see NotificationListView)
    onImplicitHeightChanged: root.ListView.view?.requestRelayout?.()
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
    readonly property color accent: isUrgent ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color onAccent: isUrgent ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    function tint(alpha) { return ColorUtils.transparentize(root.accent, alpha); }
    readonly property color glass: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)

    function destroyWithAnimation(left = false) {
        root.qmlParent.resetDrag()
        background.anchors.leftMargin = background.anchors.leftMargin;
        destroyAnimation.left = left;
        destroyAnimation.running = true;
    }
    // A symbol for an action's label, if it's a common one (else just the label)
    function actionSymbol(label) {
        const t = (label ?? "").toLowerCase();
        if (t === "open" || t === "view" || t === "show") return "open_in_new";
        if (t.startsWith("reply")) return "reply";
        if (t.startsWith("mark") && t.includes("read")) return "done_all";
        if (t === "copy") return "content_copy";
        if (t === "edit") return "edit";
        if (t === "delete") return "delete";
        if (t === "play" || t === "launch") return "play_arrow";
        if (t === "dismiss" || t === "close") return "close";
        if (t.includes("folder")) return "folder_open";
        if (t.includes("settings")) return "settings";
        if (t === "join") return "videocam";
        if (t.startsWith("snooze")) return "snooze";
        return "";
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
        automaticallyReset: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton && root.multipleNotifications)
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
    HoverHandler { id: cardHover }

    Item { // The card and its actions, swiped as one
        id: background
        anchors.left: parent.left
        anchors.leftMargin: root.xOffset
        width: parent.width
        implicitHeight: card.height + (actionPiece.visible ? 3 + actionPiece.height : 0)
        Behavior on anchors.leftMargin {
            enabled: !dragManager.dragging
            NumberAnimation {
                duration: Appearance.animation.elementMove.duration
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }

        Rectangle {
            id: card
            width: parent.width
            // Sized by its rows, animated both ways and clipped, so expanding reveals the extra rows as it grows
            height: contentCol.implicitHeight + 28
            Behavior on height {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            clip: true
            topLeftRadius: 22
            topRightRadius: 22
            bottomLeftRadius: actionPiece.visible ? 8 : 22
            bottomRightRadius: bottomLeftRadius
            color: ColorUtils.mix(root.glass, Appearance.ink(0.04), root.litness)
            border { width: 1; color: ColorUtils.mix(root.tint(0.65), Appearance.ink(0.08), root.litness) }
            Rectangle { // The accent, washing down from the top (the newest)
                anchors { fill: parent; margins: 1 }
                visible: root.litness > 0
                opacity: root.litness
                topLeftRadius: 21
                topRightRadius: 21
                bottomLeftRadius: card.bottomLeftRadius - 1
                bottomRightRadius: bottomLeftRadius
                gradient: Gradient {
                    GradientStop { position: 0; color: root.tint(0.7) }
                    GradientStop { position: 1; color: root.tint(0.9) }
                }
            }
            EdgeLight {
                visible: root.litness > 0
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 28; rightMargin: 28 }
                strength: 0.3 * root.litness
            }

            ColumnLayout {
                id: contentCol
                x: 14
                y: 14
                width: parent.width - 28
                spacing: 10
                // ── The newest, in full, its picture leading; the app's line over its title ──
                NotificationItem {
                    Layout.fillWidth: true
                    notificationObject: root.newest
                    bodyLines: root.expanded ? 10 : root.popup ? 4 : 2
                    litness: root.litness
                    accent: root.accent
                    onAccent: root.onAccent
                    appIcon: root.group?.appIcon || ""
                    appName: root.group?.appName || ""
                    urgent: root.isUrgent
                    RowLayout { // The app's name, the time, how many, then copy and ×
                        width: parent.width
                        spacing: 6
                        StyledText {
                            Layout.fillWidth: false
                            Layout.maximumWidth: 200
                            elide: Text.ElideRight
                            text: root.group?.appName || ""
                            textFormat: Text.PlainText
                            color: ColorUtils.mix(ColorUtils.mix(Appearance.colors.colOnSurface, root.accent, 0.45), Appearance.colors.colOnSurfaceVariant, root.litness)
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            font.weight: Font.DemiBold
                        }
                        StyledText {
                            readonly property string time: NotificationUtils.getFriendlyNotifTimeString(root.group?.time)
                            visible: time !== ""
                            text: "·  " + time
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtext
                        }
                        NotificationGroupExpandButton { // How many, opening the older ones
                            visible: root.multipleNotifications
                            count: root.notificationCount
                            expanded: root.expanded
                            fontSize: Appearance.font.pixelSize.smallest
                            onClicked: root.toggleExpanded()
                            altAction: () => root.toggleExpanded()
                        }
                        Item { Layout.fillWidth: true }
                        LineButton { // Copy, while the card is pointed at
                            id: copyButton
                            property bool copied: false
                            visible: cardHover.hovered
                            symbol: copied ? "check" : "content_copy"
                            tip: Translation.tr("Copy")
                            onClicked: {
                                Quickshell.clipboardText = root.newest?.body ?? "";
                                copied = true;
                                copiedReset.restart();
                            }
                            Timer { id: copiedReset; interval: 1500; onTriggered: copyButton.copied = false }
                        }
                        LineButton { // Dismiss the group
                            symbol: "close"
                            tip: Translation.tr("Dismiss")
                            disc: 1
                            onClicked: root.destroyWithAnimation()
                        }
                    }
                }
                // ── The older ones, one line each under a hairline ──
                Repeater {
                    model: root.older
                    delegate: ColumnLayout {
                        id: olderRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6
                        readonly property int actions: modelData?.actions?.length ?? 0
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Appearance.ink(0.07)
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            HoverHandler { id: rowHover }
                            StyledText {
                                Layout.fillWidth: true
                                text: `<b>${StringUtils.escapeHtml(olderRow.modelData?.summary ?? "")}</b>  ${olderRow.modelData?.body ?? ""}`
                                    .replace(/<\s*img\b[^>]*>/gi, "").replace(/\n/g, " ")
                                textFormat: Text.StyledText
                                wrapMode: root.expanded ? Text.Wrap : Text.NoWrap
                                maximumLineCount: root.expanded ? 6 : 1
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colOnSurfaceVariant
                            }
                            LineButton { // Pointed at, the time gives way to dismissing just this one
                                visible: rowHover.hovered
                                Layout.alignment: Qt.AlignTop
                                implicitWidth: 18
                                implicitHeight: 18
                                symbol: "close"
                                tip: Translation.tr("Dismiss")
                                onClicked: Notifications.discardNotification(olderRow.modelData?.notificationId)
                            }
                            StyledText {
                                visible: !rowHover.hovered
                                Layout.alignment: Qt.AlignTop
                                text: NotificationUtils.getFriendlyNotifTimeString(olderRow.modelData?.time)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: ({})
                                color: Appearance.colors.colSubtext
                            }
                        }
                        Row { // Expanded: its actions as text links
                            visible: root.expanded && olderRow.actions > 0
                            spacing: 14
                            Repeater {
                                model: root.expanded ? (olderRow.modelData?.actions ?? []) : []
                                delegate: StyledText {
                                    required property var modelData
                                    text: modelData.text
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: Font.DemiBold
                                    color: root.accent
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Notifications.attemptInvokeAction(olderRow.modelData?.notificationId, parent.modelData.identifier)
                                    }
                                }
                            }
                        }
                    }
                }
                StyledText { // More than the rows show
                    visible: !root.expanded && root.notificationCount > 3
                    text: Translation.tr("+ %1 more").arg(root.notificationCount - 3)
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleExpanded()
                    }
                }
            }
        }

        Rectangle { // The newest's actions, on a glass piece joined under the card: the first tinted in the accent
            id: actionPiece
            visible: root.actionCount > 0
            y: card.height + 3
            width: parent.width
            height: 40
            topLeftRadius: 8
            topRightRadius: 8
            bottomLeftRadius: 22
            bottomRightRadius: 22
            color: card.color
            border { width: 1; color: card.border.color }
            Row {
                id: segments
                anchors { fill: parent; margins: 4 }
                spacing: 3
                Repeater {
                    model: root.newest?.actions ?? []
                    delegate: MouseArea {
                        id: segment
                        required property var modelData
                        required property int index
                        readonly property string symbol: root.actionSymbol(modelData.text)
                        readonly property bool first: index === 0
                        readonly property bool last: index === root.actionCount - 1
                        readonly property color ink: first ? ColorUtils.mix(Appearance.colors.colOnSurface, root.accent, 0.4) : Appearance.colors.colOnSurface
                        width: (segments.width - segments.spacing * (root.actionCount - 1)) / root.actionCount
                        height: segments.height
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Notifications.attemptInvokeAction(root.newest?.notificationId, modelData.identifier)
                        Rectangle {
                            anchors.fill: parent
                            topLeftRadius: 5
                            topRightRadius: 5
                            bottomLeftRadius: segment.first ? 18 : 5
                            bottomRightRadius: segment.last ? 18 : 5
                            color: segment.first ? root.tint(segment.containsMouse ? 0.62 : 0.72 + 0.14 * (1 - root.litness))
                                : Appearance.ink(segment.containsMouse ? 0.1 : 0.05)
                            border { width: segment.first ? 1 : 0; color: root.tint(0.55) }
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialSymbol {
                                id: segmentIcon
                                anchors.verticalCenter: parent.verticalCenter
                                visible: segment.symbol !== ""
                                text: segment.symbol
                                iconSize: 16
                                color: segment.first ? segment.ink : Appearance.colors.colOnSurfaceVariant
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, segment.width - 20 - (segmentIcon.visible ? segmentIcon.width + 6 : 0))
                                elide: Text.ElideRight
                                text: segment.modelData.text
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: segment.ink
                            }
                        }
                    }
                }
            }
        }
    }

    // A small round button on the app's line ("icon" is a reserved Button property, hence symbol)
    component LineButton: RippleButton {
        id: lineButton
        property string symbol
        property string tip
        property real disc: 0 // How much of the soft disc behind it
        implicitWidth: 22
        implicitHeight: 22
        buttonRadius: 11
        padding: 0
        colBackground: Appearance.ink(0.08 * disc)
        colBackgroundHover: Appearance.ink(0.16)
        colRipple: Appearance.ink(0.2)
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: lineButton.symbol
                iconSize: 14
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
        StyledToolTip { text: lineButton.tip }
    }
}
