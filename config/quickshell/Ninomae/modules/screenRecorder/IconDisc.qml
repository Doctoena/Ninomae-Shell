import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/** A round icon button on a recording, with its name as a tooltip */
RippleButton {
    id: root
    property string symbol
    property string tip
    property bool on: false // Its menu's open
    implicitWidth: 28
    implicitHeight: 28
    buttonRadius: 14
    padding: 0
    horizontalPadding: 0
    colBackground: on ? Appearance.ink(0.1) : "transparent"
    colBackgroundHover: Appearance.ink(0.12)
    contentItem: MaterialSymbol {
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: root.symbol
        iconSize: 17
        fill: 1
        color: root.hovered ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtextGlass
    }
    StyledToolTip { text: root.tip }
}
