import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * How windows look (Settings → Windows): the gaps between windows and at the screen edge, the border and the corners,
 * with a small picture of two tiled windows on your wallpaper that follows them. services/WindowLayout.qml hands
 * the values to Hyprland as they change.
 */
ContentSection {
    id: root
    title: Translation.tr("Look")
    icon: "rounded_corner"
    spacing: 10
    readonly property var look: Config.options.windows

    Item { // The picture: drawn a little larger than life (k), or a few pixels wouldn't show
        id: picture
        Layout.fillWidth: true
        implicitHeight: 140
        readonly property real k: 1.4
        readonly property real gapIn: root.look.gapsIn * k
        readonly property real gapOut: root.look.gapsOut * k
        readonly property real border: root.look.borderSize
        readonly property real corner: root.look.rounding * k * 0.7
        Rectangle {
            id: screen
            anchors.centerIn: parent
            width: 300
            height: 128
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer0
            clip: true
            StyledImage {
                anchors.fill: parent
                source: Config.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 600 // Fixed: never bound to a size that changes
            }
            Item {
                anchors { fill: parent; margins: picture.gapOut }
                Rectangle { // The focused window, its border in the accent
                    id: mainWindow
                    width: Math.round((parent.width - picture.gapIn) * 0.58)
                    height: parent.height
                    radius: picture.corner
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.08)
                    border { width: picture.border; color: Appearance.colors.colPrimary }
                }
                Column {
                    x: mainWindow.width + picture.gapIn
                    spacing: picture.gapIn
                    Repeater {
                        model: 2
                        delegate: Rectangle {
                            width: parent.parent.width - mainWindow.width - picture.gapIn
                            height: (parent.parent.height - picture.gapIn) / 2
                            radius: picture.corner
                            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.08)
                            border { width: picture.border; color: Appearance.ink(0.18) }
                        }
                    }
                }
            }
        }
    }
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
}
