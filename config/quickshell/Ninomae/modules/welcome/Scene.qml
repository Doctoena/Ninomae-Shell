import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings

// The welcome window's picture: a small desktop on your wallpaper showing what each step sets, live
ClippingRectangle {
    id: root
    property int step: 0
    property var monitors: []
    property var litKeys: []
    readonly property bool floating: Config.options.bar.cornerStyle === 1
    readonly property bool bottomBar: Config.options.bar.bottom
    readonly property string picture: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.wallpaperPath) ? Config.thumbnailPath : Config.wallpaperPath
    readonly property color pane: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.14)
    radius: 22
    color: Appearance.colors.colLayer1
    component Pane: Rectangle {
        radius: 26
        color: root.pane
        border { width: 1; color: Appearance.ink(0.12) }
    }
    component Fade: Item { // Only one step's things show; they fade into each other
        property int at: 0
        anchors.fill: parent
        opacity: root.step === at ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }
    component MiniWindow: Rectangle {
        id: win
        property bool focused: false
        property string name: ""
        property string symbol: "terminal"
        radius: 14
        color: root.pane
        clip: true
        border { width: focused ? 2 : 1; color: focused ? Appearance.colors.colPrimary : Appearance.ink(0.14) }
        Row {
            x: 14; y: 12; spacing: 6
            MaterialSymbol { text: win.symbol; iconSize: 16; color: Appearance.colors.colPrimary }
            StyledText { text: win.name; font.pixelSize: 12; color: Appearance.colors.colSubtext }
        }
        Column {
            x: 14; y: 44; spacing: 10
            Repeater {
                model: Math.max(0, Math.min(16, Math.floor((win.height - 60) / 18)))
                Rectangle {
                    required property int index
                    width: Math.max(0, Math.min(win.width - 28, [120, 180, 90, 150, 60, 170][index % 6]))
                    height: 7; radius: 4
                    color: index % 4 === 0 ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6) : Appearance.ink(0.12)
                }
            }
        }
    }
    StyledImage {
        anchors.fill: parent
        source: root.picture ? `file://${root.picture}` : ""
        sourceSize.width: 1600
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Rectangle { // Dimmed behind the steps whose card is the point
        anchors.fill: parent
        color: Appearance.colors.colArtShade
        opacity: root.step >= 4 && root.step !== 5 ? 0.4 : root.step === 0 ? 0 : 0.12
        Behavior on opacity { NumberAnimation { duration: 220 } }
    }
    Rectangle { // The bar, in its shape and place
        id: bar
        property real inset: root.floating ? 12 : 0
        visible: root.step > 0 && root.step !== 5
        x: inset
        y: root.bottomBar ? root.height - height - inset : inset
        width: root.width - inset * 2
        height: 34
        radius: root.floating ? height / 2 : 0
        color: root.pane
        Behavior on y { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
        Behavior on inset { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Row {
            x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Rectangle { width: 32; height: 16; radius: 8; color: Appearance.colors.colPrimary }
            Repeater { model: 3; Rectangle { width: 16; height: 16; radius: 8; color: Appearance.ink(0.18) } }
        }
        StyledText {
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            text: DateTime.time
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        component Corner: RoundCorner { // Hug: the bar curves into the screen
            visible: Config.options.bar.cornerStyle === 0
            implicitSize: 22
            color: root.pane
            y: root.bottomBar ? -implicitSize : bar.height
        }
        Corner { corner: root.bottomBar ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.TopLeft }
        Corner { x: bar.width - implicitSize; corner: root.bottomBar ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.TopRight }
    }

    Fade { // Look
        at: 1
        MiniWindow { x: root.width * 0.07; y: root.height * 0.2; width: root.width * 0.56; height: root.height * 0.42; name: "kitty"; focused: true }
        Pane {
            x: root.width * 0.46; y: root.height * 0.52; width: root.width * 0.46; height: look.implicitHeight + 40
            Column {
                id: look
                x: 20; y: 20; spacing: 14
                StyledText { text: Translation.tr("Your colours"); font.weight: Font.DemiBold; color: Appearance.colors.colOnLayer0 }
                Row {
                    spacing: 8
                    Repeater {
                        model: [Appearance.colors.colPrimary, Appearance.colors.colSecondary, Appearance.colors.colTertiary, Appearance.m3colors.m3primaryContainer, Appearance.colors.colLayer3]
                        Rectangle { required property color modelData; width: 34; height: 34; radius: 17; color: modelData; border { width: 1; color: Appearance.ink(0.16) } }
                    }
                }
                Item {
                    width: 170; height: 40
                    LitCapsule { anchors.fill: parent; strength: 2 }
                    StyledText { anchors.centerIn: parent; text: Config.options.appearance.glass ? Translation.tr("Glass") : Translation.tr("Solid"); color: Appearance.colors.colInk; font.pixelSize: 13 }
                }
            }
        }
    }
    Fade { // Screens & input: the screens as they're arranged
        id: screens
        at: 2
        readonly property var rects: root.monitors.filter(m => !m.disabled).map(m => ({ m: m, x: m.x, y: m.y,
            w: (m.transform % 2 ? m.height : m.width) / m.scale, h: (m.transform % 2 ? m.width : m.height) / m.scale }))
        readonly property real minX: Math.min(...rects.map(r => r.x))
        readonly property real minY: Math.min(...rects.map(r => r.y))
        readonly property real spanX: Math.max(1, Math.max(...rects.map(r => r.x + r.w)) - minX)
        readonly property real spanY: Math.max(1, Math.max(...rects.map(r => r.y + r.h)) - minY)
        readonly property real k: Math.min((width - 120) / spanX, (height - 220) / spanY)
        Repeater {
            model: screens.rects
            Pane {
                id: mon
                required property var modelData
                x: (screens.width - screens.spanX * screens.k) / 2 + (modelData.x - screens.minX) * screens.k + 4
                y: (screens.height - screens.spanY * screens.k) / 2 + (modelData.y - screens.minY) * screens.k + 4
                width: modelData.w * screens.k - 8
                height: modelData.h * screens.k - 8
                radius: 20
                border { width: modelData.m.focused ? 2 : 1; color: modelData.m.focused ? Appearance.colors.colPrimary : Appearance.ink(0.16) }
                Column {
                    anchors.centerIn: parent
                    width: parent.width - 20
                    StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: mon.modelData.m.name.startsWith("eDP") ? Translation.tr("Built-in screen") : (mon.modelData.m.model || mon.modelData.m.name); color: Appearance.colors.colSubtext; font.pixelSize: 13 }
                    StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: `${mon.modelData.m.width} × ${mon.modelData.m.height}`; font.pixelSize: Math.min(38, mon.width / 8); font.weight: Font.Bold; color: Appearance.colors.colOnLayer0 }
                    StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: `${Math.round(mon.modelData.m.refreshRate)} Hz · ${Math.round(mon.modelData.m.scale * 100)} %`; color: Appearance.colors.colPrimary; font.pixelSize: 14 }
                }
            }
        }
    }
    Fade { // Layout: your tiling
        id: tiled
        at: 3
        readonly property string drawn: TilingLayouts.drawn(TilingLayouts.chosen)
        readonly property var shown: TilingLayouts.windows[drawn] ?? []
        readonly property real barSpace: bar.height + bar.inset
        Repeater {
            model: 4
            MiniWindow {
                required property int index
                readonly property var w: tiled.shown[index] ?? null
                visible: w !== null
                name: ["Zen", "kitty", Translation.tr("Files"), "Vesktop"][index]
                symbol: ["public", "terminal", "folder", "forum"][index]
                focused: w?.[4] ?? false
                x: 10 + (w?.[0] ?? 0) * (tiled.width - 20) + 4
                y: (root.bottomBar ? 10 : tiled.barSpace + 6) + (w?.[1] ?? 0) * (tiled.height - tiled.barSpace - 16) + 4
                width: Math.max(0, (w?.[2] ?? 0) * (tiled.width - 20) - 8)
                height: Math.max(0, (w?.[3] ?? 0) * (tiled.height - tiled.barSpace - 16) - 8)
                Behavior on x { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
            }
        }
    }
    Fade { // Time & weather
        at: 4
        Pane {
            anchors.centerIn: parent
            width: Math.min(440, root.width - 60)
            height: clock.implicitHeight + 56
            radius: 32
            ColumnLayout {
                id: clock
                anchors.centerIn: parent
                width: parent.width - 40
                spacing: 2
                StyledText { Layout.alignment: Qt.AlignHCenter; text: DateTime.time; font.family: Appearance.font.family.title; font.pixelSize: 64; font.weight: Font.Bold; color: Appearance.colors.colOnLayer0 }
                StyledText { Layout.alignment: Qt.AlignHCenter; text: DateTime.date; font.pixelSize: 17; color: Appearance.colors.colPrimary }
                RowLayout {
                    visible: weatherShown
                    readonly property bool weatherShown: Config.options.bar.weather.enable && Weather.locationValid && Weather.data.temp !== ""
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 18
                    spacing: 12
                    MaterialSymbol { text: Weather.data.icon || "cloud"; fill: 1; iconSize: 34; color: Appearance.colors.colPrimary }
                    StyledText { text: Weather.data.temp; font.pixelSize: 28; font.weight: Font.Bold; color: Appearance.colors.colOnLayer0 }
                    ColumnLayout {
                        spacing: 0
                        StyledText { text: Weather.data.condition; color: Appearance.colors.colOnLayer0 }
                        StyledText { Layout.maximumWidth: 220; elide: Text.ElideRight; text: Config.options.bar.weather.enableGPS ? Weather.resolvedCity : Weather.resolvedPlace; font.pixelSize: 12; color: Appearance.colors.colSubtext }
                    }
                }
            }
        }
    }
    Fade { // Gaming
        at: 5
        Pane {
            x: 18; y: 18; width: 220; height: root.height - 36
            Column {
                anchors { fill: parent; margins: 16 }
                spacing: 10
                StyledText { text: Translation.tr("Your game"); font.pixelSize: 26; font.weight: Font.Black; color: Appearance.colors.colOnLayer0 }
                Item {
                    width: parent.width; height: 46
                    LitCapsule { anchors.fill: parent; strength: 2 }
                    Rectangle { x: 5; y: 5; width: 36; height: 36; radius: 18; color: Appearance.colors.colPrimary; MaterialSymbol { anchors.centerIn: parent; text: "play_arrow"; fill: 1; iconSize: 22; color: Appearance.colors.colOnPrimary } }
                    StyledText { anchors.centerIn: parent; text: Translation.tr("Play"); color: Appearance.colors.colInk }
                }
                Repeater {
                    model: [["trophy", Translation.tr("Achievements")], ["photo_library", Translation.tr("Captures")], ["newspaper", Translation.tr("News")], ["tune", Translation.tr("Launch options")]]
                    Rectangle {
                        required property var modelData
                        width: parent.width; height: 38; radius: 19
                        color: Appearance.ink(0.05)
                        border { width: 1; color: Appearance.ink(0.1) }
                        Row {
                            x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                            MaterialSymbol { text: modelData[0]; iconSize: 18; color: Appearance.colors.colPrimary }
                            StyledText { text: modelData[1]; font.pixelSize: 13; color: Appearance.colors.colOnLayer0 }
                        }
                    }
                }
            }
        }
        Pane {
            id: saved
            anchors { right: parent.right; top: parent.top; margins: 18 }
            width: savedRow.implicitWidth + 32; height: 58; radius: 29
            opacity: Config.options.gameLauncher.clipsEnabled ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Row {
                id: savedRow
                x: 9; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                Rectangle { width: 40; height: 40; radius: 20; color: Appearance.colors.colPrimary; MaterialSymbol { anchors.centerIn: parent; text: "movie"; fill: 1; iconSize: 21; color: Appearance.colors.colOnPrimary } }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    StyledText { text: Translation.tr("Clip saved"); font.weight: Font.DemiBold; font.pixelSize: 13; color: Appearance.colors.colOnLayer0 }
                    StyledText { text: Config.options.gameLauncher.clipMic ? Translation.tr("Game sound and your mic") : Translation.tr("Game sound only"); font.pixelSize: 11; color: Appearance.colors.colSubtext }
                }
            }
        }
        CrosshairShape { x: Math.round((238 + root.width) / 2); y: Math.round(root.height / 2) }
    }
    Fade { // Basics
        at: 6
        KeyBoard { anchors.centerIn: parent; width: Math.min(620, root.width - 40); lit: root.litKeys }
    }
}
