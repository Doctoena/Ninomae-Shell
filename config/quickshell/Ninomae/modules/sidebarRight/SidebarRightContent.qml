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
    // Two wells of joined boxes (2 px apart, round only at a block's own corners) and a frame of cards: your machine with
    // power at its end, the controls (Internet and Bluetooth, the small toggles ending in ⋯, whose strip opens under them,
    // what's playing, the sliders), and the notifications last, so the one list that grows has the room under it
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
            PieceButton { // The session screen
                Layout.fillHeight: true
                buttonRadiusTopRight: Appearance.rounding.joinedEnd
                buttonRadiusBottomRight: Appearance.rounding.joinedEnd
                symbol: "power_settings_new"
                tip: Translation.tr("Session")
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colError, 0.84)
                colRipple: ColorUtils.transparentize(Appearance.colors.colError, 0.7)
                colSymbol: Appearance.colors.colError
                onClicked: GlobalStates.sessionOpen = true
            }
        }
        TintedDiscButton { // The strip off: power on its own, on the right
            visible: !Config.options.sidebar.resourceMonitor.enable
            Layout.alignment: Qt.AlignRight
            Layout.rightMargin: 4
            symbol: "power_settings_new"
            tip: Translation.tr("Session")
            colSymbol: Appearance.colors.colPrimary
            onClicked: GlobalStates.sessionOpen = true
        }
        Item { // The controls, in their well: the quick toggles, then the sound
            Layout.fillWidth: true
            implicitHeight: controlsColumn.implicitHeight + 12
            GlassWell {
                anchors.fill: parent
            }
            ColumnLayout {
                id: controlsColumn
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                // Joined, but for the classic toggles (a bar of their own) and while editing
                readonly property bool joined: Config.options.sidebar.quickToggles.style === "android" && !root.editMode
                spacing: joined ? 2 : 10
                LoaderedQuickPanelImplementation {
                    styleName: "classic"
                    sourceComponent: ClassicQuickPanel {}
                }
                LoaderedQuickPanelImplementation {
                    styleName: "android"
                    sourceComponent: AndroidQuickPanel {
                        editMode: root.editMode
                        joinedBelow: moreStrip.open || mainColumn.mediaShown || mainColumn.slidersShown
                    }
                }
                MoreStrip {
                    id: moreStrip
                    gap: controlsColumn.spacing
                    joinedBelow: mainColumn.mediaShown || mainColumn.slidersShown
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
                Loader { // What's playing
                    Layout.fillWidth: true
                    visible: active
                    active: mainColumn.mediaShown
                    sourceComponent: SidebarMedia {
                        joinedAbove: controlsColumn.joined
                        joinedBelow: controlsColumn.joined && mainColumn.slidersShown
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    visible: active
                    active: mainColumn.slidersShown
                    sourceComponent: QuickSliders { joinedAbove: controlsColumn.joined }
                }
            }
        }
        Item { // The notifications, in their well
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: notificationList.implicitHeight + 12
            GlassWell {
                anchors.fill: parent
                radius: 22 // The cards' corners and the 6 px round them
            }
            NotificationList { // "Notifications", Do not disturb and Clear 3, then the cards (or All caught up)
                id: notificationList
                anchors { fill: parent; margins: 6 }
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

    // ⋯ opens and closes its strip (MoreStrip). The sidebar closing closes it
    function openMore(from) {
        GlobalStates.sidebarMoreOpen = !GlobalStates.sidebarMoreOpen;
    }
    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() { if (!GlobalStates.sidebarRightOpen) GlobalStates.sidebarMoreOpen = false; }
    }
    onEditModeChanged: if (editMode) GlobalStates.sidebarMoreOpen = false

    // ⋯'s strip: it opens in the controls well under the toggles, pushing the sound down, in four even
    // columns: the control centre, Settings and Edit quick toggles as icons over their names, then Reload as two
    // halves, the shell and Hyprland (its settings re-read: the heavier one, in the tertiary colour). The pointed part
    // is tinted. Choosing one closes it
    component MoreStrip: Item {
        id: strip
        readonly property bool open: GlobalStates.sidebarMoreOpen
        property real gap: 0 // The column's spacing, taken back while it's closed
        property bool joinedBelow: false
        readonly property real endCorner: joinedBelow ? Appearance.rounding.joined : Appearance.rounding.joinedEnd
        readonly property real columnWidth: (width - 6) / 4
        Layout.fillWidth: true
        implicitHeight: open ? 58 : 0
        Layout.topMargin: open ? 0 : -gap // Closed: no gap of its own under the toggles
        visible: implicitHeight > 0
        clip: true
        opacity: open ? 1 : 0
        Behavior on implicitHeight { animation: Appearance.animation.elementSettle.numberAnimation.createObject(this) }
        Behavior on Layout.topMargin { animation: Appearance.animation.elementSettle.numberAnimation.createObject(this) }
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Row {
            spacing: 2
            StripPart {
                width: strip.columnWidth
                height: 58
                bottomLeftRadius: strip.endCorner
                symbol: "tune"
                label: Translation.tr("Control centre")
                onClicked: {
                    GlobalStates.sidebarMoreOpen = false;
                    GlobalStates.openControlCenter("");
                }
            }
            StripPart {
                width: strip.columnWidth
                height: 58
                symbol: "settings"
                label: Translation.tr("Settings")
                onClicked: {
                    GlobalStates.sidebarMoreOpen = false;
                    GlobalStates.sidebarRightOpen = false;
                    Quickshell.execDetached([root.openSettingsScript]);
                }
            }
            StripPart {
                width: strip.columnWidth
                height: 58
                symbol: "edit"
                label: Translation.tr("Edit toggles")
                onClicked: root.editMode = true
            }
            Column {
                spacing: 2
                StripPart {
                    width: strip.columnWidth
                    height: 28
                    side: true
                    symbol: "refresh"
                    label: Translation.tr("Shell")
                    tip: Translation.tr("Reload the shell")
                    onClicked: {
                        GlobalStates.sidebarMoreOpen = false;
                        Quickshell.reload(true);
                    }
                }
                StripPart {
                    width: strip.columnWidth
                    height: 28
                    side: true
                    bottomRightRadius: strip.endCorner
                    colour: Appearance.colors.colTertiary
                    symbol: "restart_alt"
                    label: Translation.tr("Hyprland")
                    tip: Translation.tr("Reload Hyprland's settings")
                    onClicked: {
                        GlobalStates.sidebarMoreOpen = false;
                        Quickshell.execDetached(["hyprctl", "reload"]); // The Lua API has no reload dispatcher
                    }
                }
            }
        }
    }
    // A part of the strip: its icon over its name (side: beside it, for the Reload halves). Pointed at, tinted
    component StripPart: MouseArea {
        id: part
        property string symbol
        property string label
        property string tip: ""
        property bool side: false
        property color colour: Appearance.colors.colPrimary // Its icon's (and, pointed at, its name's and tint's)
        property real bottomLeftRadius: Appearance.rounding.joined
        property real bottomRightRadius: Appearance.rounding.joined
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle {
            anchors.fill: parent
            radius: Appearance.rounding.joined
            bottomLeftRadius: part.bottomLeftRadius
            bottomRightRadius: part.bottomRightRadius
            color: part.containsMouse ? ColorUtils.transparentize(part.colour, 0.8) : Appearance.ink(0.045)
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Grid {
            anchors.centerIn: parent
            columns: part.side ? 2 : 1
            spacing: part.side ? 5 : 3
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter
            MaterialSymbol {
                text: part.symbol
                iconSize: part.side ? 15 : 19
                fill: part.side ? 0 : 1
                color: part.side && !part.containsMouse && part.colour === Appearance.colors.colPrimary
                    ? Appearance.colors.colSubtextGlass : part.colour
            }
            StyledText {
                text: part.label
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.weight: Font.DemiBold
                color: part.containsMouse || part.colour !== Appearance.colors.colPrimary ? part.colour
                    : part.side ? Appearance.colors.colOnLayer3 : Appearance.colors.colSubtextGlass
            }
        }
        StyledToolTip {
            text: part.tip
            extraVisibleCondition: part.tip !== "" && part.containsMouse
        }
    }
}
