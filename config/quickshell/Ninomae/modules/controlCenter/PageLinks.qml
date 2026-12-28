import qs
import qs.modules.common
import QtQuick
import QtQuick.Layouts

// A page's links at its foot, as Sound's: plain text links, each opening something (a settings page, an app) and
// closing the control centre, unless it's `stay` (a card over the page). links: [{ symbol, label, stay, run: () => … }]:
// filter out any it shouldn't show
RowLayout {
    id: root
    property var links: []
    Layout.leftMargin: 6
    spacing: 2
    Repeater {
        model: root.links
        LinkButton {
            required property var modelData
            required property int index
            // By the list: made in the background, they aren't in order in the row yet, and the last one kept a square end
            joinLeft: index > 0
            joinRight: index < root.links.length - 1
            symbol: modelData.symbol
            label: modelData.label
            onClicked: {
                modelData.run();
                if (!modelData.stay) GlobalStates.controlCenterOpen = false;
            }
        }
    }
}
