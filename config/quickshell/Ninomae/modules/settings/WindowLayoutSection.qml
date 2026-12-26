import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * How windows tile and look (Settings → Windows): the layouts as little screens to pick from, drawn with your gaps,
 * border and corners, then the main window's size and those. services/WindowLayout.qml hands them to Hyprland as
 * they change.
 */
ContentSection {
    id: root
    title: Translation.tr("Layout")
    icon: "dashboard"
    readonly property var look: Config.options.windows

    // A layout: your wallpaper with its windows on it, the focused one in the accent. Drawn a little larger than life
    // (k), or a few pixels wouldn't show
    component LayoutTile: RippleButton {
        id: tile
        required property var modelData
        readonly property bool chosen: TilingLayouts.chosen === modelData.value
        readonly property real k: 0.9
        readonly property real gapIn: root.look.gapsIn * k
        readonly property real gapOut: root.look.gapsOut * k
        Layout.fillWidth: true
        implicitHeight: screen.height + 44
        padding: 0
        buttonRadius: Appearance.rounding.inWell
        colBackground: chosen ? Appearance.colors.colLayer3Accent : Appearance.ink(0.04)
        colBackgroundHover: chosen ? Appearance.colors.colLayer3AccentHover : Appearance.ink(0.09)
        onClicked: Config.set("windows.layoutPreset", modelData.value)
        StyledToolTip { text: tile.modelData.about }
        contentItem: Item {
            ClippingRectangle {
                id: screen
                x: 6
                y: 6
                width: parent.width - 12
                height: Math.round(width * 0.5)
                radius: Appearance.rounding.inWell - 4
                color: Appearance.colors.colLayer0
                StyledImage {
                    anchors.fill: parent
                    source: Config.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 400 // Fixed: never bound to a size that changes
                }
                Rectangle { // The bar, for scale
                    id: bar
                    x: tile.gapOut
                    y: Math.max(3, tile.gapOut)
                    width: parent.width - 2 * x
                    height: 8
                    radius: 4
                    color: Appearance.colors.colLayer0
                    opacity: 0.92
                }
                Item {
                    id: area
                    x: tile.gapOut
                    y: bar.y + bar.height + Math.max(3, tile.gapOut)
                    width: parent.width - 2 * x
                    height: parent.height - y - tile.gapOut
                    Repeater {
                        model: TilingLayouts.windows[TilingLayouts.drawn(tile.modelData.value)]
                        Rectangle { // Half a gap on each side another window's at
                            required property var modelData
                            readonly property real gapL: modelData[0] > 0.01 ? tile.gapIn / 2 : 0
                            readonly property real gapT: modelData[1] > 0.01 ? tile.gapIn / 2 : 0
                            readonly property real gapR: modelData[0] + modelData[2] < 0.99 ? tile.gapIn / 2 : 0
                            readonly property real gapB: modelData[1] + modelData[3] < 0.99 ? tile.gapIn / 2 : 0
                            x: modelData[0] * area.width + gapL
                            y: modelData[1] * area.height + gapT
                            width: Math.max(0, modelData[2] * area.width - gapL - gapR)
                            height: Math.max(0, modelData[3] * area.height - gapT - gapB)
                            radius: root.look.rounding * tile.k * 0.7
                            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.08)
                            border { width: root.look.borderSize; color: modelData[4] ? Appearance.colors.colPrimary : Appearance.ink(0.18) }
                            Rectangle { // Dimmed, as the ones you aren't in
                                anchors.fill: parent
                                visible: !parent.modelData[4]
                                radius: parent.radius
                                color: ColorUtils.transparentize("#000000", 1 - root.look.dim / 100)
                            }
                        }
                    }
                }
            }
            StyledText {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 6; rightMargin: 6; bottomMargin: 10 }
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: tile.modelData.value !== "auto" ? tile.modelData.displayName // Auto: what it picks here
                    : `${tile.modelData.displayName} (${TilingLayouts.ultrawide ? Translation.tr("Centred") : Translation.tr("Normal")})`
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: tile.chosen ? Font.DemiBold : Font.Normal
                color: tile.chosen ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            }
            Rectangle { // The chosen one: rimmed
                anchors.fill: parent
                visible: tile.chosen
                radius: Appearance.rounding.inWell
                color: "transparent"
                border { width: 1.5; color: Appearance.colors.colPrimary }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        Layout.margins: 6
        columns: width >= 620 ? 5 : 3
        columnSpacing: 4
        rowSpacing: 4
        uniformCellWidths: true
        Repeater {
            model: TilingLayouts.choices
            LayoutTile {}
        }
    }
    ConfigChoiceRow { // Only for the layouts that have one
        visible: ["centred", "sideBySide"].includes(TilingLayouts.drawn(TilingLayouts.chosen))
        text: Translation.tr("Main window")
        description: Translation.tr("How much of the screen it takes")
        option: "windows.mainWindow"
        options: [40, 50, 60, 70].map(n => ({ displayName: Translation.tr("%1 %").arg(n), value: n }))
    }
    ConfigChoiceRow {
        visible: TilingLayouts.drawn(TilingLayouts.chosen) === "columns"
        text: Translation.tr("Column width")
        description: Translation.tr("How much of the screen each one takes")
        option: "windows.columnWidth"
        options: [
            { displayName: Translation.tr("A quarter"), value: 25 },
            { displayName: Translation.tr("A third"), value: 33 },
            { displayName: Translation.tr("Half"), value: 50 }
        ]
    }
    GridLayout { // Two to a line, or one
        Layout.fillWidth: true
        columns: width >= 900 ? 2 : 1
        columnSpacing: 12
        rowSpacing: 0
        uniformCellWidths: true
        ConfigSpinBox {
            text: Translation.tr("Gaps between windows")
            option: "windows.gapsIn"
            suffix: "px"
            from: 0
            to: 30
        }
        ConfigSpinBox {
            text: Translation.tr("Gap at the screen edge")
            option: "windows.gapsOut"
            suffix: "px"
            from: 0
            to: 40
        }
        ConfigSpinBox {
            text: Translation.tr("Border")
            option: "windows.borderSize"
            suffix: "px"
            from: 0
            to: 6
        }
        ConfigSpinBox {
            text: Translation.tr("Corners")
            option: "windows.rounding"
            suffix: "px"
            from: 0
            to: 24
        }
        ConfigSpinBox {
            text: Translation.tr("Dim the other windows")
            option: "windows.dim"
            suffix: "%"
            from: 0
            to: 40
            stepSize: 0.5
        }
        ConfigSwitch { // One of the shipped window rules (services/WindowRules.qml), the other way round
            readonly property bool on: !WindowRules.shippedOn("tiled-no-shadow")
            text: Translation.tr("Shadow round tiled windows")
            description: Translation.tr("Off, only floating windows have one")
            checked: on
            onOnChanged: checked = on // Changed elsewhere: a click ended the binding
            onCheckedChanged: if (checked !== on) WindowRules.setShippedOn(["tiled-no-shadow"], !checked)
        }
    }
}
