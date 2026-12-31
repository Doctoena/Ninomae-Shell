import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// What's playing, a card on the in-game overlay's dock: the round cover with its title and artist, then previous, play
// or pause and next. Hidden with nothing playing
DockCard {
    id: root
    readonly property var player: MprisController.activePlayer
    visible: player !== null
    pad: 9
    spacing: 6
    ClippingRectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 42
        height: 42
        radius: 21
        color: Appearance.colors.colLayer4
        MaterialSymbol { anchors.centerIn: parent; text: "music_note"; iconSize: 22; color: Appearance.colors.colSubtext }
        Image {
            anchors.fill: parent
            source: root.player?.trackArtUrl ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 96
        }
    }
    Item { // Its words
        width: 114
        height: parent.height
        ColumnLayout {
            anchors { left: parent.left; leftMargin: 5; right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.player?.trackTitle || AppSearch.playerName(root.player)
                textFormat: Text.PlainText
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: Font.DemiBold
                color: Appearance.colors.colInk
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                visible: text !== ""
                text: root.player?.trackArtist ?? ""
                textFormat: Text.PlainText
                font.pixelSize: 11
                color: Appearance.colors.colSubtext
            }
        }
    }
    component Control: HeadButton {
        anchors.verticalCenter: parent?.verticalCenter
        size: 32
        opacity: enabled ? 1 : Appearance.fadeOff
    }
    Control { symbol: "skip_previous"; enabled: root.player?.canGoPrevious ?? false; onClicked: root.player.previous() }
    Control {
        size: 42
        symbol: root.player?.isPlaying ? "pause" : "play_arrow"
        solid: true
        enabled: root.player?.canTogglePlaying ?? false
        onClicked: root.player.togglePlaying()
    }
    Control { symbol: "skip_next"; enabled: root.player?.canGoNext ?? false; onClicked: root.player.next() }
}
