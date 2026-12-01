import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings

// The tiling layouts as small screens, three across
GridLayout {
    columns: 3
    columnSpacing: 10
    rowSpacing: 10
    uniformCellWidths: true
    Repeater {
        model: TilingLayouts.choices
        MouseArea {
            id: tile
            required property var modelData
            readonly property bool chosen: TilingLayouts.chosen === modelData.value
            Layout.fillWidth: true
            implicitHeight: 92
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Config.set("windows.layoutPreset", modelData.value)
            Rectangle {
                id: screen
                width: parent.width; height: 68; radius: 16
                clip: true
                color: Appearance.recess(0.3)
                border { width: tile.chosen ? 2 : 1; color: tile.chosen ? Appearance.colors.colPrimary : Appearance.ink(tile.containsMouse ? 0.25 : 0.1) }
                Repeater {
                    model: TilingLayouts.windows[TilingLayouts.drawn(tile.modelData.value)]
                    Rectangle {
                        required property var modelData
                        x: 9 + modelData[0] * (screen.width - 18) + 1
                        y: 9 + modelData[1] * (screen.height - 18) + 1
                        width: modelData[2] * (screen.width - 18) - 3
                        height: modelData[3] * (screen.height - 18) - 3
                        visible: modelData[0] < 1 // Columns' fourth is off the edge
                        radius: 6
                        color: modelData[4] ? ColorUtils.transparentize(Appearance.colors.colPrimary, tile.chosen ? 0.25 : 0.6) : Appearance.ink(0.14)
                    }
                }
            }
            StyledText {
                anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                text: tile.modelData.displayName
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: tile.chosen ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
        }
    }
}
