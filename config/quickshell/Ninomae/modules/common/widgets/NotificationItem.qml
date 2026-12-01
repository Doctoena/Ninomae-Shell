import qs
import qs.modules.common
import qs.services
import qs.modules.common.functions
import "notification_utils.js" as NotificationUtils
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// One notification (C4, the pop-ups and the sidebar alike): a round picture in a ring of its app's colour (tint), a
// bold title with "App · time" in a lit chip at its end, copy / × after the chip once pointed at, the body, then the
// app's actions as one segmented capsule along the foot, the first lit in the tint.
Item {
    id: root
    property var notificationObject
    property bool expanded: false
    property bool onlyNotification: false
    property bool compact: false // Sidebar: shorter collapsed bodies
    property string appLabel: "" // A lone notification: its app, in the chip before the time (no header line)
    property color tint: Appearance.colors.colPrimary
    readonly property string time: NotificationUtils.getFriendlyNotifTimeString(notificationObject?.time)
    property real dragConfirmThreshold: 70
    property real dismissOvershoot: 20
    property var qmlParent: root?.parent?.parent
    property var parentDragIndex: qmlParent?.dragIndex ?? -1
    property var parentDragDistance: qmlParent?.dragDistance ?? 0
    property var dragIndexDiff: Math.abs(parentDragIndex - index)
    property real xOffset: dragIndexDiff == 0 ? parentDragDistance :
        Math.abs(parentDragDistance) > dragConfirmThreshold ? 0 :
        dragIndexDiff == 1 ? (parentDragDistance * 0.3) :
        dragIndexDiff == 2 ? (parentDragDistance * 0.1) : 0
    readonly property bool isUrgent: notificationObject?.urgency === NotificationUrgency.Critical.toString()
    readonly property int actionCount: notificationObject?.actions?.length ?? 0
    // Always on the newest notification of a group; the older ones only once expanded
    readonly property bool showActions: actionCount > 0 && (expanded || onlyNotification || root.index === 0)
    readonly property string bodyContent: processNotificationBody(notificationObject?.body ?? "", notificationObject?.appName || notificationObject?.summary).replace(/\n/g, "<br/>")
    // Collapsed group rows get one line in the sidebar (two in popups); a lone notification a few more
    readonly property int bodyLines: expanded ? 10 : onlyNotification ? (compact ? 3 : 10) : (compact ? 1 : 2)
    implicitHeight: background.implicitHeight

    // A symbol for an action's label, if it's a common one (else just the label)
    function actionSymbol(label) {
        const t = (label ?? "").toLowerCase();
        if (t === "open" || t === "view" || t === "show") return "arrow_outward";
        if (t.startsWith("reply")) return "reply";
        if (t.startsWith("mark") && t.includes("read")) return "done_all";
        if (t === "copy") return "content_copy";
        if (t === "dismiss" || t === "close") return "close";
        if (t.includes("folder")) return "folder_open";
        return "";
    }
    function processNotificationBody(body, appName) {
        // No <img> tags: Qt would load them, and a remote one tells its server you're looking (tracking
        // pixel). App icons and image previews come from their own fields, not the body
        let processedBody = (body ?? "").replace(/<\s*img\b[^>]*>/gi, "")
        if (appName) {
            const lowerApp = appName.toLowerCase()
            const chromiumBrowsers = [
                "brave", "chrome", "chromium", "vivaldi", "opera", "microsoft edge"
            ]
            if (chromiumBrowsers.some(name => lowerApp.includes(name))) {
                const lines = processedBody.split('\n\n')
                if (lines.length > 1 && lines[0].startsWith('<a')) {
                    processedBody = lines.slice(1).join('\n\n')
                }
            }
        }
        return processedBody
    }
    function destroyWithAnimation(left = false) {
        root.qmlParent.resetDrag()
        background.anchors.leftMargin = background.anchors.leftMargin;
        destroyAnimation.left = left;
        destroyAnimation.running = true;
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
            Notifications.discardNotification(notificationObject?.notificationId);
        }
    }
    DragManager {
        id: dragManager
        anchors.fill: root
        interactive: expanded
        automaticallyReset: false
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) {
                root.destroyWithAnimation();
            }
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
        width: parent.width
        anchors.left: parent.left
        anchors.leftMargin: root.xOffset
        radius: Appearance.rounding.normal
        color: "transparent"
        Behavior on anchors.leftMargin {
            enabled: !dragManager.dragging
            NumberAnimation {
                duration: Appearance.animation.elementMove.duration
                easing.type: Appearance.animation.elementMove.type
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        implicitHeight: row.implicitHeight + 16 + (root.showActions ? actionBar.implicitHeight + 10 : 0)
        HoverHandler { id: rowHover }

        Item { // The actions as one segmented glass capsule along the foot, the first part lit in the tint
            id: actionBar
            visible: root.showActions
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
            implicitHeight: 34
            height: implicitHeight
            readonly property var actions: root.showActions ? (root.notificationObject?.actions ?? []) : []
            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: ColorUtils.transparentize(Appearance.colors.colInk, 0.95)
                border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }
            }
            Row {
                id: segments
                anchors.fill: parent
                Repeater {
                    model: actionBar.actions
                    delegate: MouseArea {
                        id: segment
                        required property var modelData
                        required property int index
                        readonly property bool first: index === 0
                        readonly property string symbol: root.actionSymbol(modelData.text)
                        width: segments.width / actionBar.actions.length
                        height: segments.height
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Notifications.attemptInvokeAction(root.notificationObject?.notificationId, modelData.identifier)
                        LitCapsule {
                            visible: segment.first
                            anchors { fill: parent; margins: 3 }
                            colour: root.tint
                            strength: segment.containsMouse ? 2.4 : 1.9
                        }
                        EdgeLight {
                            visible: segment.first
                            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14; rightMargin: 14; topMargin: 4 }
                            strength: 0.4
                        }
                        Rectangle { // The others: a soft capsule while pointed at
                            visible: !segment.first
                            anchors { fill: parent; margins: 3 }
                            radius: height / 2
                            color: segment.containsMouse ? ColorUtils.transparentize(Appearance.colors.colInk, 0.93) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                        Rectangle { // Hairline between the unlit parts
                            visible: segment.index > 1
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            width: 1
                            height: 14
                            color: ColorUtils.transparentize(Appearance.colors.colInk, 0.88)
                        }
                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialSymbol {
                                id: segmentIcon
                                anchors.verticalCenter: parent.verticalCenter
                                visible: segment.symbol !== ""
                                text: segment.symbol
                                iconSize: 15
                                fill: 1
                                color: segment.first ? ColorUtils.mix(root.tint, Appearance.colors.colInk, 0.8) : Appearance.colors.colOnSurfaceVariant
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, segment.width - 20 - (segmentIcon.visible ? segmentIcon.width + 6 : 0))
                                elide: Text.ElideRight
                                text: segment.modelData.text
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: segment.first ? Font.DemiBold : Font.Medium
                                color: segment.first ? ColorUtils.mix(root.tint, Appearance.colors.colInk, 0.45) : Appearance.colors.colOnLayer3
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            id: row
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            spacing: 12

            // ── Picture: the notification's image (avatar, game art…), or the app's icon in a tinted badge ──
            NotificationAppIcon {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 3
                Layout.leftMargin: 3
                implicitSize: 40
                radius: implicitSize / 2
                imageRadius: radius
                Rectangle { // A fine ring of its app's colour round the picture
                    anchors { fill: parent; margins: -3 }
                    radius: width / 2
                    color: "transparent"
                    border { width: 1.5; color: ColorUtils.transparentize(root.tint, 0.35) }
                }
                image: root.notificationObject?.image ?? ""
                appIcon: root.notificationObject?.appIcon ?? ""
                appName: root.notificationObject?.appName ?? ""
                summary: root.notificationObject?.summary ?? ""
                body: root.notificationObject?.body ?? ""
                urgency: root.isUrgent ? NotificationUrgency.Critical : NotificationUrgency.Normal
                color: root.isUrgent ? ColorUtils.transparentize(Appearance.colors.colError, 0.82)
                                     : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.85)
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                // Title, its chip, and (pointed at) copy / dismiss
                RowLayout {
                    Layout.fillWidth: true
                    Layout.minimumHeight: 22
                    spacing: 6
                    StyledText {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: root.notificationObject?.summary || ""
                        textFormat: Text.PlainText // Plain text by spec; markup here would also load <img>
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.Bold
                        color: root.isUrgent ? Appearance.colors.colError : Appearance.colors.colOnSurface
                    }
                    LitCapsule { // "App · time" in a small capsule lit in its app's colour
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: chipRow.implicitWidth + 18
                        implicitHeight: 22
                        colour: root.tint
                        strength: 1.2
                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 6
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 7
                                height: 7
                                radius: 3.5
                                color: root.tint
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: text !== ""
                                text: root.appLabel
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: Font.DemiBold
                                color: ColorUtils.mix(root.tint, Appearance.colors.colInk, 0.55)
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: root.time !== ""
                                text: (root.appLabel !== "" ? "· " : "") + root.time
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: ({})
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                    Item { // Copy / dismiss, after the chip once pointed at
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: rowHover.hovered ? hoverButtons.implicitWidth : 0
                        implicitHeight: hoverButtons.implicitHeight
                        Row {
                            id: hoverButtons
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            opacity: rowHover.hovered ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                            RowIconButton {
                                id: copyButton
                                iconName: copied ? "check" : "content_copy"
                                tooltipText: Translation.tr("Copy")
                                property bool copied: false
                                onClicked: {
                                    Quickshell.clipboardText = root.notificationObject?.body ?? "";
                                    copied = true;
                                    copiedReset.restart();
                                }
                                Timer { id: copiedReset; interval: 1500; onTriggered: copyButton.copied = false }
                            }
                            RowIconButton {
                                iconName: "close"
                                tooltipText: Translation.tr("Dismiss")
                                onClicked: root.destroyWithAnimation()
                            }
                        }
                    }
                }

                StyledText { // Body
                    Layout.fillWidth: true
                    visible: root.bodyContent !== ""
                    text: root.bodyContent
                    textFormat: Text.StyledText
                    wrapMode: Text.Wrap
                    maximumLineCount: root.bodyLines
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnSurfaceVariant
                    onLinkActivated: (link) => {
                        StringUtils.openWebLink(link) // Any app's text: only web and email links
                        GlobalStates.sidebarRightOpen = false
                    }
                    PointingHandLinkHover {}
                }
            }
        }
    }

    // Small round icon button for the hover corner ("icon" is a reserved Button property, hence iconName)
    component RowIconButton: RippleButton {
        id: iconButton
        property string iconName
        property string tooltipText
        implicitWidth: 26; implicitHeight: implicitWidth
        buttonRadius: implicitWidth / 2
        padding: 0
        colBackground: "transparent"
        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.88)
        colRipple: ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.8)
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: iconButton.iconName
                iconSize: 16
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
        StyledToolTip { text: iconButton.tooltipText }
    }
}
