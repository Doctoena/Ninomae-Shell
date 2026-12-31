import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// A control centre row's icon, in a disc at the start of the row: a network's signal, a device's kind.
// `accent` for the one in use (the network you're on, a connected device): solid with a glow; the others grey
Rectangle {
    id: root
    property string symbol
    property string under: "" // Faint behind it (SignalSymbol)
    property bool accent: false
    Layout.alignment: Qt.AlignVCenter
    implicitWidth: 34
    implicitHeight: 34
    radius: 17
    color: accent ? Appearance.colors.colPrimary : Appearance.ink(0.08)
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    Rectangle { // The glow
        z: -1
        visible: root.accent
        anchors.centerIn: parent
        width: parent.width + 6; height: width; radius: width / 2
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
    }
    SignalSymbol {
        anchors.centerIn: parent
        text: root.symbol
        under: root.under
        iconSize: 18
        fill: root.accent ? 1 : 0
        color: root.accent ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
    }
}
