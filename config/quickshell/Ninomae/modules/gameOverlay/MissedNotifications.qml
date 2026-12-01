import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// The in-game overlay's "While you played": notifications since the game started (since, ms), newest first.
// The newest is featured as a pop-up (a well lit by its app icon's colour, IconColours), its text in full and its
// buttons named (Open, and the app's own). The older ones are rows of one well. A click on one with
// something to open (its app's default action, as a Discord message's, or the click command it brought) opens
// it and the overlay closes (activated). × or Clear dismisses them (from the sidebar too). Hidden when there
// are none
ColumnLayout {
    id: root
    property real since: 0
    readonly property var items: since > 0 ? Notifications.list.filter(n => n.time >= since && !isSteamTip(n)).reverse() : []
    readonly property var newest: items[0] ?? null
    // Steam's tip that comes with every game it starts ("Press Shift+Tab to begin"): nothing missed
    function isSteamTip(n) { return /^steam$/i.test(n.appName) && /Shift\+Tab/.test(`${n.summary} ${n.body}`); }
    signal activated()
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
    visible: items.length > 0
    spacing: 8

    OverlayPanelHead {
        Layout.fillWidth: true
        icon: "notifications"
        title: Translation.tr("While you played")
        detail: root.items.length === 1 ? Translation.tr("1 notification") : Translation.tr("%1 notifications").arg(root.items.length)
        OverlayChip {
            iconName: "clear_all"
            label: Translation.tr("Clear")
            onClicked: root.items.forEach(n => Notifications.discardNotification(n.notificationId))
        }
    }

    // ── The newest, featured ──
    GlassWell {
        id: featured
        readonly property var n: root.newest
        readonly property bool urgent: n?.urgency === NotificationUrgency.Critical.toString()
        readonly property string appIcon: n?.appIcon ?? ""
        onAppIconChanged: IconColours.request(appIcon)
        Component.onCompleted: IconColours.request(appIcon)
        readonly property color tint: urgent ? Appearance.colors.colError : IconColours.colourFor(appIcon)
        readonly property var namedActions: (n?.actions ?? []).filter(a => a.identifier !== "default" && a.text).slice(0, 2)
        Layout.fillWidth: true
        visible: n !== null
        implicitHeight: Math.max(featuredColumn.implicitHeight, 44) + 28
        radius: 22
        LitCapsule {
            anchors.fill: parent
            radius: parent.radius
            colour: featured.tint
            strength: 1.1
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: featured.n && root.openable(featured.n) ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (featured.n && root.openable(featured.n)) root.open(featured.n)
        }
        RingedIcon {
            id: featuredIcon
            x: 14
            y: 14
            size: 44
            n: featured.n
            tint: featured.tint
        }
        ColumnLayout {
            id: featuredColumn
            anchors { left: featuredIcon.right; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 14; topMargin: 14 }
            spacing: 3
            RowLayout {
                Layout.fillWidth: true
                Layout.rightMargin: 26 // The ×
                spacing: 8
                StyledText {
                    Layout.preferredWidth: Math.min(implicitWidth, featuredColumn.width * 0.5) // Not from the row's width: that loops the layout
                    elide: Text.ElideRight
                    text: featured.n?.summary ?? ""
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colInk
                }
                OverlayTag {
                    implicitHeight: 20
                    lit: true
                    colour: featured.tint
                    text: featured.n ? [featured.n.appName, root.ago(featured.n)].filter(t => t).join(" · ") : ""
                }
                Item { Layout.fillWidth: true }
            }
            StyledText {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.plain(featured.n?.body)
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.1)
            }
            GlassStrip { // Its buttons, named
                id: strip
                readonly property bool canOpen: featured.n !== null && root.openable(featured.n)
                Layout.topMargin: 8
                Layout.maximumWidth: featuredColumn.width
                visible: canOpen || featured.namedActions.length > 0
                StripAction {
                    visible: strip.canOpen
                    implicitHeight: 34
                    first: true
                    lit: true
                    colour: featured.tint
                    symbol: "open_in_new"
                    label: Translation.tr("Open")
                    onClicked: root.open(featured.n)
                }
                Repeater {
                    model: featured.namedActions
                    StripAction {
                        required property var modelData
                        required property int index
                        implicitHeight: 34
                        first: !strip.canOpen && index === 0
                        lit: first
                        last: index === featured.namedActions.length - 1
                        colour: featured.tint
                        label: modelData.text
                        onClicked: Notifications.attemptInvokeAction(featured.n.notificationId, modelData.identifier)
                    }
                }
            }
        }
        DismissButton {
            anchors { right: parent.right; top: parent.top; margins: 8 }
            onClicked: Notifications.discardNotification(featured.n.notificationId)
        }
    }

    // ── The older ones, a row each in one well ──
    GlassWell {
        Layout.fillWidth: true
        visible: root.items.length > 1
        implicitHeight: rows.implicitHeight
        radius: 22
        Column {
            id: rows
            width: parent.width
            Repeater {
                model: root.items.slice(1)
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool openable: root.openable(modelData)
                    Component.onCompleted: IconColours.request(modelData.appIcon)
                    width: rows.width
                    height: 52
                    Rectangle {
                        anchors { fill: parent; margins: 4 }
                        radius: 18
                        color: Appearance.ink(row.openable && rowMouse.containsMouse ? 0.06 : 0)
                    }
                    Rectangle {
                        visible: row.index > 0
                        anchors { left: parent.left; right: parent.right; leftMargin: 56; rightMargin: 14 }
                        height: 1
                        color: Appearance.ink(0.07)
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: row.openable ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: if (row.openable) root.open(row.modelData)
                    }
                    RowLayout {
                        anchors { left: parent.left; right: parent.right; leftMargin: 12; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 12
                        RingedIcon {
                            size: 32
                            n: row.modelData
                            tint: IconColours.colourFor(row.modelData.appIcon)
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: row.modelData.summary
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colInk
                            }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: [row.modelData.appName, root.ago(row.modelData), root.plain(row.modelData.body).split("\n")[0]].filter(t => t).join("  ·  ")
                                font.pixelSize: 11
                                color: Appearance.colors.colSubtext
                            }
                        }
                        DismissButton {
                            onClicked: Notifications.discardNotification(row.modelData.notificationId)
                        }
                    }
                }
            }
        }
    }

    component RingedIcon: Rectangle { // An app's icon or picture, round, in a ring of its colour
        id: ringed
        property var n
        property color tint
        property real size: 32
        implicitWidth: size
        implicitHeight: size
        radius: size / 2
        color: "transparent"
        border { width: 2; color: ringed.tint }
        NotificationAppIcon {
            anchors.centerIn: parent
            implicitSize: ringed.size - 8
            radius: implicitSize / 2
            imageRadius: implicitSize / 2
            appIcon: ringed.n?.appIcon ?? ""
            appName: ringed.n?.appName ?? ""
            summary: ringed.n?.summary ?? ""
            body: ringed.n?.body ?? ""
            image: ringed.n?.image ?? ""
            urgency: ringed.n?.urgency === NotificationUrgency.Critical.toString() ? NotificationUrgency.Critical : NotificationUrgency.Normal
        }
    }
    component DismissButton: RippleButton {
        implicitWidth: 26
        implicitHeight: 26
        padding: 0
        horizontalPadding: 0
        buttonRadius: height / 2
        colBackground: "transparent"
        colBackgroundHover: Appearance.ink(0.1)
        colRipple: Appearance.ink(0.16)
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            text: "close"
            iconSize: 16
            color: Appearance.colors.colSubtext
        }
        StyledToolTip { text: Translation.tr("Dismiss") }
    }
}
