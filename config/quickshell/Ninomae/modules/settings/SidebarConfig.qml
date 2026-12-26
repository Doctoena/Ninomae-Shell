import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
ContentPage {
    id: page
    readonly property var toggles: Config.options.sidebar.quickToggles
    readonly property var sliders: Config.options.sidebar.quickSliders

    component Well: Rectangle { // A GlassWell, small (the style tiles' sidebar)
        property real pad: 4
        radius: Math.max(3, pad * 1.3)
        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
        border { width: 1; color: Appearance.ink(0.1) }
    }
    component PowerDot: Rectangle {
        property real size: 0
        implicitWidth: size; implicitHeight: size; radius: size / 2
        color: ColorUtils.transparentize(Appearance.colors.colError, 0.5)
    }
    component CardLines: Column { // A title and a fainter line under it
        id: lines
        property real dot: 8
        spacing: dot * 0.3
        Rectangle { width: lines.width * 0.55; height: Math.max(2, lines.dot * 0.35); radius: height / 2; color: Appearance.ink(0.25) }
        Rectangle { width: lines.width * 0.85; height: Math.max(2, lines.dot * 0.3); radius: height / 2; color: Appearance.ink(0.12) }
    }
    // A quick toggle style to pick: a little screen with the sidebar open on the right, drawn as it is now (the
    // resource monitor with power at its end, the controls' well, the notifications' well), its toggles that way. Android's are
    // your own tiles. Everything is sized from the panel, so it always fits (it's clipped too)
    component StyleTile: PreviewTile {
        id: tile
        required property string styleName // sidebar.quickToggles.style
        chosen: page.toggles.style === styleName
        onClicked: Config.set("sidebar.quickToggles.style", styleName)
        readonly property real gap: Math.max(3, Math.round(width * 0.02))
        Rectangle { // The sidebar
            id: panel
            // A lot switched on: drawn smaller, so the notifications keep some room
            readonly property bool crowded: [page.sliders.showVolume, page.sliders.showBrightness, page.sliders.showMic].filter(on => on).length
                + (Config.options.sidebar.showMedia ? 2 : 0) > 3
            readonly property real pad: Math.round(tile.gap * (crowded ? 1 : 1.3))
            readonly property real dot: Math.max(3, Math.round(width / (crowded ? 18 : 14))) // A round button's size
            x: parent.width * 0.54
            y: tile.gap
            width: parent.width - x - tile.gap
            height: parent.height - tile.gap * 2
            radius: Math.max(4, tile.gap * 2)
            color: Appearance.colors.colLayer0
            opacity: 0.96
            clip: true
            ColumnLayout {
                anchors { fill: parent; margins: panel.pad }
                spacing: panel.pad * 0.6
                PowerDot { // Without the resource monitor: on its own, on the right
                    visible: !Config.options.sidebar.resourceMonitor.enable
                    Layout.alignment: Qt.AlignRight
                    size: panel.dot * 1.2
                }
                Item { // The resource monitor's well: RAM, CPU and GPU, each a capsule with its level along its foot, then power
                    visible: Config.options.sidebar.resourceMonitor.enable
                    Layout.fillWidth: true
                    implicitHeight: panel.dot * 2.2
                    Well { anchors.fill: parent; pad: panel.pad }
                    RowLayout {
                        anchors { fill: parent; margins: panel.pad * 0.6 }
                        spacing: panel.pad * 0.5
                        Repeater {
                            model: [0.55, 0.3, 0.7]
                            Rectangle {
                                required property real modelData
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: height / 2
                                color: Appearance.ink(0.04)
                                border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) }
                                Rectangle { // Its icon
                                    anchors { left: parent.left; leftMargin: parent.height * 0.3; verticalCenter: parent.verticalCenter; verticalCenterOffset: -parent.height * 0.08 }
                                    width: parent.height * 0.32; height: width; radius: width / 2
                                    color: Appearance.ink(0.3)
                                }
                                Rectangle { // Its level, along its foot
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: parent.height / 2; rightMargin: parent.height / 2; bottomMargin: parent.height * 0.14 }
                                    height: Math.max(1.5, parent.height * 0.07)
                                    radius: height / 2
                                    color: Appearance.ink(0.1)
                                    Rectangle { width: parent.width * parent.parent.modelData; height: parent.height; radius: height / 2; color: Appearance.colors.colPrimary }
                                }
                            }
                        }
                        PowerDot { size: panel.dot * 1.2 }
                    }
                }
                Item { // The controls' well: the toggles, what's playing, the sliders
                    Layout.fillWidth: true
                    implicitHeight: controls.implicitHeight + panel.pad * 1.6
                    Well { anchors.fill: parent; pad: panel.pad }
                    ColumnLayout {
                        id: controls
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: panel.pad * 0.8 }
                        spacing: panel.pad * 0.7
                        Rectangle { // Classic: a row of round buttons in one capsule
                            visible: tile.styleName === "classic"
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: classicRow.width + panel.dot * 0.6
                            implicitHeight: panel.dot * 1.6
                            radius: height / 2
                            color: Appearance.ink(0.06)
                            Row {
                                id: classicRow
                                anchors.centerIn: parent
                                spacing: panel.dot * 0.35
                                Repeater {
                                    model: 6
                                    Rectangle {
                                        required property int index
                                        width: panel.dot; height: width; radius: width / 2
                                        color: index < 2 ? Appearance.colors.colPrimary : Appearance.ink(0.14)
                                    }
                                }
                            }
                        }
                        Column { // Android: your tiles as the sidebar lays them out: the wide ones two to a row, then the
                            // small round ones (and the one that shows the rest) in a row of their own
                            id: androidGrid
                            visible: tile.styleName === "android"
                            Layout.fillWidth: true
                            readonly property var tiles: page.toggles.android.toggles.filter(t => !!t)
                            readonly property var wide: tiles.filter(t => (t.size ?? 1) > 1)
                            readonly property int smallCount: tiles.length - wide.length + 1 // And the "more" one
                            readonly property int smallPerRow: 6 // About the sidebar's (a tile per 60 px)
                            readonly property int rows: Math.ceil(wide.length / 2) + Math.ceil(smallCount / smallPerRow)
                            readonly property real gap: Math.max(2, tile.gap * 0.6)
                            // Low enough that the notifications keep some room
                            readonly property real rowHeight: Math.max(4, Math.min(panel.dot * 1.4, (panel.height * (panel.crowded ? 0.21 : 0.26) - gap * (rows - 1)) / Math.max(1, rows)))
                            spacing: gap
                            Repeater { // The wide ones, in pairs
                                model: Math.ceil(androidGrid.wide.length / 2)
                                Row {
                                    required property int index
                                    spacing: androidGrid.gap
                                    Repeater {
                                        model: Math.min(2, androidGrid.wide.length - index * 2)
                                        Rectangle {
                                            required property int index
                                            readonly property bool on: parent.index === 0 // The first row lit, as if on
                                            width: (androidGrid.width - androidGrid.gap) / 2
                                            height: androidGrid.rowHeight
                                            radius: height / 2
                                            color: on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55) : Appearance.ink(0.08)
                                            Rectangle { // The icon
                                                anchors { left: parent.left; leftMargin: parent.height * 0.25; verticalCenter: parent.verticalCenter }
                                                width: parent.height * 0.5; height: width; radius: width / 2
                                                color: parent.on ? Appearance.colors.colPrimary : Appearance.ink(0.2)
                                            }
                                        }
                                    }
                                }
                            }
                            Repeater { // The small ones, round, in rows of their own
                                model: Math.ceil(androidGrid.smallCount / androidGrid.smallPerRow)
                                Row {
                                    required property int index
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: androidGrid.gap
                                    Repeater {
                                        model: Math.min(androidGrid.smallPerRow, androidGrid.smallCount - index * androidGrid.smallPerRow)
                                        Rectangle {
                                            width: Math.min(androidGrid.rowHeight, (androidGrid.width - androidGrid.gap * (androidGrid.smallPerRow - 1)) / androidGrid.smallPerRow)
                                            height: width
                                            radius: width / 2
                                            color: Appearance.ink(0.08)
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: parent.width * 0.45; height: width; radius: width / 2
                                                color: Appearance.ink(0.2)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        RowLayout { // What's playing: its cover, title and artist
                            visible: Config.options.sidebar.showMedia
                            Layout.fillWidth: true
                            spacing: panel.dot * 0.5
                            Rectangle {
                                implicitWidth: panel.dot * 1.7; implicitHeight: implicitWidth
                                radius: Math.max(2, panel.pad * 0.6)
                                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4)
                            }
                            CardLines { Layout.fillWidth: true; dot: panel.dot }
                        }
                        Repeater { // The sliders that are on: an icon and a slim track with its knob
                            model: [
                                { on: page.sliders.showVolume, level: 0.8 },
                                { on: page.sliders.showBrightness, level: 0.65 },
                                { on: page.sliders.showMic, level: 0.5 }
                            ].filter(s => s.on)
                            RowLayout {
                                id: sliderRow
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: panel.dot * 0.5
                                Rectangle { implicitWidth: panel.dot * 0.9; implicitHeight: implicitWidth; radius: implicitWidth / 2; color: Appearance.ink(0.2) }
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.rightMargin: panel.dot * 0.3
                                    implicitHeight: Math.max(2, panel.dot * 0.3)
                                    radius: height / 2
                                    color: Appearance.ink(0.12)
                                    Rectangle { width: parent.width * sliderRow.modelData.level; height: parent.height; radius: height / 2; color: Appearance.colors.colPrimary }
                                    Rectangle {
                                        x: parent.width * sliderRow.modelData.level - width / 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: panel.dot * 0.7; height: width; radius: width / 2
                                        color: Appearance.colors.colPrimary
                                    }
                                }
                            }
                        }
                    }
                }
                Item { // The notifications' well: the rest of the height, a couple of cards in it
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    Well { anchors.fill: parent; pad: panel.pad }
                    Column {
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: panel.pad * 0.7 }
                        spacing: panel.pad * 0.6
                        Repeater {
                            model: 2
                            Rectangle {
                                width: parent.width
                                height: panel.dot * 2.4
                                radius: Math.max(3, panel.pad)
                                color: Appearance.ink(0.07)
                                Rectangle { // The app's picture
                                    anchors { left: parent.left; leftMargin: panel.dot * 0.5; verticalCenter: parent.verticalCenter }
                                    width: panel.dot * 1.2; height: width; radius: width / 2
                                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5)
                                }
                                CardLines {
                                    dot: panel.dot
                                    anchors { left: parent.left; leftMargin: panel.dot * 2.2; right: parent.right; rightMargin: panel.dot; verticalCenter: parent.verticalCenter }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ContentSection {
        title: Translation.tr("Quick toggles")
        icon: "toggle_on"
        SettingsCard {
            Item { // The two side by side in the middle, each the size of a bar shape tile (a third of the row, up to 360 px)
                id: styleRow
                Layout.fillWidth: true
                readonly property real spacing: 20
                readonly property real tileWidth: Math.min(360, (width - spacing * 2) / 3)
                implicitHeight: styleTiles.implicitHeight
                RowLayout {
                    id: styleTiles
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: styleRow.spacing
                    StyleTile { styleName: "classic"; name: Translation.tr("Classic"); Layout.fillWidth: false; Layout.preferredWidth: styleRow.tileWidth }
                    StyleTile { styleName: "android"; name: Translation.tr("Android"); Layout.fillWidth: false; Layout.preferredWidth: styleRow.tileWidth }
                }
            }
        }
        SettingRow {
            visible: Config.options.sidebar.quickToggles.style === "android"
            text: Translation.tr("Your toggles")
            description: Translation.tr("Which ones, their order and size")
            RippleButtonWithIcon {
                materialIcon: "edit"
                mainText: Translation.tr("Edit")
                onClicked: Quickshell.execDetached(["qs", "-c", "Ninomae", "ipc", "call", "sidebarRight", "edit"])
            }
        }
    }
    ContentSection {
        title: Translation.tr("In the sidebar")
        icon: "view_agenda"
        ConfigSwitch {
            text: Translation.tr("Resource monitor")
            description: Translation.tr("Memory, processor and graphics, at the top")
            option: "sidebar.resourceMonitor.enable"
        }
        ConfigSpinBox {
            text: Translation.tr("Update every")
            description: Translation.tr("The resource monitor's figures")
            visible: Config.options.sidebar.resourceMonitor.enable
            option: "resources.updateInterval"
            factor: 0.001 // Stored in milliseconds
            suffix: Translation.tr("/ s")
            from: 1
            to: 10
            stepSize: 1 // Whole seconds: a half step showed every figure with a decimal ("3.0")
        }
        ConfigSwitch {
            text: Translation.tr("Media player")
            description: Translation.tr("What's playing, with its cover")
            option: "sidebar.showMedia"
        }
    }
    ContentSection {
        title: Translation.tr("Sliders")
        icon: "tune"
        ConfigSwitch {
            text: Translation.tr("Volume")
            description: Translation.tr("The speakers or headphones in use")
            option: "sidebar.quickSliders.showVolume"
        }
        ConfigSwitch {
            text: Translation.tr("Brightness")
            description: Translation.tr("The screen's backlight")
            option: "sidebar.quickSliders.showBrightness"
        }
        ConfigSwitch {
            text: Translation.tr("Microphone")
            description: Translation.tr("The mic in use")
            option: "sidebar.quickSliders.showMic"
        }
    }
    ContentSection {
        title: Translation.tr("Pop-ups")
        icon: "notifications"
        ConfigSpinBox {
            text: Translation.tr("Notifications stay for")
            description: Translation.tr("Then they wait in the sidebar")
            option: "notifications.timeout"
            factor: 0.001 // Stored in milliseconds
            suffix: Translation.tr("/ s")
            from: 1
            to: 30
            stepSize: 1 // Whole seconds: a half step showed every figure with a decimal ("3.0")
        }
        ConfigSwitch {
            text: Translation.tr("Urgent ones always show")
            description: Translation.tr("Even in do not disturb, like a nearly empty battery")
            option: "notifications.urgentAlways"
        }
        ConfigSpinBox {
            text: Translation.tr("Volume and brightness stay for")
            description: Translation.tr("After the last change")
            option: "osd.timeout"
            factor: 0.001 // Stored in milliseconds
            suffix: Translation.tr("/ s")
            from: 1
            to: 5
            stepSize: 1 // Whole seconds: a half step showed every figure with a decimal ("3.0")
        }
    }
}
