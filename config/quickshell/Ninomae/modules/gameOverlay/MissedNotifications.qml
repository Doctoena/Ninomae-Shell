import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// The in-game overlay's "While you played": notifications since the game started (since, ms), newest first. The newest
// has its text in full and, joined under it, a field to answer in when its app takes one (a Discord message), or its
// buttons named. The older ones are a line each. A click on one with something to open (its app's default action, or the
// click command it brought) opens it and the overlay closes (activated). × or Clear dismisses them (from the sidebar
// too). Hidden when there are none
EdgePanel {
    id: root
    property real since: 0
    signal putAway()
    signal activated()
    signal leftField() // Done typing: the keys are the overlay's again
    readonly property var items: since > 0 ? Notifications.list.filter(n => n.time >= since && !isSteamTip(n)).reverse() : []
    // The one on top: the newest, but not swapped under you while you're answering one
    property int heldId: -1
    readonly property var latest: items.find(n => n.notificationId === heldId) ?? items[0] ?? null
    readonly property var older: items.filter(n => n !== latest)
    property bool showAll: false
    readonly property int olderShown: 4
    // Steam's tip that comes with every game it starts ("Press Shift+Tab to begin"): nothing missed
    function isSteamTip(n) { return /^steam$/i.test(n.appName) && /Shift\+Tab/.test(`${n.summary} ${n.body}`); }
    function hasDefault(n) { return n.actions.some(a => a.identifier === "default"); }
    function openable(n) { return hasDefault(n) || !!n.execArgv; }
    function open(n) {
        if (hasDefault(n)) Notifications.attemptInvokeAction(n.notificationId, "default");
        else {
            Quickshell.execDetached(n.execArgv);
            Notifications.discardNotification(n.notificationId);
        }
        root.activated();
    }
    function plain(text) { return (text ?? "").replace(/<[^>]*>/g, ""); }
    function ago(n) {
        const minutes = Math.floor((Date.now() - n.time) / 60000);
        return minutes < 1 ? Translation.tr("now") : minutes < 60 ? Translation.tr("%1 min").arg(minutes) : Translation.tr("%1 h").arg(Math.floor(minutes / 60));
    }
    wanted: items.length > 0

    PanelHead {
        Layout.fillWidth: true
        icon: "notifications"
        title: Translation.tr("While you played")
        detail: String(root.items.length)
        onPutAway: root.putAway()
        HeadButton {
            symbol: "clear_all"
            tip: Translation.tr("Clear")
            onClicked: root.items.forEach(n => Notifications.discardNotification(n.notificationId))
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3

        // ── The one on top ──
        OverlayPiece {
            id: featured
            readonly property var n: root.latest
            readonly property bool urgent: n?.urgency === NotificationUrgency.Critical.toString()
            readonly property bool openable: n !== null && root.openable(n)
            readonly property bool canReply: n?.notification?.hasInlineReply ?? false
            readonly property var namedActions: canReply ? [] : (n?.actions ?? []).filter(a => a.identifier !== "default" && a.text).slice(0, 2)
            readonly property bool hasFoot: canReply || openable || namedActions.length > 0
            Layout.fillWidth: true
            implicitHeight: Math.max(words.implicitHeight, 42) + 20
            firstRow: true
            lastRow: !hasFoot && root.older.length === 0
            firstCol: true
            lastCol: true
            lit: urgent
            tone: urgent ? Appearance.colors.colError : Appearance.colors.colPrimary
            pointed: openable && featuredMouse.containsMouse
            MouseArea {
                id: featuredMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: featured.openable ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: if (featured.openable) root.open(featured.n)
            }
            AppPicture { id: face; x: 10; y: 10; size: 42; n: featured.n }
            ColumnLayout {
                id: words
                anchors { left: face.right; leftMargin: 11; right: parent.right; rightMargin: 12; top: parent.top; topMargin: 10 }
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    Layout.rightMargin: 26 // The ×
                    spacing: 8
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: featured.n?.summary ?? ""
                        textFormat: Text.PlainText
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colInk
                    }
                    StyledText {
                        Layout.maximumWidth: words.width * 0.45
                        elide: Text.ElideRight
                        text: featured.n ? [featured.n.appName, root.ago(featured.n)].filter(t => t).join(" · ") : ""
                        textFormat: Text.PlainText
                        font.pixelSize: 11
                        color: Appearance.colors.colSubtext
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.plain(featured.n?.body)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnLayer0
                }
            }
            DismissButton {
                anchors { right: parent.right; top: parent.top; margins: 7 }
                onClicked: Notifications.discardNotification(featured.n.notificationId)
            }
        }
        RowLayout { // Answer it
            id: replyRow
            readonly property bool ready: replyInput.text.trim() !== ""
            Layout.fillWidth: true
            visible: featured.canReply
            spacing: 3
            function send() {
                if (!ready || !featured.canReply) return;
                const n = featured.n;
                n.notification.sendInlineReply(replyInput.text.trim());
                replyInput.text = "";
                Notifications.discardNotification(n.notificationId);
                root.leftField();
            }
            OverlayPiece {
                Layout.fillWidth: true
                implicitHeight: 38
                firstCol: true
                lastRow: root.older.length === 0
                border.color: replyInput.activeFocus ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                StyledTextInput {
                    id: replyInput
                    anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: Appearance.colors.colInk
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    onActiveFocusChanged: hold()
                    onTextChanged: hold()
                    function hold() { root.heldId = activeFocus || text !== "" ? featured.n?.notificationId ?? -1 : -1; }
                    onAccepted: replyRow.send()
                    Keys.onEscapePressed: { text = ""; root.leftField(); }
                }
                StyledText {
                    visible: replyInput.text === ""
                    anchors { left: replyInput.left; right: replyInput.right; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight
                    text: Translation.tr("Reply to %1").arg(featured.n?.summary || featured.n?.appName || "")
                    textFormat: Text.PlainText
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
            OverlayButton {
                implicitHeight: 38
                lastCol: true
                lastRow: root.older.length === 0
                solid: replyRow.ready
                symbol: "send"
                label: Translation.tr("Send")
                available: replyRow.ready
                onClicked: replyRow.send()
            }
        }
        RowLayout { // Its buttons, named
            Layout.fillWidth: true
            visible: !featured.canReply && featured.hasFoot
            spacing: 3
            OverlayButton {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                visible: featured.openable
                firstCol: true
                lastCol: featured.namedActions.length === 0
                lastRow: root.older.length === 0
                symbol: "open_in_new"
                label: Translation.tr("Open")
                onClicked: root.open(featured.n)
            }
            Repeater {
                model: featured.namedActions
                OverlayButton {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    firstCol: !featured.openable && index === 0
                    lastCol: index === featured.namedActions.length - 1
                    lastRow: root.older.length === 0
                    label: modelData.text
                    onClicked: Notifications.attemptInvokeAction(featured.n.notificationId, modelData.identifier)
                }
            }
        }

        // ── The older ones, a line each ──
        Repeater {
            model: root.showAll ? root.older : root.older.slice(0, root.olderShown)
            OverlayPiece {
                id: row
                required property var modelData
                required property int index
                readonly property bool openable: root.openable(modelData)
                Layout.fillWidth: true
                implicitHeight: 40
                firstCol: true
                lastCol: true
                lastRow: index === root.older.length - 1
                pointed: openable && rowMouse.containsMouse
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: row.openable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (row.openable) root.open(row.modelData)
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 7 }
                    spacing: 10
                    AppPicture { size: 24; n: row.modelData }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: [row.modelData.summary, root.plain(row.modelData.body).split("\n")[0]].filter(t => t).join("  ·  ")
                        textFormat: Text.PlainText
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        text: root.ago(row.modelData)
                        font.pixelSize: 11
                        color: Appearance.colors.colSubtext
                    }
                    DismissButton { onClicked: Notifications.discardNotification(row.modelData.notificationId) }
                }
            }
        }
        OverlayButton { // The rest of them
            Layout.fillWidth: true
            visible: root.older.length > root.olderShown && !root.showAll
            firstCol: true
            lastCol: true
            lastRow: true
            symbol: "expand_more"
            label: Translation.tr("%1 more").arg(root.older.length - root.olderShown)
            onClicked: root.showAll = true
        }
    }

    component AppPicture: NotificationAppIcon {
        property var n
        property real size: 32
        implicitSize: size
        radius: size / 2
        imageRadius: size / 2
        appIcon: n?.appIcon ?? ""
        appName: n?.appName ?? ""
        summary: n?.summary ?? ""
        body: n?.body ?? ""
        image: n?.image ?? ""
        urgency: n?.urgency === NotificationUrgency.Critical.toString() ? NotificationUrgency.Critical : NotificationUrgency.Normal
    }
    component DismissButton: HeadButton {
        implicitWidth: 24
        implicitHeight: 24
        colBackground: "transparent"
        symbol: "close"
        tip: Translation.tr("Dismiss")
    }
}
