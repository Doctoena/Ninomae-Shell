import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell.Widgets

/**
 * Captures with nothing to show yet (E1): the page as it will be, waiting. The large picture's frame (the game's art
 * faint in it) says how to take one, the key as a chip, and the list's well beside it has empty rows, fading out.
 * Put it over the room under the banner, the same room the large picture and its well take.
 */
Item {
    id: root
    property var game: null
    property bool loading: false
    property string icon
    property string title
    // The line under it: `before`, the key as a chip, `after`. No key: `before` alone (what's missing for them)
    property string before
    property string key: ""
    property string after: ""
    readonly property real wellWidth: 344 // As the large picture's list
    readonly property real gap: 16
    readonly property string art: GameLauncherService.bannerArt(game) || GameLauncherService.localArt(game, "boxArt")

    GlassWell { // The large picture's place
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: list.left; rightMargin: root.gap }
        radius: 22
        ClippingRectangle {
            anchors { fill: parent; margins: 1 }
            radius: parent.radius - 1
            color: "transparent"
            Image {
                anchors.fill: parent
                source: root.art
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 1280 // Fixed: never follow an animating size (it would decode again and flicker)
                opacity: status === Image.Ready ? 0.22 : 0
                Behavior on opacity { NumberAnimation { duration: 300 } }
            }
        }
        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -6
            width: Math.min(parent.width - 48, implicitWidth)
            spacing: 14
            Rectangle { // A lit disc, as the page headers'
                anchors.horizontalCenter: parent.horizontalCenter
                width: 64; height: 64; radius: 32
                border { width: 1; color: Qt.alpha(Appearance.colors.colPrimary, 0.45) }
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Appearance.colors.colPrimary, 0.35) }
                    GradientStop { position: 1; color: Qt.alpha(Appearance.colors.colPrimary, 0.15) }
                }
                EdgeLight {
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14; rightMargin: 14; topMargin: 1 }
                    strength: 0.5
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.loading ? "hourglass_empty" : root.icon
                    iconSize: 28
                    color: Appearance.colors.colPrimary
                }
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.title
                font.pixelSize: Appearance.font.pixelSize.huge
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            Row {
                visible: !root.loading && root.before !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 7
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.before
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtextGlass
                }
                KeyChip { // Lighter than its usual fill, with a rim: it sits on the art
                    visible: root.key !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    key: root.key === "`" ? Translation.tr("` Backtick") : root.key // A lone ` is a speck
                    implicitHeight: 28
                    color: Qt.alpha(Appearance.colors.colOnLayer0, 0.12)
                    border { width: 1; color: Qt.alpha(Appearance.colors.colOnLayer0, 0.2) }
                    textColor: Appearance.colors.colOnLayer0
                }
                StyledText {
                    visible: root.key !== "" && root.after !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.after
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
    }

    GlassWell { // The list's well, its rows still empty
        id: list
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: root.wellWidth
        radius: 22
        Column {
            anchors { fill: parent; margins: 8 }
            spacing: 6
            clip: true
            Repeater {
                model: 5
                delegate: Item {
                    required property int index
                    width: parent.width
                    height: 64
                    opacity: 1 - index * 0.18
                    Rectangle { // The thumb's place
                        x: 6; y: 6; width: 92; height: 52
                        radius: 12
                        color: "transparent"
                        border { width: 1; color: Appearance.ink(0.14) }
                    }
                    Column {
                        x: 112
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        Rectangle { width: 120; height: 8; radius: 4; color: Appearance.ink(0.12) }
                        Rectangle { width: 64; height: 7; radius: 3.5; color: Appearance.ink(0.07) }
                    }
                }
            }
        }
    }
}
