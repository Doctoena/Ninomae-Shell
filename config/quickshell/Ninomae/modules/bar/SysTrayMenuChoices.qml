import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

// Two or three choices of a tray icon's menu (radio entries with short names) as one segmented capsule, the one in use
// lit. The menu stays open to see it change
GlassStrip {
    id: root
    property var entries: []
    Repeater {
        model: root.entries
        StripAction {
            required property QsMenuEntry modelData
            required property int index
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            first: index === 0
            last: index === root.entries.length - 1
            lit: modelData.checkState === Qt.Checked
            label: modelData.text
            onClicked: modelData.triggered()
        }
    }
}
