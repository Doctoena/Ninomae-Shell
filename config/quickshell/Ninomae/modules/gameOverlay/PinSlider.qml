import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// A slider while setting up the in-game overlay's pin: a piece with its name, and its figure joined to the end
RowLayout {
    id: amount
    property string symbol
    property string label
    property alias from: slider.from
    property alias to: slider.to
    property alias level: slider.level
    property bool firstRow: false
    property bool lastRow: false
    signal moved(real value)
    Layout.fillWidth: true
    spacing: 3
    OverlayPiece {
        Layout.fillWidth: true
        implicitHeight: 42
        firstRow: amount.firstRow
        lastRow: amount.lastRow
        firstCol: true
        MaterialSymbol {
            id: glyph
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            text: amount.symbol
            iconSize: 18
            fill: 1
            color: Appearance.colors.colPrimary
        }
        StyledText {
            anchors { left: glyph.right; leftMargin: 9; verticalCenter: parent.verticalCenter }
            text: amount.label
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colInk
        }
        SlimSlider {
            id: slider
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            width: Math.round(parent.width * 0.64)
            focusPolicy: Qt.NoFocus
            ringColor: ColorUtils.mix(Appearance.m3colors.m3background, Appearance.colors.colInk, 0.94)
            onMoved: amount.moved(Math.round(value * 100) / 100)
        }
    }
    OverlayPiece {
        implicitWidth: 58
        implicitHeight: 42
        firstRow: amount.firstRow
        lastRow: amount.lastRow
        lastCol: true
        StyledText {
            anchors.centerIn: parent
            text: `${Math.round(slider.level * 100)}%`
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colPrimary
        }
    }
}
