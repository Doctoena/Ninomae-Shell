import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * The tiling layouts as little screens to pick from (Settings → Appearance): each one's windows
 * drawn as it tiles them, the focused one in accent, and a line on what the chosen one does under them.
 */
SettingsCard {
        GridLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            columns: Math.max(2, Math.min(5, Math.floor((width + columnSpacing) / (170 + columnSpacing))))
            columnSpacing: 16
            rowSpacing: 14
            uniformCellWidths: true
            Repeater {
                model: TilingLayouts.choices
                delegate: PreviewTile {
                    id: tile
                    required property var modelData
                    readonly property string drawn: TilingLayouts.drawn(modelData.value)
                    readonly property real gap: Math.max(3, Math.round(width * 0.022))
                    readonly property real barHeight: Math.max(8, Math.round(width * 0.045))
                    name: modelData.displayName
                    chosen: TilingLayouts.chosen === modelData.value
                    badge: modelData.value === "auto" ? (TilingLayouts.ultrawide ? Translation.tr("Centred") : Translation.tr("Normal")) : ""
                    onClicked: Config.set("windows.layoutPreset", modelData.value)
                    Rectangle { // A thin bar, for scale
                        x: tile.gap; y: tile.gap
                        width: parent.width - tile.gap * 2
                        height: tile.barHeight
                        radius: height / 2
                        color: Appearance.colors.colLayer0
                    }
                    Repeater {
                        model: TilingLayouts.windows[tile.drawn]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property real areaY: tile.gap * 2 + tile.barHeight
                            readonly property real areaWidth: parent.width - tile.gap
                            readonly property real areaHeight: parent.height - areaY - tile.gap / 2
                            x: tile.gap / 2 + modelData[0] * areaWidth + tile.gap / 2
                            y: areaY + modelData[1] * areaHeight
                            width: modelData[2] * areaWidth - tile.gap
                            height: modelData[3] * areaHeight - tile.gap / 2
                            radius: Math.max(2, tile.gap)
                            color: Appearance.colors.colLayer0
                            opacity: 0.92
                            border.width: modelData[4] ? 2 : 1
                            border.color: modelData[4] ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant
                        }
                    }
                }
            }
        }
        StyledText { // What the chosen one does
            Layout.fillWidth: true
            Layout.leftMargin: 2
            wrapMode: Text.Wrap
            text: TilingLayouts.about(TilingLayouts.chosen)
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
}
