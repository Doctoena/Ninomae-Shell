import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A group of the Filter panel: its name in the accent, then its choices as tiles (F2): an icon disc over the
// name, the chosen one lit with a solid disc. options: [{ value, icon, label }]
Column {
    id: fg
    property string title
    property var options: []
    property string current
    signal picked(string value)
    spacing: 8
    StyledText {
        text: fg.title
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: Appearance.colors.colPrimary
    }
    Row {
        spacing: 6
        Repeater {
            model: fg.options
            RippleButton {
                id: tile
                required property var modelData
                readonly property bool on: modelData.value === fg.current
                implicitWidth: 84
                implicitHeight: 76
                padding: 0
                buttonRadius: 18
                colBackground: on ? "transparent" : Appearance.ink(0.04)
                colBackgroundHover: on ? "transparent" : Appearance.ink(0.09)
                colRipple: Appearance.colors.colLayer3Active
                onClicked: fg.picked(modelData.value)
                contentItem: Item {
                    Rectangle {
                        anchors.fill: parent
                        visible: !tile.on
                        radius: 18
                        color: "transparent"
                        border { width: 1; color: Appearance.ink(0.09) }
                    }
                    LitCapsule {
                        anchors.fill: parent
                        visible: tile.on
                        radius: 18
                        strength: tile.hovered ? 2 : 1.8
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 10
                        width: 34; height: 34
                        radius: 17
                        color: tile.on ? Appearance.colors.colPrimary : Appearance.ink(0.07)
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: tile.modelData.icon
                            iconSize: 18
                            fill: tile.on ? 1 : 0
                            color: tile.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                        }
                    }
                    StyledText {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 9 }
                        width: Math.min(implicitWidth, parent.width - 8)
                        elide: Text.ElideRight
                        text: tile.modelData.label
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: tile.on ? Font.Medium : Font.Normal
                        color: Appearance.colors.colInk
                    }
                }
            }
        }
    }
}
