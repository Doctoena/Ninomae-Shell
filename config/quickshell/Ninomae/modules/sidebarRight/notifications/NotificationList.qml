import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts

// The sidebar's notifications, in its well (SidebarRightContent): a header with "Notifications" and how many in a
// small lit capsule, Do not disturb and
// Clear all as tinted discs (Clear all only while there's something to clear), then the groups as cards like the
// pop-ups (P4, see NotificationGroup), or when there are none a slim capsule saying so (F3a, as the Internet tile)
ColumnLayout {
    spacing: 0
    Item { // The header, straight on the well
        Layout.fillWidth: true
        implicitHeight: 36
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
                visible: Notifications.list.length > 0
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
            HeaderButton {
                symbol: Notifications.silent ? "notifications_paused" : "notifications"
                toggled: Notifications.silent
                tip: Notifications.silent ? Translation.tr("Do not disturb is on. Pop-ups are held back")
                    : Translation.tr("Do not disturb")
                onClicked: Notifications.silent = !Notifications.silent
            }
            HeaderButton {
                visible: Notifications.list.length > 0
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
        Layout.preferredHeight: Notifications.list.length === 0 ? emptyCard.height + 4 : listView.contentHeight + listView.topMargin + listView.bottomMargin
        Behavior on Layout.preferredHeight { // A card coming or going: the sidebar glides to its new height
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }
        NotificationListView { // Scrollable window
            id: listView
            anchors.fill: parent
            clip: true // No rounding layer: an offscreen layer that size is what hung the Intel GPU in the drawers
            popup: false
        }
        // Nothing to show: a card like a notification's (E1), the round accent tick with its glow as the tiles' icons
        Rectangle {
            id: emptyCard
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 4 }
            height: 50
            radius: 25
            color: Appearance.ink(0.04)
            border { width: 1; color: Appearance.ink(0.09) }
            visible: opacity > 0
            opacity: Notifications.list.length === 0 ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
            }
            RowLayout {
                anchors { fill: parent; leftMargin: 6; rightMargin: 14 }
                spacing: 10
                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 38
                    radius: 19
                    color: Appearance.colors.colPrimary
                    Rectangle { // The glow
                        z: -1
                        anchors { fill: parent; margins: -3 }
                        radius: width / 2
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: Notifications.silent ? "notifications_paused" : "done_all"
                        iconSize: 18
                        fill: 1
                        color: Appearance.colors.colOnPrimary
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: -1
                    StyledText {
                        text: Translation.tr("All caught up")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer3
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: Notifications.silent ? Translation.tr("Do not disturb is on. New ones wait here")
                            : Translation.tr("New ones show up here")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtextGlass
                    }
                }
            }
        }
    }
    // A button on the header: a disc tinted in the accent, as the ones by your name at the top
    component HeaderButton: IconButton {
        size: 30
        round: true
        filled: true
        iconSize: 15
        colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.74)
        colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)
    }
}
