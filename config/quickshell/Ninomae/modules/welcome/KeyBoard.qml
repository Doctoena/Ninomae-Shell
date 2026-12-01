import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// A keyboard as your layout prints it, with the keys of a shortcut lit. `lit` is their names, as the rows show them
Rectangle {
    id: root
    property var lit: []
    property var rows: [["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
        ["A", "S", "D", "F", "G", "H", "J", "K", "L", ";"], ["Z", "X", "C", "V", "B", "N", "M", ",", ".", "/"]]
    readonly property real unit: Math.min(46, (width - 40) / 12.2)
    readonly property string layout: KeyboardLayout.current
    onLayoutChanged: { reader.running = false; reader.running = true; }
    implicitHeight: unit * 5 + 4 * 6 + 40
    radius: 28
    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.14)
    border { width: 1; color: Appearance.ink(0.12) }
    Process {
        id: reader
        running: true
        command: ["python3", "-I", Quickshell.shellPath("scripts/keyboard/xkb_layouts.py"), "board", KeyboardLayout.layout, KeyboardLayout.variant]
        stdout: StdioCollector {
            onStreamFinished: { try { const b = JSON.parse(text); if (b.length === 4) root.rows = b; } catch (e) {} } // Without xkbcomp: the US ones
        }
    }
    component Key: Rectangle {
        property string name
        property real units: 1
        property bool on: name !== "" && root.lit.includes(name)
        width: root.unit * units
        height: root.unit - 4
        radius: 12
        color: on ? Appearance.colors.colPrimary : Appearance.ink(0.05)
        border { width: 1; color: Appearance.ink(0.1) }
        Behavior on color { ColorAnimation { duration: 160 } }
        StyledText {
            anchors.centerIn: parent
            text: parent.name.length > 6 ? "" : parent.name
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: parent.on ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
        }
    }
    Column {
        anchors.centerIn: parent
        spacing: 6
        Row {
            spacing: 4
            Repeater { model: root.rows[0]; Key { required property string modelData; name: modelData; on: root.lit.includes(modelData) || root.lit.includes("1–0") } }
            Key { name: "Del"; units: 1.8 }
        }
        Row { spacing: 4; Repeater { model: root.rows[1]; Key { required property string modelData; name: modelData } } Key { name: "Enter"; units: 1.8 } }
        Row { x: root.unit * 0.3; spacing: 4; Repeater { model: root.rows[2]; Key { required property string modelData; name: modelData } } }
        Row { spacing: 4; Key { name: "Shift"; units: 1.5 } Repeater { model: root.rows[3]; Key { required property string modelData; name: modelData } } }
        Row { spacing: 4; Key { name: "Ctrl"; units: 1.5 } Key { name: "Super"; units: 1.8 } Key { name: "Alt"; units: 1.3 } Key { name: "Space"; units: 7 } }
    }
}
