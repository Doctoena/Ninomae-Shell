import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// What's playing, on the in-game overlay's dock: the cover with its title and artist, then previous, play or pause and
// next, joined. Hidden with nothing playing
Row {
    id: root
    readonly property var player: MprisController.activePlayer
    visible: player !== null
    spacing: 3
    OverlayPiece {
        width: 172
        height: 60
        firstRow: true
        lastRow: true
        firstCol: true
        cap: 20
        ClippingRectangle {
            id: cover
            x: 9
            anchors.verticalCenter: parent.verticalCenter
            width: 42
            height: 42
            radius: 13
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
        ColumnLayout {
            anchors { left: cover.right; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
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
    component Control: OverlayButton {
        width: 44
        height: 60
        cap: 20
        firstRow: true
        lastRow: true
        symbolColour: ink
    }
    Control { symbol: "skip_previous"; available: root.player?.canGoPrevious ?? false; onClicked: root.player.previous() }
    Control {
        symbol: root.player?.isPlaying ? "pause" : "play_arrow"
        solid: true
        available: root.player?.canTogglePlaying ?? false
        onClicked: root.player.togglePlaying()
    }
    Control { symbol: "skip_next"; lastCol: true; available: root.player?.canGoNext ?? false; onClicked: root.player.next() }
}
