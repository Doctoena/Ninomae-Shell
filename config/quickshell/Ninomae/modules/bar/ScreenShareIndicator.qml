import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

// While something captures your screen: a red disc with the screen icon and who's sharing, on a segment lit in red
// (BarContent). Clicked, a drawer: each share (the app, what it's sharing, for how long) with Stop sharing
MouseArea {
    id: root
    property bool open: false
    readonly property var shares: ScreenShare.shares
    implicitWidth: row.implicitWidth + 4 + 12
    implicitHeight: 36 // As every part of the bar
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: open = !open
    Connections {
        target: ScreenShare
        function onActiveChanged() { if (!ScreenShare.active) root.open = false; }
    }

    HoverLine { shown: root.containsMouse && !root.open; capsule: true }

    Row {
        id: row
        x: 4 // The disc concentric with the segment's round end
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 11
            color: Appearance.colors.colError
            MaterialSymbol {
                anchors.centerIn: parent
                text: "screen_share"
                iconSize: 14
                fill: 1
                color: Appearance.colors.colOnError
            }
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.shares.length > 1 ? Translation.tr("%1 sharing").arg(root.shares.length) : (root.shares[0]?.name ?? "")
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
    }

    BarDrawerPopup {
        hoverTarget: root
        openOnHover: false
        wanted: root.open && ScreenShare.active
        Item { // Fixed-width wrapper: the drawer sizes itself from this (a layout ignores a set implicitWidth)
            implicitWidth: 340
            implicitHeight: shareCol.implicitHeight + 6
            ColumnLayout {
                id: shareCol
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 8
                Repeater {
                    model: root.shares
                    ShareCard {
                        required property var modelData
                        share: modelData
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }

    // A share: the app's icon in a red ring, "<app> is sharing your screen", what and how long; Stop sharing
    component ShareCard: Item {
        id: card
        property var share
        // Minutes, kept current by the clock's tick
        readonly property int minutes: Math.max(0, Math.floor((DateTime.clock.date.getTime() - (share?.since ?? 0)) / 60000))
        readonly property string what: root.shares.length > 1 || ScreenShare.kind === "" ? ""
            : ScreenShare.kind === "window" ? Translation.tr("A window: %1").arg(ScreenShare.target) : Translation.tr("Your whole screen")
        implicitHeight: cardCol.implicitHeight + 24
        GlassWell { anchors.fill: parent }
        ColumnLayout {
            id: cardCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 12
            RowLayout {
                spacing: 12
                Rectangle {
                    implicitWidth: 44
                    implicitHeight: 44
                    radius: 22
                    color: ColorUtils.transparentize(Appearance.colors.colError, 0.8)
                    border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colError, 0.5) }
                    IconImage {
                        visible: (card.share?.icon ?? "") !== ""
                        anchors.centerIn: parent
                        implicitSize: 26
                        source: Quickshell.iconPath(card.share?.icon ?? "", true)
                    }
                    MaterialSymbol {
                        visible: (card.share?.icon ?? "") === ""
                        anchors.centerIn: parent
                        text: "screen_share"
                        iconSize: 22
                        fill: 1
                        color: Appearance.colors.colError
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    StyledText { // A long name takes a second line rather than being cut
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: Translation.tr("%1 is sharing your screen").arg(card.share?.name ?? "")
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: [card.what, card.minutes < 1 ? Translation.tr("just now") : Translation.tr("for %1 min").arg(card.minutes)]
                            .filter(s => s).join(" · ")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                }
            }
            RippleButton {
                Layout.fillWidth: true
                implicitHeight: 38
                buttonRadius: 19
                colBackground: Appearance.colors.colError
                colBackgroundHover: ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colOnError, 0.88)
                colRipple: Appearance.colors.colErrorContainer
                onClicked: ScreenShare.stop(card.share.node)
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "stop_screen_share"
                            iconSize: 17
                            color: Appearance.colors.colOnError
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("Stop sharing")
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnError
                        }
                    }
                }
            }
        }
    }
}
