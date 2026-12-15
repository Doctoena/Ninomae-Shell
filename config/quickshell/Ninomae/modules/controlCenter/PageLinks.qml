import qs
import qs.modules.common
import QtQuick
import QtQuick.Layouts

// A page's links at its foot, as Sound's: plain text links, each opening something (a settings page, an app) and
// closing the control centre. links: [{ symbol, label, run: () => … }]: filter out any it shouldn't show
RowLayout {
    id: root
    property var links: []
    Layout.leftMargin: 6
    spacing: 4
    Repeater {
        model: root.links
        LinkButton {
            required property var modelData
            symbol: modelData.symbol
            label: modelData.label
            onClicked: {
                modelData.run();
                GlobalStates.controlCenterOpen = false;
            }
        }
    }
}
