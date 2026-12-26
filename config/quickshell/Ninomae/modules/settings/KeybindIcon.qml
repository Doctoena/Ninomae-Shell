import QtQuick
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.widgets

/** A shortcut's icon (Settings → Keybinds): a symbol, or the app's own for one of yours that opens an app. */
Item {
    id: root
    property string symbol
    property string picture: ""
    property real size: 20
    implicitWidth: size
    implicitHeight: size
    MaterialSymbol {
        visible: root.picture === ""
        anchors.centerIn: parent
        text: root.symbol
        iconSize: root.size
        color: Appearance.colors.colPrimary
    }
    IconImage {
        visible: root.picture !== ""
        anchors.fill: parent
        source: root.picture
    }
}
