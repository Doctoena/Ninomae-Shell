import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// The in-game overlay's "While you played": notifications since the game started (since, ms), newest first, a card
// each in its app's colour, as in the sidebar. The newest has its text in full and, under it, a field to answer in when
// its app takes one (a Discord message), or its buttons named. If it goes while you're answering, what you wrote stays
// with it, to copy. The older ones are a line each. A click on one with something to open (its app's default action, or
// the click command it brought) opens it and the overlay closes (activated). × or Clear dismisses them (from the sidebar too). Hidden when there are none
EdgePanel {
    id: root
    property real since: 0
    property real now: Date.now()
    signal putAway()
    signal activated()
    signal leftField() // Done typing: the keys are the overlay's again
    readonly property var items: since > 0 ? Notifications.list.filter(n => n.time >= since && !isSteamTip(n)).reverse() : []
    // The one on top: the newest, but not swapped under you while you're answering one
    property int heldId: -1
    property var held: null // What it said, for when it goes
    function answerable(n) { return n?.notification?.hasInlineReply ?? false; }
    // That one, or once it can't be answered any more the newest of the same conversation that can
    readonly property var heldItem: {
        if (heldId === -1) return null;
        const same = items.find(n => n.notificationId === heldId) ?? null;
        return answerable(same) ? same : items.find(n => answerable(n) && n.appName === held?.appName && n.summary === held?.summary) ?? same;
    }
    // None can, with an answer half written: that stays where it is, to copy. It never moves to someone else's message
    readonly property bool gone: heldId !== -1 && replyInput.text !== "" && !answerable(heldItem)
    readonly property var latest: heldItem ?? (gone ? held : items[0]) ?? null
    function letGo() {
        replyInput.text = "";
        root.leftField();
        heldId = -1;
    }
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
    // The icon it names, for its card's colour (red when it's urgent)
    function iconOf(n) { return n?.appIcon || ((n?.image ?? "").startsWith("image://icon/") ? n.image : ""); }
    function toneOf(n) { return n?.urgency === NotificationUrgency.Critical.toString() ? Appearance.colors.colError : IconColours.washFor(iconOf(n)); }
    function ago(n) {
        const minutes = Math.floor((now - n.time) / 60000);
        return minutes < 1 ? Translation.tr("now") : minutes < 60 ? Translation.tr("%1 min").arg(minutes) : Translation.tr("%1 h").arg(Math.floor(minutes / 60));
    }
    wanted: items.length > 0 || gone

    PanelHead {
        Layout.fillWidth: true
        icon: "notifications"
        title: Translation.tr("While you played")
        onPutAway: root.putAway()
        HeadButton {
            symbol: "clear_all"
            label: Translation.tr("Clear %1").arg(root.items.length)
            tip: Translation.tr("Clear all")
            onClicked: root.items.forEach(n => Notifications.discardNotification(n.notificationId))
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 5

        // ── The one on top ──
        WashCard {
            id: featured
            readonly property var n: root.latest
            readonly property bool openable: n !== null && !root.gone && root.openable(n)
            readonly property bool canReply: !root.gone && root.answerable(n)
            readonly property var namedActions: canReply || root.gone ? [] : (n?.actions ?? []).filter(a => a.identifier !== "default" && a.text).slice(0, 2)
            readonly property bool hasFoot: canReply || root.gone || openable || namedActions.length > 0
            Layout.fillWidth: true
            readonly property real headHeight: Math.max(words.implicitHeight, 42)
            implicitHeight: 12 + headHeight + (hasFoot ? 10 + foot.implicitHeight : 0) + 12
            wash: 0.26
            tone: root.toneOf(n)
            pointed: openable && featuredMouse.containsMouse
            MouseArea {
                id: featuredMouse
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: featured.hasFoot ? 12 + featured.headHeight + 5 : parent.height // Not round the buttons under it
                hoverEnabled: true
                cursorShape: featured.openable ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: if (featured.openable) root.open(featured.n)
            }
            AppPicture { id: face; x: 13; y: 12; size: 42; n: featured.n }
            ColumnLayout {
                id: words
                anchors { left: face.right; leftMargin: 13; right: parent.right; rightMargin: 14; top: parent.top; topMargin: 13 }
                spacing: 2
                Item { // Who, then the app · how long ago
                    Layout.fillWidth: true
                    Layout.rightMargin: 26 // The ×
                    implicitHeight: who.implicitHeight
                    StyledText {
                        id: who
                        width: Math.max(0, Math.min(implicitWidth, parent.width - from.width - 7))
                        elide: Text.ElideRight
                        text: featured.n?.summary ?? ""
                        textFormat: Text.PlainText
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colInk
                    }
                    NotificationMeta {
                        id: from
                        x: who.width + 7
                        width: Math.min(implicitWidth, parent.width * 0.45)
                        elide: Text.ElideRight
                        wash: featured.tone
                        text: featured.n ? [featured.n.appName, root.ago(featured.n)].filter(t => t).join(" · ") : ""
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
                anchors { right: parent.right; top: parent.top; margins: 10 }
                colBackground: Appearance.ink(0.08)
                onClicked: {
                    const wasGone = root.gone;
                    Notifications.discardNotification(featured.n.notificationId);
                    if (wasGone) root.letGo();
                }
            }
            ColumnLayout { // What you can do with it
                id: foot
                visible: featured.hasFoot
                anchors { left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 + featured.headHeight + 10 }
                spacing: 8
                StyledText {
                    Layout.fillWidth: true
                    Layout.leftMargin: 2
                    visible: root.gone
                    elide: Text.ElideRight
                    text: Translation.tr("This message is gone, so it can't be answered")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colInk
                }
                RowLayout { // Answer it, or keep what you wrote when it's gone
                    id: replyRow
                    readonly property bool ready: replyInput.text.trim() !== ""
                    Layout.fillWidth: true
                    visible: featured.canReply || root.gone
                    spacing: 6
                    function copy() {
                        Quickshell.clipboardText = replyInput.text;
                        root.letGo();
                    }
                    function send() {
                        if (!ready || !featured.canReply) return;
                        const n = featured.n;
                        n.notification.sendInlineReply(replyInput.text.trim());
                        replyInput.text = "";
                        Notifications.discardNotification(n.notificationId);
                        root.leftField();
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: 17
                        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
                        border { width: 1; color: replyInput.activeFocus ? featured.tone : ColorUtils.transparentize(featured.tone, 0.7) }
                        StyledTextInput {
                            id: replyInput
                            anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            color: Appearance.colors.colInk
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            onActiveFocusChanged: hold()
                            onTextChanged: hold()
                            function hold() {
                                const n = activeFocus || text !== "" ? featured.n : null;
                                if ((n?.notificationId ?? -1) === root.heldId) return;
                                root.held = n === null ? null : { notificationId: n.notificationId, time: n.time, appName: n.appName, appIcon: n.appIcon,
                                    summary: n.summary, body: n.body, image: n.image, urgency: n.urgency, actions: [] };
                                root.heldId = n?.notificationId ?? -1;
                            }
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
                    HeadButton { // Send, or copy it
                        size: 34
                        solid: replyRow.ready
                        tone: featured.tone
                        colBackground: replyRow.ready ? featured.tone : ColorUtils.transparentize(featured.tone, 0.8)
                        colSymbol: replyRow.ready ? Appearance.m3colors.m3background : featured.tone
                        symbol: root.gone ? "content_copy" : "send"
                        tip: root.gone ? Translation.tr("Copy") : Translation.tr("Send")
                        onClicked: {
                            if (!replyRow.ready) replyInput.forceActiveFocus();
                            else if (root.gone) replyRow.copy();
                            else replyRow.send();
                        }
                    }
                }
                RowLayout { // Its buttons, named
                    Layout.fillWidth: true
                    visible: !featured.canReply && !root.gone && featured.hasFoot
                    spacing: 6
                    OverlayButton {
                        implicitHeight: 34
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        visible: featured.openable
                        tone: featured.tone
                        lit: true
                        symbol: "open_in_new"
                        label: Translation.tr("Open")
                        onClicked: root.open(featured.n)
                    }
                    Repeater {
                        model: featured.namedActions
                        OverlayButton {
                            implicitHeight: 34
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            tone: featured.tone
                            lit: !featured.openable && index === 0
                            label: modelData.text
                            onClicked: Notifications.attemptInvokeAction(featured.n.notificationId, modelData.identifier)
                        }
                    }
                }
            }
        }

        // ── The older ones, a line each ──
        Repeater {
            model: root.showAll ? root.older : root.older.slice(0, root.olderShown)
            WashCard {
                id: row
                required property var modelData
                readonly property bool openable: root.openable(modelData)
                Layout.fillWidth: true
                implicitHeight: 44
                wash: 0.13
                tone: root.toneOf(modelData)
                pointed: openable && rowMouse.containsMouse
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: row.openable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (row.openable) root.open(row.modelData)
                }
                HoverHandler { id: rowHover }
                RowLayout {
                    anchors { fill: parent; leftMargin: 11; rightMargin: rowHover.hovered ? 10 : 14 }
                    spacing: 12
                    AppPicture { size: 26; n: row.modelData }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: `<b>${StringUtils.escapeHtml(row.modelData.summary ?? "")}</b>&nbsp;&nbsp;${StringUtils.escapeHtml(root.plain(row.modelData.body).split("\n")[0])}`
                        textFormat: Text.StyledText
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText { // Pointed at, it gives way to the ×
                        visible: !rowHover.hovered
                        text: root.ago(row.modelData)
                        font.pixelSize: 11
                        color: Appearance.colors.colSubtext
                    }
                    DismissButton { visible: rowHover.hovered; onClicked: Notifications.discardNotification(row.modelData.notificationId) }
                }
            }
        }
        OverlayButton { // The rest of them
            implicitHeight: 34
            Layout.fillWidth: true
            visible: root.older.length > root.olderShown && !root.showAll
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
        color: ColorUtils.transparentize(root.toneOf(n), 0.82)
        Component.onCompleted: IconColours.request(root.iconOf(n))
        onNChanged: IconColours.request(root.iconOf(n))
        Rectangle { // Its ring
            anchors { fill: parent; margins: -2.5 }
            radius: width / 2
            color: "transparent"
            border { width: 1.5; color: root.toneOf(parent.n) }
        }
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
