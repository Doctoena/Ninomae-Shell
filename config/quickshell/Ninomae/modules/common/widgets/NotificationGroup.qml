import qs
import qs.services
import qs.modules.common
import "notification_utils.js" as NotificationUtils
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
/**
 * A group of notifications from the same app, pop-ups and sidebar alike (P1): a card washed across in its app's colour
 * (the app icon's most colourful shade, the accent when it has none, the error colour when urgent), the newest's
 * picture round in a ring of that colour (or the app's icon in a disc), the title beside a lit app · time chip with
 * how many, copy, open and × on the right, then its text, and the older ones as one-line rows under hairlines
 * (pointed at, × dismisses just that one). Clicking the card opens it (its Open action, or the command it brought).
 * Its other actions: in the sidebar, an app that takes replies gets a reply field (Enter or the send disc sends, Mark
 * read as a disc beside it) and the rest are chips under the text. A pop-up can't take typing, so its actions are one
 * capsule across the card split evenly (R1c), the first lit: Reply there opens the sidebar on this card's field.
 */
MouseArea { // Notification group area
    id: root
    property var notificationGroup
    // What it shows: the group, kept while the card leaves. A timed-out pop-up's group is gone from the list at once,
    // which would blank the card while it fades
    property var kept: null
    onNotificationGroupChanged: if (notificationGroup) kept = notificationGroup
    readonly property var group: notificationGroup ?? kept
    property var notifications: group?.notifications ?? []
    property int notificationCount: notifications.length
    property bool multipleNotifications: notificationCount > 1
    property bool expanded: false
    property bool popup: false
    readonly property var newestFirst: notifications.slice().reverse()
    readonly property var newest: newestFirst[0] ?? null
    // The older ones: two rows collapsed, all of them expanded
    readonly property var older: expanded ? newestFirst.slice(1) : newestFirst.slice(1, 3)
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
    readonly property color glass: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)

    // The app's icon (its name, or the icon the notification names), for its colour (IconColours)
    readonly property string appIconName: {
        const name = root.group?.appIcon || "";
        if (name !== "") return name;
        const image = root.newest?.image ?? "";
        return image.startsWith("image://icon/") ? image : "";
    }
    onAppIconNameChanged: IconColours.request(root.appIconName)
    Component.onCompleted: {
        IconColours.request(root.appIconName);
        root.takeReply();
    }
    // Its most vivid shade, made light enough to read on the dark card (the accent for a grey icon)
    readonly property color appColour: {
        if (!IconColours.hasColour(root.appIconName)) return Appearance.colors.colPrimary;
        const c = IconColours.colourFor(root.appIconName);
        return Qt.hsla(c.hslHue, Math.min(0.85, Math.max(0.5, c.hslSaturation)), 0.75, 1);
    }
    readonly property color wash: root.isUrgent ? Appearance.colors.colError : root.appColour
    function washTint(alpha) { return ColorUtils.transparentize(root.wash, alpha); }
    readonly property var newestActions: root.newest?.actions ?? []
    readonly property var openAction: root.newestActions.find(a => a.identifier === "default" || root.actionSymbol(a.text) === "open_in_new") ?? null
    readonly property bool openable: !!root.openAction || !!root.newest?.execArgv
    readonly property var serverNotif: root.newest?.notification ?? null
    readonly property bool hasReply: !!root.serverNotif?.hasInlineReply
    readonly property bool canReply: !root.popup && root.hasReply // Typing needs the sidebar
    readonly property var markReadAction: root.newestActions.find(a => root.actionSymbol(a.text) === "done_all") ?? null
    // What's left once Open is the card itself (and Reply / Mark read are the reply row's)
    readonly property var chipActions: root.newestActions.filter(a => a.identifier !== "default" && a.identifier !== root.openAction?.identifier
        && !(root.hasReply && (root.actionSymbol(a.text) === "reply" || a.identifier === root.markReadAction?.identifier)))
    // A pop-up's capsule: Reply (opening the sidebar on it) and Mark read first, then the rest
    readonly property var popupActions: (root.hasReply ? [{ identifier: "", text: Translation.tr("Reply"), reply: true }] : [])
        .concat(root.hasReply && root.markReadAction ? [root.markReadAction] : []).concat(root.chipActions)
    // Reply from a pop-up: the sidebar opens and this card's field takes the typing
    function replyInSidebar() {
        Notifications.replyTo = root.newest?.notificationId ?? -1;
        GlobalStates.sidebarRightOpen = true;
    }
    function takeReply() {
        if (root.canReply && Notifications.replyTo !== -1 && Notifications.replyTo === root.newest?.notificationId)
            replyFocus.restart();
    }
    Connections {
        target: Notifications
        enabled: !root.popup
        function onReplyToChanged() { root.takeReply(); }
    }
    Timer { // Once the sidebar has slid in and has the keyboard
        id: replyFocus
        interval: 250
        onTriggered: {
            replyLoader.item?.takeFocus();
            Notifications.replyTo = -1;
        }
    }
    function openNewest() {
        if (root.openAction) Notifications.attemptInvokeAction(root.newest.notificationId, root.openAction.identifier);
        else if (root.newest?.execArgv) {
            Quickshell.execDetached(root.newest.execArgv);
            Notifications.discardNotification(root.newest.notificationId);
        }
    }
    function sendReply(text) {
        if (text === "" || !root.serverNotif) return;
        root.serverNotif.sendInlineReply(text);
        if (root.notificationCount === 1) root.destroyWithAnimation();
        else Notifications.discardNotification(root.newest.notificationId);
    }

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
            // A click opens it (not the end of a swipe)
            else if (mouse.button === Qt.LeftButton && root.openable && Math.abs(mouse.x - dragManager.startX) < 6)
                root.openNewest();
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
        implicitHeight: card.height
        HoverHandler { cursorShape: root.openable ? Qt.PointingHandCursor : Qt.ArrowCursor } // It opens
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
            radius: 22
            color: ColorUtils.mix(root.glass, Appearance.ink(0.04), 0.5)
            border { width: 1; color: root.washTint(0.62) }
            Rectangle { // The app's colour, washing across from the picture
                anchors { fill: parent; margins: 1 }
                radius: 21
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: root.washTint(0.74) }
                    GradientStop { position: 1; color: root.washTint(0.94) }
                }
            }

            ColumnLayout {
                id: contentCol
                x: 14
                y: 14
                width: parent.width - 28
                spacing: 10
                // ── The newest, in full, its picture leading; the app's line over its title ──
                NotificationItem {
                    id: newestItem
                    Layout.fillWidth: true
                    notificationObject: root.newest
                    bodyLines: root.expanded ? 10 : root.popup ? 4 : 2
                    accent: root.wash
                    appIcon: root.group?.appIcon || ""
                    appName: root.group?.appName || ""
                    urgent: root.isUrgent
                    RowLayout { // The title, the app · time chip, how many, then copy, open and ×
                        width: parent.width
                        spacing: 6
                        StyledText { // The title (one that only names the app shows as the text instead)
                            visible: !newestItem.titleIsApp
                            Layout.fillWidth: true
                            Layout.maximumWidth: implicitWidth
                            elide: Text.ElideRight
                            text: newestItem.summary
                            textFormat: Text.PlainText
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: Font.Bold
                            color: Appearance.colors.colOnSurface
                        }
                        Rectangle { // The app · time chip, lit in the app's colour
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: chipText.implicitWidth + 16
                            implicitHeight: 20
                            radius: 10
                            color: root.washTint(0.82)
                            StyledText {
                                id: chipText
                                anchors.centerIn: parent
                                readonly property string time: NotificationUtils.getFriendlyNotifTimeString(root.group?.time)
                                text: (root.group?.appName || "") + (time !== "" ? "  ·  " + time : "")
                                textFormat: Text.PlainText
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: Font.DemiBold
                                color: root.wash
                            }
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
                        LineButton { // Open it (the card opens on a click too)
                            visible: root.openable
                            symbol: "arrow_outward"
                            tip: Translation.tr("Open")
                            disc: 1
                            onClicked: root.openNewest()
                        }
                        LineButton { // Dismiss the group
                            symbol: "close"
                            tip: Translation.tr("Dismiss")
                            disc: 1
                            onClicked: root.destroyWithAnimation()
                        }
                    }
                }
                // ── The sidebar's reply row: the field, then Mark read. Only built for a card that takes replies ──
                Loader {
                    id: replyLoader
                    active: root.canReply
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: Component {
                        RowLayout {
                            function takeFocus() { replyInput.forceActiveFocus(); }
                            spacing: 6
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 36
                                radius: 18
                                color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
                                border {
                                    width: replyInput.activeFocus ? 1.5 : 1
                                    color: replyInput.activeFocus ? root.wash : root.washTint(0.7)
                                }
                                Behavior on border.color { ColorAnimation { duration: 120 } }
                                MaterialSymbol {
                                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                    text: "reply"
                                    iconSize: 16
                                    color: replyInput.activeFocus ? root.wash : Appearance.colors.colSubtext
                                }
                                StyledTextInput {
                                    id: replyInput
                                    anchors { left: parent.left; right: sendButton.left; leftMargin: 36; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    clip: true
                                    color: Appearance.colors.colOnSurface
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    onAccepted: {
                                        root.sendReply(text.trim());
                                        text = "";
                                    }
                                    Keys.onEscapePressed: { text = ""; focus = false; }
                                }
                                StyledText { // The placeholder
                                    visible: replyInput.text === ""
                                    anchors { left: replyInput.left; right: replyInput.right; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideRight
                                    // The app's own hint, unless it only says "Reply": then who to
                                    readonly property string given: root.serverNotif?.inlineReplyPlaceholder ?? ""
                                    text: given !== "" && given.toLowerCase() !== "reply" ? given
                                        : Translation.tr("Reply to %1").arg(newestItem.summary || root.group?.appName || "")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                                RippleButton { // Send: fills once there's something to send
                                    id: sendButton
                                    readonly property bool ready: replyInput.text.trim() !== ""
                                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    buttonRadius: 14
                                    padding: 0
                                    enabled: ready
                                    colBackground: ready ? root.wash : root.washTint(0.78)
                                    colBackgroundHover: ready ? ColorUtils.mix(root.wash, Appearance.colors.colOnSurface, 0.85) : root.washTint(0.7)
                                    colRipple: root.washTint(0.5)
                                    onClicked: {
                                    root.sendReply(replyInput.text.trim());
                                    replyInput.text = "";
                                }
                                    contentItem: Item {
                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            text: "send"
                                            fill: 1
                                            iconSize: 14
                                            color: sendButton.ready ? Appearance.m3colors.m3background : root.wash
                                        }
                                    }
                                    StyledToolTip { text: Translation.tr("Send") }
                                }
                            }
                            RippleButton { // Mark read, as a disc
                                visible: !!root.markReadAction
                                implicitWidth: 36
                                implicitHeight: 36
                                buttonRadius: 18
                                padding: 0
                                colBackground: Appearance.ink(0.08)
                                colBackgroundHover: Appearance.ink(0.16)
                                colRipple: Appearance.ink(0.2)
                                onClicked: Notifications.attemptInvokeAction(root.newest?.notificationId, root.markReadAction.identifier)
                                contentItem: Item {
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: "done_all"
                                        iconSize: 17
                                        color: Appearance.colors.colOnSurfaceVariant
                                    }
                                }
                                StyledToolTip { text: root.markReadAction?.text ?? "" }
                            }
                        }
                    }
                }
                // ── The sidebar's other actions, as chips under the text, the first lit ──
                Flow {
                    visible: !root.popup && root.chipActions.length > 0
                    Layout.fillWidth: true
                    Layout.leftMargin: 60 // Under the text, past the picture
                    spacing: 6
                    Repeater {
                        model: root.popup ? [] : root.chipActions
                        delegate: RippleButton {
                            id: chip
                            required property var modelData
                            required property int index
                            readonly property string symbol: root.actionSymbol(modelData.text)
                            readonly property bool first: index === 0
                            implicitHeight: 26
                            implicitWidth: chipRow.implicitWidth + 20
                            buttonRadius: 13
                            padding: 0
                            colBackground: first ? root.washTint(0.8) : Appearance.ink(0.07)
                            colBackgroundHover: first ? root.washTint(0.7) : Appearance.ink(0.14)
                            colRipple: root.washTint(0.6)
                            onClicked: Notifications.attemptInvokeAction(root.newest?.notificationId, modelData.identifier)
                            contentItem: Item {
                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    MaterialSymbol {
                                        visible: chip.symbol !== ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: chip.symbol
                                        iconSize: 14
                                        color: chip.first ? root.wash : Appearance.colors.colOnSurfaceVariant
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: chip.modelData.text
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        font.weight: Font.DemiBold
                                        color: chip.first ? root.wash : Appearance.colors.colOnSurface
                                    }
                                }
                            }
                        }
                    }
                }
                // ── A pop-up's actions: one capsule across the card, split evenly, the first lit (R1c) ──
                Row {
                    id: popupSegments
                    visible: root.popup && root.popupActions.length > 0
                    Layout.fillWidth: true
                    spacing: 2
                    Repeater {
                        model: root.popup ? root.popupActions : []
                        delegate: RippleButton {
                            id: segment
                            required property var modelData
                            required property int index
                            readonly property string symbol: modelData.reply ? "reply" : root.actionSymbol(modelData.text)
                            readonly property bool first: index === 0
                            readonly property bool last: index === root.popupActions.length - 1
                            width: (popupSegments.width - popupSegments.spacing * (root.popupActions.length - 1)) / root.popupActions.length
                            implicitHeight: 30
                            padding: 0
                            buttonRadiusTopLeft: first ? 15 : 6
                            buttonRadiusBottomLeft: first ? 15 : 6
                            buttonRadiusTopRight: last ? 15 : 6
                            buttonRadiusBottomRight: last ? 15 : 6
                            colBackground: first ? root.washTint(0.76) : Appearance.ink(0.08)
                            colBackgroundHover: first ? root.washTint(0.66) : Appearance.ink(0.14)
                            colRipple: root.washTint(0.55)
                            onClicked: {
                                if (modelData.reply) root.replyInSidebar();
                                else Notifications.attemptInvokeAction(root.newest?.notificationId, modelData.identifier);
                            }
                            contentItem: Item {
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    MaterialSymbol {
                                        id: segmentIcon
                                        visible: segment.symbol !== ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: segment.symbol
                                        iconSize: 16
                                        color: segment.first ? root.wash : Appearance.colors.colOnSurfaceVariant
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(implicitWidth, segment.width - 20 - (segmentIcon.visible ? segmentIcon.width + 6 : 0))
                                        elide: Text.ElideRight
                                        text: segment.modelData.text
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        font.weight: Font.DemiBold
                                        color: segment.first ? root.wash : Appearance.colors.colOnSurface
                                    }
                                }
                            }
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
                                    color: root.wash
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
