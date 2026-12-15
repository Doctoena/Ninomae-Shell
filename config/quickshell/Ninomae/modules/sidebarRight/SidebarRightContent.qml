import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.sidebarRight.quickToggles
import qs.modules.sidebarRight.resourceMonitor
import qs.modules.sidebarRight.notifications
// The sidebar's contents. The drawer it sits in (SidebarRight.qml) draws the background and fits its height to
// implicitHeight, up to the screen's
Item {
    id: root
    property string openSettingsScript: Quickshell.shellPath("scripts/open-settings.sh")
    property bool editMode: false
    implicitHeight: mainColumn.implicitHeight + mainColumn.anchors.margins * 2
    implicitWidth: Appearance.sizes.sidebarWidth - Appearance.sizes.hyprlandGapsOut * 2
    // The sidebar (F3a, S1): wells from the top: your machine flat in a slim strip (RAM, CPU, GPU) with power at its
    // end; the controls (Internet and Bluetooth as lit capsules, the small toggles as one segmented capsule ending in
    // ⋯ for the rest, then the sound: what's playing as a glass piece with the sliders in it, or the sliders alone,
    // each the control centre's level row); the notifications last, so the one list that grows has the room under it
    ColumnLayout {
        id: mainColumn
        readonly property var sliderOptions: Config.options.sidebar.quickSliders
        readonly property bool slidersShown: sliderOptions.showVolume || sliderOptions.showBrightness || sliderOptions.showMic
        readonly property bool mediaShown: Config.options.sidebar.showMedia && MprisController.activePlayer !== null
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12
        ResourceMonitorWidget {
            visible: Config.options.sidebar.resourceMonitor.enable
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            PowerDisc {}
        }
        PowerDisc { // The strip off: on its own, on the right
            visible: !Config.options.sidebar.resourceMonitor.enable
            Layout.alignment: Qt.AlignRight
            Layout.rightMargin: 4
        }
        Item { // The controls, in their well: the quick toggles, then the sound
            Layout.fillWidth: true
            implicitHeight: controlsColumn.implicitHeight + 20
            GlassWell {
                anchors.fill: parent
            }
            ColumnLayout {
                id: controlsColumn
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                spacing: 8
                LoaderedQuickPanelImplementation {
                    styleName: "classic"
                    sourceComponent: ClassicQuickPanel {}
                }
                LoaderedQuickPanelImplementation {
                    styleName: "android"
                    sourceComponent: AndroidQuickPanel {
                        editMode: root.editMode
                    }
                }
                RowLayout { // Editing: how, and Done (the ⋯ that started it isn't there while editing)
                    visible: root.editMode
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    spacing: 10
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: Translation.tr("Click to turn on or off. Drag to move, or below the line to take out. Right-click for the size")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtextGlass
                    }
                    LitButton {
                        symbol: "check"
                        label: Translation.tr("Done")
                        onClicked: root.editMode = false
                    }
                }
                Loader { // What's playing, a glass piece with the sliders inside it (one block for sound)
                    Layout.fillWidth: true
                    visible: active
                    active: mainColumn.mediaShown
                    sourceComponent: SidebarMedia {
                        withSliders: mainColumn.slidersShown
                        radius: Appearance.rounding.normal - 4 // Concentric with the well, 6 px in
                        color: ColorUtils.mix(ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45), tint, 0.86)
                    }
                }
                Loader { // Nothing playing: the sliders on their own, straight on the well
                    Layout.fillWidth: true
                    visible: active
                    active: mainColumn.slidersShown && !mainColumn.mediaShown
                    sourceComponent: QuickSliders {}
                }
            }
        }
        Item { // The notifications, in their well
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: notificationList.implicitHeight + 20
            GlassWell {
                anchors.fill: parent
            }
            NotificationList { // "Notifications 3", Do not disturb and Clear all, then the cards (or All caught up)
                id: notificationList
                anchors { fill: parent; margins: 10 }
            }
        }
    }
    component LoaderedQuickPanelImplementation: Loader {
        id: quickPanelImplLoader
        required property string styleName
        Layout.alignment: item?.Layout.alignment ?? Qt.AlignHCenter
        Layout.fillWidth: item?.Layout.fillWidth ?? false
        visible: active
        active: Config.options.sidebar.quickToggles.style === styleName
        Connections {
            target: quickPanelImplLoader.item
            // The tiles' arrows: the control centre at their page (modules/controlCenter)
            function onOpenAudioOutputPage() { GlobalStates.openControlCenter("sound"); }
            function onOpenAudioInputPage() { GlobalStates.openControlCenter("sound"); }
            function onOpenBluetoothPage() { GlobalStates.openControlCenter("bluetooth"); }
            function onOpenNightLightPage() { GlobalStates.openControlCenter("display"); }
            function onOpenWifiPage() { GlobalStates.openControlCenter("wifi"); }
            function onOpenMore(from) { root.openMore(from); }
        }
    }

    // ⋯'s menu, under the ⋯ and its right edge on it: Edit quick toggles, the control centre, Settings, Reload. A
    // click beside it closes it, as does the sidebar closing
    function openMore(from) {
        const p = from.mapToItem(root, from.width, from.height);
        moreMenu.x = Math.max(8, p.x - moreMenu.width);
        moreMenu.y = p.y + 6;
        GlobalStates.sidebarMoreOpen = true;
    }
    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() { if (!GlobalStates.sidebarRightOpen) GlobalStates.sidebarMoreOpen = false; }
    }
    MouseArea {
        anchors.fill: parent
        z: 10
        visible: GlobalStates.sidebarMoreOpen
        onClicked: GlobalStates.sidebarMoreOpen = false
    }
    Rectangle {
        id: moreMenu
        z: 11
        readonly property bool open: GlobalStates.sidebarMoreOpen
        visible: opacity > 0
        opacity: open ? 1 : 0
        scale: open ? 1 : 0.92
        transformOrigin: Item.TopRight // Grows from the ⋯
        Behavior on opacity { NumberAnimation { duration: moreMenu.open ? 160 : 110; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: moreMenu.open ? 220 : 110; easing.type: Easing.OutBack; easing.overshoot: 1.4 } }
        onOpenChanged: if (open) glide.row = null
        width: 252
        height: moreCard.implicitHeight + 12
        radius: 20
        color: Appearance.colors.colLayer2
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent } // Clicks on it stay on it
        StyledRectangularShadow { target: moreMenu }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 24; rightMargin: 24; topMargin: 1 }
            strength: 0.45
        }
        Rectangle { // The rows, on a card
            id: moreCard
            anchors { fill: parent; margins: 6 }
            implicitHeight: moreColumn.implicitHeight + 8
            radius: 14
            color: Appearance.ink(0.045)
            Rectangle { // The row you're on: lit, gliding between them
                id: glide
                property Item row: null
                x: 4
                width: parent.width - 8
                y: row ? row.y + 4 : 0
                height: row ? row.height : 0
                radius: 12
                opacity: row ? 1 : 0
                color: Appearance.colors.colPrimary
                Behavior on y { enabled: glide.opacity > 0; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 120 } }
                Rectangle { // Its glow
                    anchors { fill: parent; margins: -3 }
                    z: -1
                    radius: 15
                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                }
            }
            ColumnLayout {
                id: moreColumn
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                spacing: 0
                MenuRow {
                    symbol: "edit"
                    label: Translation.tr("Edit quick toggles")
                    detail: Translation.tr("Add, move and resize")
                    onClicked: { GlobalStates.sidebarMoreOpen = false; root.editMode = true; }
                }
                MenuRow {
                    symbol: "tune"
                    label: Translation.tr("Control centre")
                    detail: Translation.tr("Sound, Wi-Fi, Bluetooth")
                    onClicked: { GlobalStates.sidebarMoreOpen = false; GlobalStates.openControlCenter(""); }
                }
                MenuRow {
                    symbol: "settings"
                    label: Translation.tr("Settings")
                    detail: Translation.tr("The shell's options")
                    onClicked: {
                        GlobalStates.sidebarMoreOpen = false;
                        GlobalStates.sidebarRightOpen = false;
                        Quickshell.execDetached([root.openSettingsScript]);
                    }
                }
                Rectangle { // Reload apart from the rest
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    Layout.topMargin: 3
                    Layout.bottomMargin: 3
                    implicitHeight: 1
                    color: Appearance.colors.colWellHairline
                }
                MenuRow {
                    symbol: "refresh"
                    label: Translation.tr("Reload")
                    detail: Translation.tr("Hyprland and the shell")
                    onClicked: {
                        GlobalStates.sidebarMoreOpen = false;
                        Quickshell.execDetached(["hyprctl", "reload"]); // The Lua API has no reload dispatcher
                        Quickshell.reload(true);
                    }
                }
            }
        }
    }
    // The session screen, as a solid accent disc (leaving): at the end of your machine's strip, or on its own when
    // that's off
    component PowerDisc: TintedDiscButton {
        symbol: "power_settings_new"
        tip: Translation.tr("Session")
        onClicked: GlobalStates.sessionOpen = true
        colBackground: Appearance.colors.colPrimary
        colBackgroundHover: Appearance.colors.colPrimaryHover
        colRipple: Appearance.colors.colPrimaryActive
        colSymbol: Appearance.colors.colOnPrimary
    }
    // A row of the ⋯ menu: its icon on a tinted disc, the name over a dim line. Pointed at, the lit row glides to it
    component MenuRow: MouseArea {
        id: menuRow
        property string symbol
        property string label
        property string detail
        readonly property bool lit: glide.row === menuRow
        Layout.fillWidth: true
        implicitHeight: 48
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: {
            if (containsMouse) glide.row = menuRow;
            else if (glide.row === menuRow) glide.row = null;
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 9; rightMargin: 12 }
            spacing: 11
            Rectangle {
                implicitWidth: 30
                implicitHeight: 30
                radius: 15
                color: menuRow.lit ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.82) : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
                Behavior on color { ColorAnimation { duration: 120 } }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: menuRow.symbol
                    iconSize: 16
                    fill: 1
                    color: menuRow.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: menuRow.label
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.Medium
                    color: menuRow.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: menuRow.detail
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: menuRow.lit ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.25) : Appearance.colors.colSubtextGlass
                }
            }
        }
    }
}
