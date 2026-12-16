import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts

// The sidebar's notifications, in its well (SidebarRightContent): a header with "Notifications" and how many in a
// small lit capsule, Do not disturb and Clear all as tinted discs, then the groups as cards washed in their apps'
// colours (P1, see NotificationGroup). When there are none (E6ba) the header folds away and the well holds one line:
// the lit tick, All caught up, and Do not disturb on the right
ColumnLayout {
    id: root
    readonly property bool empty: Notifications.list.length === 0
    spacing: 0
    Item { // The header, straight on the well
        Layout.fillWidth: true
        implicitHeight: root.empty ? 0 : 36
        clip: true
        opacity: root.empty ? 0 : 1
        Behavior on implicitHeight {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }
        Behavior on opacity {
            animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 2 }
            spacing: 6
            StyledText {
                text: Translation.tr("Notifications")
                font.weight: Font.DemiBold
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer3
            }
            LitCapsule { // How many, in a small lit capsule
                implicitWidth: Math.max(22, countText.implicitWidth + 12)
                implicitHeight: 18
                StyledText {
                    id: countText
                    anchors.centerIn: parent
                    text: Notifications.list.length
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colPrimary
                }
            }
            Item { Layout.fillWidth: true }
            DndDisc {}
            TintedDiscButton {
                symbol: "clear_all"
                tip: Translation.tr("Clear all")
                onClicked: Notifications.discardAllNotifications()
            }
        }
    }
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        // As tall as the cards (or the "All caught up" line) want: the sidebar fits itself to this, and scrolls
        // the list once it's as tall as the screen allows
        Layout.preferredHeight: root.empty ? emptyCard.height : listView.contentHeight + listView.topMargin + listView.bottomMargin
        Behavior on Layout.preferredHeight { // A card coming or going: the sidebar glides to its new height
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }
        NotificationListView { // Scrollable window
            id: listView
            anchors.fill: parent
            clip: true // No rounding layer: an offscreen layer that size is what hung the Intel GPU in the drawers
            popup: false
        }
        // Nothing to show: one line on the well, the round accent tick with its glow as the tiles' icons (quiet while
        // Do not disturb is on, the bell lit instead)
        Item {
            id: emptyCard
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 40
            visible: opacity > 0
            opacity: root.empty ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
            }
            RowLayout {
                anchors { fill: parent; leftMargin: 2; rightMargin: 2 }
                spacing: 10
                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 38
                    radius: 19
                    color: Notifications.silent ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
                        : Appearance.colors.colPrimary
                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }
                    Rectangle { // The glow
                        z: -1
                        anchors { fill: parent; margins: -3 }
                        radius: width / 2
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                        opacity: Notifications.silent ? 0 : 1
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: Notifications.silent ? "notifications_paused" : "done_all"
                        iconSize: 18
                        fill: 1
                        color: Notifications.silent ? Appearance.colors.colPrimary : Appearance.colors.colOnPrimary
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: -1
                    StyledText {
                        text: Notifications.silent ? Translation.tr("Do not disturb") : Translation.tr("All caught up")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer3
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: Notifications.silent ? Translation.tr("New ones wait here quietly")
                            : Translation.tr("New ones show up here")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtextGlass
                    }
                }
                DndDisc {} // The header's, here while the header is folded away
            }
        }
    }

    component DndDisc: TintedDiscButton {
        symbol: Notifications.silent ? "notifications_paused" : "notifications"
        toggled: Notifications.silent
        tip: Notifications.silent ? Translation.tr("Do not disturb is on. Pop-ups are held back")
            : Translation.tr("Do not disturb")
        onClicked: Notifications.silent = !Notifications.silent
    }
}
