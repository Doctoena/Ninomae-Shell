import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// A control centre row's icon, on a circle at the start of the row: a network's signal, a device's kind.
// `accent` for the one in use (the network you're on, a connected device), filled; the others a light accent tint
Rectangle {
    id: root
    property string symbol
    property bool accent: false
    Layout.alignment: Qt.AlignVCenter
    implicitWidth: 34
    implicitHeight: 34
    radius: 17
    color: ColorUtils.transparentize(Appearance.colors.colPrimary, accent ? 0 : 0.86)
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    MaterialSymbol {
        anchors.centerIn: parent
        text: root.symbol
        iconSize: 18
        fill: 1
        color: root.accent ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
    }
}
