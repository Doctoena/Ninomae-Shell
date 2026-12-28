import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// One of the figures on the in-game overlay's performance panel: what it is (with its line's colour on the graph), the
// figure big, and a few words under it. `warning`: red, at its limit. More when pointed at (tip)
OverlayPiece {
    id: tile
    property string label
    property string figure
    property string unit
    property string under
    property string tip
    property color line: "transparent" // Its line on the graph
    property bool warning: false
    readonly property color quiet: solid ? ink : Appearance.colors.colSubtext
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 86
    firstRow: true
    lit: warning
    tone: warning ? Appearance.colors.colError : Appearance.colors.colPrimary
    pointed: tileHover.hovered && tip !== ""
    HoverHandler { id: tileHover }
    Row {
        x: 13
        y: 9
        spacing: 6
        StyledText {
            text: tile.label
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: tile.quiet
        }
        Rectangle {
            visible: tile.line.a > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 10
            height: 3
            radius: 1.5
            color: tile.line
        }
    }
    StyledText {
        id: figureText
        x: 13
        y: 24
        text: tile.figure
        font.family: Appearance.font.family.expressive
        font.pixelSize: 30
        font.weight: Font.DemiBold
        color: tile.solid ? tile.ink : tile.warning ? tile.tone : Appearance.colors.colInk
    }
    StyledText {
        anchors { left: figureText.right; leftMargin: 2; baseline: figureText.baseline }
        text: tile.unit
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: tile.quiet
    }
    StyledText {
        anchors { left: parent.left; leftMargin: 13; right: parent.right; rightMargin: 6 }
        y: 62
        elide: Text.ElideRight
        text: tile.under
        font.pixelSize: 11
        color: tile.quiet
    }
    StyledToolTip {
        extraVisibleCondition: tileHover.hovered && text !== ""
        text: tile.tip
    }
}
