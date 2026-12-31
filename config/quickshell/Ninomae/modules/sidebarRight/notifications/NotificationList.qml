import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts

// The sidebar's notifications, in their frame (SidebarRightContent): a header card ("Notifications", a round Do not
// disturb and a Clear capsule that says how many), then the groups as separate cards washed in their apps' colours, the
// newest open and the rest folded to a line (see NotificationGroup). When there are none the header folds away and the
// frame holds one card: the lit tick and All caught up, with Do not disturb
ColumnLayout {
    id: root
    readonly property bool empty: Notifications.list.length === 0
    spacing: 0
    Rectangle { // The header
        Layout.fillWidth: true
        implicitHeight: root.empty ? 0 : 44
        radius: 16
        color: Appearance.ink(0.045)
        clip: true
        opacity: root.empty ? 0 : 1
        visible: opacity > 0
        Behavior on implicitHeight {
            animation: Appearance.animation.elementSettle.numberAnimation.createObject(this)
        }
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
            spacing: 6
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: Translation.tr("Notifications")
                font.weight: Font.DemiBold
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colOnLayer3
            }
            DoNotDisturbButton {}
            RippleButton { // Clear all, saying how many that is
                implicitWidth: clearRow.implicitWidth + 22
                implicitHeight: 28
                buttonRadius: 14
                padding: 0
                colBackground: Appearance.ink(0.07)
                colBackgroundHover: Appearance.ink(0.13)
                colRipple: Appearance.ink(0.16)
                onClicked: Notifications.discardAllNotifications()
                contentItem: Item {
                    Row {
                        id: clearRow
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "clear_all"
                            iconSize: 17
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("Clear %1").arg(Notifications.list.length)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                    }
                }
                StyledToolTip { text: Translation.tr("Clear all") }
            }
        }
    }
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        // As tall as the cards (or the "All caught up" line) want: the sidebar fits itself to this, and scrolls
        // the list once it's as tall as the screen allows
        Layout.preferredHeight: root.empty ? emptyCard.height : listView.contentHeight + listView.topMargin + listView.bottomMargin
        // A card coming or going: the sidebar glides to its new height. Short, as a card opening or folding already
        // animates its own height and this follows it every frame: a long glide here trailed it by a quarter second
        Behavior on Layout.preferredHeight {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
        NotificationListView { // Scrollable window
            id: listView
            anchors.fill: parent
            clip: true // No rounding layer: an offscreen layer that size is what hung the Intel GPU in the drawers
            popup: false
        }
        // Nothing to show: one line, the round accent tick with its glow as the tiles' icons (quiet while Do not disturb is
        // on, the bell lit instead), then Do not disturb: the header's, here while that's folded away
        RowLayout {
            id: emptyCard
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 48
            visible: opacity > 0
            opacity: root.empty ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: Appearance.ink(0.045)
                RowLayout {
                    anchors { fill: parent; leftMargin: 7; rightMargin: 10 }
                    spacing: 10
                    Rectangle {
                        implicitWidth: 34
                        implicitHeight: 34
                        radius: 17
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
                    DoNotDisturbButton {}
                }
            }
        }
    }
}
