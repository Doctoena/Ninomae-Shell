import qs.services
import qs.modules.common
import "notification_utils.js" as NotificationUtils
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
/**
 * A group of notifications from the same app, pop-ups and sidebar alike (P4): a card with the app's line on top (its
 * icon and name, how many, the time and ×), the newest notification in full, the older ones as one-line rows under
 * hairlines (pointed at, × dismisses just that one), and the newest's actions on a piece joined under the card. The newest group is lit: its card in a deep
 * accent tint, its icon in a solid accent disc, its time in a solid capsule and its actions solid accent. The others
 * are plain cards. Urgent ones light in the error colour.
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
            height: contentCol.implicitHeight + 32
            Behavior on height {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            clip: true
            topLeftRadius: 20
            topRightRadius: 20
            bottomLeftRadius: actionPiece.visible ? 6 : 20
            bottomRightRadius: bottomLeftRadius
            color: ColorUtils.mix(root.tint(0.6), Appearance.ink(0.04), root.litness)

            ColumnLayout {
                id: contentCol
                x: 16
                y: 16
                width: parent.width - 32
                spacing: 10
                // ── The app's line: its icon (in a lit disc on the newest), name, then copy, the time and × ──
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7
                    Rectangle {
                        implicitWidth: 18 + 6 * root.litness
                        implicitHeight: implicitWidth
                        radius: width / 2
                        color: root.tint(1 - root.litness)
                        NotificationAppIcon {
                            anchors.centerIn: parent
                            implicitSize: 18
                            materialIconScale: 0.9 - 0.1 * root.litness
                            appIconScale: 1 - 0.2 * root.litness
                            image: (root.newest?.image ?? "").startsWith("image://icon/") ? root.newest.image : ""
                            appIcon: root.group?.appIcon || ""
                            appName: root.group?.appName || ""
                            summary: root.newest?.summary || ""
                            body: root.newest?.body || ""
                            urgency: root.isUrgent ? NotificationUrgency.Critical : NotificationUrgency.Normal
                            symbolColour: ColorUtils.mix(root.onAccent, root.accent, root.litness)
                            color: "transparent"
                        }
                    }
                    StyledText {
                        Layout.fillWidth: false
                        Layout.maximumWidth: 220
                        elide: Text.ElideRight
                        text: root.group?.appName || ""
                        textFormat: Text.PlainText
                        color: Appearance.colors.colOnSurface
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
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
                    Rectangle { // The time: a solid capsule on the newest
                        readonly property string time: NotificationUtils.getFriendlyNotifTimeString(root.group?.time)
                        visible: time !== ""
                        implicitWidth: timeText.implicitWidth + 16 * root.litness
                        implicitHeight: 20
                        radius: 10
                        color: root.tint(1 - root.litness)
                        StyledText {
                            id: timeText
                            anchors.centerIn: parent
                            text: parent.time
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            font.weight: root.litness > 0.5 ? Font.DemiBold : Font.Normal
                            font.family: Appearance.font.family.numbers
                            font.variableAxes: ({}) // Not Roboto Flex's tuning (its light wght would win over font.weight)
                            color: ColorUtils.mix(root.onAccent, Appearance.colors.colSubtext, root.litness)
                        }
                    }
                    LineButton { // Dismiss the group: in a soft disc on the newest
                        symbol: "close"
                        tip: Translation.tr("Dismiss")
                        disc: root.litness
                        onClicked: root.destroyWithAnimation()
                    }
                }
                // ── The newest, in full ──
                NotificationItem {
                    Layout.fillWidth: true
                    notificationObject: root.newest
                    bodyLines: root.expanded ? 10 : root.popup ? 4 : 2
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

        Rectangle { // The newest's actions, on a piece joined under the card: solid accent on the newest group
            id: actionPiece
            visible: root.actionCount > 0
            y: card.height + 3
            width: parent.width
            height: 36
            topLeftRadius: 6
            topRightRadius: 6
            bottomLeftRadius: 20
            bottomRightRadius: 20
            color: root.tint(0.84 * (1 - root.litness))
            Row {
                id: segments
                anchors { fill: parent; margins: 3 }
                Repeater {
                    model: root.newest?.actions ?? []
                    delegate: MouseArea {
                        id: segment
                        required property var modelData
                        required property int index
                        readonly property string symbol: root.actionSymbol(modelData.text)
                        readonly property color ink: ColorUtils.mix(root.onAccent, root.accent, root.litness)
                        width: segments.width / root.actionCount
                        height: segments.height
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Notifications.attemptInvokeAction(root.newest?.notificationId, modelData.identifier)
                        Rectangle { // Pointed at: a shade over the piece
                            anchors.fill: parent
                            topLeftRadius: 4
                            topRightRadius: 4
                            bottomLeftRadius: segment.index === 0 ? 17 : 4
                            bottomRightRadius: segment.index === root.actionCount - 1 ? 17 : 4
                            color: segment.containsMouse ? ColorUtils.transparentize(segment.ink, 0.85) : "transparent"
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
                                color: segment.ink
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
        colBackground: Appearance.ink(0.1 * disc)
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
