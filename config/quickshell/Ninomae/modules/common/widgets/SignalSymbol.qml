import QtQuick

/** An icon with another one faint behind it: a Wi-Fi signal's lit arcs over all of them (Network.materialSymbol, wifiUnder) */
MaterialSymbol {
    id: root
    property string under: ""
    MaterialSymbol {
        z: -1
        visible: root.under !== ""
        anchors.centerIn: parent
        text: root.under
        iconSize: root.iconSize
        fill: root.fill
        color: root.color
        opacity: 0.3
    }
}
