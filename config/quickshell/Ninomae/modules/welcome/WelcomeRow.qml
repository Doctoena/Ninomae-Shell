import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// A row in the welcome window's panel: a piece, the rows of a step one stack 2 px apart (round only at its ends), its
// icon in a disc, its name and a line about it, and what it sets on the right. `option` makes it a switch: while it's
// on, the row is tinted and its disc solid with a glow. `keys` a shortcut, as joined keycaps
Rectangle {
    id: root
    readonly property bool settingsRow: true // One stack with the rows beside it
    readonly property bool on: option !== "" && !!Config.get(option)
    property string symbol: ""
    property string text: ""
    property string detail: ""
    property string option: ""
    property var keys: []
    readonly property alias hovered: hover.hovered
    default property alias trailing: slot.data
    Layout.fillWidth: true
    implicitHeight: Math.max(keys.length > 0 ? 44 : 56, words.implicitHeight + 18)
    GroupCorners { id: corners; item: root; outer: 16 }
    topLeftRadius: corners.top; topRightRadius: corners.top
    bottomLeftRadius: corners.bottom; bottomRightRadius: corners.bottom
    color: on ? ColorUtils.transparentize(Appearance.colors.colPrimary, hovered ? 0.74 : 0.8) : Appearance.ink(hovered ? 0.08 : 0.045)
    function toggle() { Config.set(root.option, !Config.get(root.option)); }
    HoverHandler { id: hover }
    MouseArea { // Under the switch, so a click on that counts once
        anchors.fill: parent
        enabled: root.option !== ""
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.toggle()
    }
    RowLayout {
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        spacing: 12
        Item { // Its icon in a disc
            visible: root.symbol !== ""
            implicitWidth: root.keys.length > 0 ? 30 : 34
            implicitHeight: implicitWidth
            Rectangle { // The glow while it's on
                anchors.centerIn: parent
                visible: root.on
                width: parent.width + 6; height: width; radius: width / 2
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: root.on ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.symbol
                    iconSize: Math.round(parent.width * 0.275) * 2
                    fill: root.on ? 1 : 0
                    color: root.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
            }
        }
        ColumnLayout {
            id: words
            Layout.fillWidth: true
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                text: root.text
                elide: Text.ElideRight
                font.weight: root.on ? Font.DemiBold : Font.Medium
                font.pixelSize: Appearance.font.pixelSize.small
                color: root.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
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
        Row { // The keys: joined keycaps
            visible: root.keys.length > 0
            spacing: 2
            Repeater {
                model: root.keys
                Rectangle {
                    required property string modelData
                    required property int index
                    readonly property real end: height / 2
                    width: Math.max(height, keyText.implicitWidth + 16); height: 26
                    topLeftRadius: index === 0 ? end : 4; bottomLeftRadius: topLeftRadius
                    topRightRadius: index === root.keys.length - 1 ? end : 4; bottomRightRadius: topRightRadius
                    color: Appearance.ink(0.07)
                    StyledText {
                        id: keyText
                        anchors.centerIn: parent
                        text: parent.modelData
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer1
                    }
                }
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
