import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// A row in the welcome window's panel: a glass capsule, its icon on a soft round, its name and a line about it, and
// what it sets on the right. `option` makes it a switch, `keys` a shortcut
Rectangle {
    id: root
    property string symbol: ""
    property string text: ""
    property string detail: ""
    property string option: ""
    property var keys: []
    readonly property alias hovered: hover.hovered
    default property alias trailing: slot.data
    Layout.fillWidth: true
    implicitHeight: Math.max(keys.length > 0 ? 44 : 56, words.implicitHeight + 18)
    radius: Math.min(28, height / 2)
    color: Appearance.ink(hovered ? 0.07 : 0.035)
    border { width: 1; color: Appearance.ink(0.08) }
    function toggle() { Config.set(root.option, !Config.get(root.option)); }
    HoverHandler { id: hover }
    MouseArea { // Under the switch, so a click on that counts once
        anchors.fill: parent
        enabled: root.option !== ""
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.toggle()
    }
    RowLayout {
        anchors { fill: parent; leftMargin: 8; rightMargin: 14 }
        spacing: 12
        Rectangle {
            visible: root.symbol !== ""
            implicitWidth: root.keys.length > 0 ? 32 : 40
            implicitHeight: implicitWidth
            radius: width / 2
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
            MaterialSymbol { anchors.centerIn: parent; text: root.symbol; iconSize: 20; color: Appearance.colors.colPrimary }
        }
        ColumnLayout {
            id: words
            Layout.fillWidth: true
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                text: root.text
                elide: Text.ElideRight
                font.weight: Font.Medium
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                visible: root.detail !== ""
                text: root.detail
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
        Row {
            visible: root.keys.length > 0
            spacing: 4
            Repeater {
                model: root.keys
                RoundKey { required property string modelData; key: modelData; implicitHeight: 24 }
            }
        }
        RowLayout { id: slot; spacing: 8; visible: children.length > 0 }
        StyledSwitch {
            visible: root.option !== ""
            sizeScale: 0.55
            checked: root.option !== "" && !!Config.get(root.option)
            onClicked: root.toggle()
        }
    }
}
