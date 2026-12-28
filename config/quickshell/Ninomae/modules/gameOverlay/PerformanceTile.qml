import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// The CPU or the GPU on the in-game overlay's performance panel, in one line: what it is, how busy, and its heat. Red when
// it's at its limit (warning). More when pointed at (tip)
OverlayPiece {
    id: tile
    property string label
    property string figure
    property real heat: 0 // °C, 0 when it isn't known
    property string tip
    property bool warning: false
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 44
    lastRow: true
    lit: warning
    tone: warning ? Appearance.colors.colError : Appearance.colors.colPrimary
    pointed: tileHover.hovered && tip !== ""
    HoverHandler { id: tileHover }
    Row {
        anchors.centerIn: parent
        spacing: 8
        StyledText {
            anchors.baseline: figureText.baseline
            text: tile.label
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
        StyledText {
            id: figureText
            text: tile.figure
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            color: Appearance.colors.colInk
        }
        StyledText {
            anchors.baseline: figureText.baseline
            visible: tile.heat > 0
            text: Math.round(tile.heat) + "°"
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.features: { "tnum": 1 }
            color: tile.warning ? tile.tone : Appearance.colors.colSubtext
        }
    }
    StyledToolTip {
        extraVisibleCondition: tileHover.hovered && text !== ""
        text: tile.tip
    }
}
