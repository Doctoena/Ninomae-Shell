import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts

// The sidebar's notifications, in its well (SidebarRightContent): a header split into joined pieces like the small
// toggles ("Notifications" with how many in a small lit capsule | Do not disturb | Clear all), then joined 2 px under
// it the groups as one stack of cards washed in their apps' colours, the newest open and the rest folded to a line (see NotificationGroup).
// When there are none the header folds away and the well holds one line: the lit tick, All caught up, and Do not
// disturb on the right
ColumnLayout {
    id: root
    readonly property bool empty: Notifications.list.length === 0
    spacing: 0
    Item { // The header: joined pieces, 2 px apart, round at the top corners (the stack joins under it)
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
            anchors.fill: parent
            spacing: 2
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                topLeftRadius: 18
                bottomLeftRadius: 6
                topRightRadius: 6
                bottomRightRadius: 6
                color: Appearance.ink(0.04)
                border { width: 1; color: Appearance.ink(0.09) }
                Row {
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("Notifications")
                        font.weight: Font.DemiBold
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnLayer3
                    }
                    LitCapsule { // How many, in a small lit capsule
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(22, countText.implicitWidth + 12)
                        height: 18
                        StyledText {
                            id: countText
                            anchors.centerIn: parent
                            text: Notifications.list.length
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colPrimary
                        }
                    }
                }
            }
            HeaderPiece { // Do not disturb, tinted while on
                symbol: Notifications.silent ? "notifications_paused" : "notifications"
                lit: Notifications.silent
                tip: Notifications.silent ? Translation.tr("Do not disturb is on. Pop-ups are held back")
                    : Translation.tr("Do not disturb")
                onClicked: Notifications.silent = !Notifications.silent
            }
            HeaderPiece {
                symbol: "clear_all"
                last: true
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

    // A button piece of the header: a shade deeper when pointed at, tinted while on, round at the top right if last
    component HeaderPiece: RippleButton {
        id: piece
        property string symbol
        property string tip
        property bool lit: false
        property bool last: false
        Layout.fillHeight: true
        implicitWidth: 44
        padding: 0
        buttonRadiusTopLeft: 6
        buttonRadiusBottomLeft: 6
        buttonRadiusTopRight: last ? 18 : 6
        buttonRadiusBottomRight: 6
        colBackground: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.04)
        colBackgroundHover: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.09)
        colRipple: Appearance.ink(0.16)
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: piece.symbol
                iconSize: 18
                fill: piece.lit ? 1 : 0
                color: piece.lit ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
            }
        }
        StyledToolTip { text: piece.tip }
    }
    component DndDisc: TintedDiscButton {
        symbol: Notifications.silent ? "notifications_paused" : "notifications"
        toggled: Notifications.silent
        tip: Notifications.silent ? Translation.tr("Do not disturb is on. Pop-ups are held back")
            : Translation.tr("Do not disturb")
        onClicked: Notifications.silent = !Notifications.silent
    }
}
