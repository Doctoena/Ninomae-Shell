import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// A slider while setting up the in-game overlay's pin, a row of the card they share: its name, the slider, its figure
Item {
    id: amount
    property string symbol
    property string label
    property alias from: slider.from
    property alias to: slider.to
    property alias level: slider.level
    signal moved(real value)
    Layout.fillWidth: true
    implicitHeight: 40
    MaterialSymbol {
        id: glyph
        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
        text: amount.symbol
        iconSize: 18
        fill: 1
        color: Appearance.colors.colPrimary
    }
    StyledText {
        anchors { left: glyph.right; leftMargin: 9; right: slider.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        elide: Text.ElideRight
        text: amount.label
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: Appearance.colors.colInk
    }
    SlimSlider {
        id: slider
        anchors { right: figure.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: Math.round(parent.width * 0.6)
        focusPolicy: Qt.NoFocus
        ringColor: ColorUtils.mix(Appearance.m3colors.m3background, Appearance.colors.colInk, 0.94)
        onMoved: amount.moved(Math.round(value * 100) / 100)
    }
    StyledText {
        id: figure
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: 44
        horizontalAlignment: Text.AlignRight
        text: `${Math.round(slider.level * 100)}%`
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        color: Appearance.colors.colPrimary
    }
}
