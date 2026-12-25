import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
Item { // Bar content region
    id: root
    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    readonly property int useShortenedForm: (Appearance.sizes.barHellaShortenScreenWidthThreshold >= screen?.width) ? 2 : (Appearance.sizes.barShortenScreenWidthThreshold >= screen?.width) ? 1 : 0
    // Something playing: the player shows in the middle of the bar (empty otherwise; the clock stays on the right)
    readonly property bool mediaShown: useShortenedForm < 2 && MprisController.activePlayer !== null
    // Background
    Rectangle {
        id: barBackground
        anchors {
            fill: parent
            margins: Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut : 0
        }
        color: Config.options.bar.showBackground ? Appearance.colors.colLayer0 : "transparent"
        opacity: Appearance.colors.glassOn ? 0.8 : 0.92 // Glass: over Hyprland's blur (GlassBlur)
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        // Glass: no border; the edge light below instead (as the launcher's GlassEdge), broken along the bottom where
        // the drawers hang and carry the light on round themselves (DrawerBackground)
        border.color: "transparent"
        Item { // Glass: the light round the top and down the rounded ends to halfway (a rim clipped to the top half)
            visible: barBackground.border.width > 0 && !GlobalStates.barAtBottom
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: parent.height / 2
            clip: true
            Rectangle {
                width: parent.width
                height: barBackground.height
                radius: barBackground.radius
                color: "transparent"
                border { width: 1; color: Appearance.ink(0.12) }
            }
        }
        // Glass: the rim on round the bottom half too, broken where a drawer joins (GlobalStates.drawerJoinSources): the
        // drawer's own light leaves the bar there and comes back, so the two meet
        Item {
            id: bottomRim
            visible: barBackground.border.width > 0 && !GlobalStates.barAtBottom
            anchors.fill: parent
            readonly property real r: Math.min(barBackground.radius, height / 2)
            readonly property color ink: Appearance.ink(0.12)
            // The joins on this screen, in the bar's own x (its window spans the screen less its side inset, the strip
            // set in by its margin): where each drawer's light crosses the bar's edge, so this line runs on to meet it
            readonly property real screenX: GlobalStates.barInsetOn(root.screen ?? null) + barBackground.x
            readonly property var gaps: !visible ? [] : GlobalStates.drawerJoinSources
                .map(source => source?.barJoin)
                .filter(j => j && j.screen === (root.screen?.name ?? ""))
                .map(j => [j.left - screenX, j.right - screenX])
                .sort((a, b) => a[0] - b[0])
            // The straight run along the bottom, between the rounded ends, less the joins
            readonly property var runs: {
                let out = [], from = r;
                for (const [l, rt] of gaps) {
                    if (rt <= from || l >= width - r) continue;
                    if (l > from) out.push([from, l]);
                    from = Math.max(from, rt);
                }
                if (from < width - r) out.push([from, width - r]);
                return out;
            }
            // Where each rounded end is cut off by a join reaching into it (none: the left from 0, the right to r)
            readonly property real leftCut: Math.min(r, Math.max(0, ...gaps.filter(g => g[0] < r).map(g => g[1])))
            readonly property real rightCut: Math.max(0, Math.min(r, ...gaps.filter(g => g[1] > width - r).map(g => g[0] - (width - r))))
            Item { // The left end's lower quarter
                x: bottomRim.leftCut
                y: parent.height / 2
                width: bottomRim.r - bottomRim.leftCut
                height: parent.height / 2
                clip: true
                Rectangle {
                    x: -bottomRim.leftCut
                    y: -parent.y
                    width: bottomRim.width
                    height: bottomRim.height
                    radius: barBackground.radius
                    color: "transparent"
                    border { width: 1; color: bottomRim.ink }
                }
            }
            Item { // The right end's lower quarter
                x: bottomRim.width - bottomRim.r
                y: parent.height / 2
                width: bottomRim.rightCut
                height: parent.height / 2
                clip: true
                Rectangle {
                    x: -parent.x
                    y: -parent.y
                    width: bottomRim.width
                    height: bottomRim.height
                    radius: barBackground.radius
                    color: "transparent"
                    border { width: 1; color: bottomRim.ink }
                }
            }
            Repeater {
                model: bottomRim.runs
                Rectangle {
                    required property var modelData
                    x: modelData[0]
                    y: bottomRim.height - 1
                    width: modelData[1] - modelData[0]
                    height: 1
                    color: bottomRim.ink
                }
            }
        }
        Rectangle { // Glass: the light along the top, brightest in the middle (not with the bar along the bottom: the
            // drawers join that edge)
            visible: barBackground.border.width > 0 && !GlobalStates.barAtBottom
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 60; rightMargin: 60 }
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Appearance.ink(0.35) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }
    // The bar's pieces, 30 px and centred on the strip: glass segments (BarSegment), some lit
    component BarPiece: BarSegment {
        visible: Config.options.bar.showBackground && width > 0 && opacity > 0
        anchors.verticalCenter: barBackground.verticalCenter
    }
    BarPiece { // The workspaces': their first and last cells concentric with its round ends
        x: barLeftSideMouseArea.x + workspacesWidget.x
        width: workspacesWidget.width
        roundStart: true
        roundEnd: true
    }
    // The right side: while something shares the screen its capsule, then the tray, the battery, the status button and
    // the clock as segments 3 px apart, the outer ends round. Each lights while it has something to say: sharing (red),
    // the tray open, charging (red when low), the sidebar open; the clock always
    readonly property real rightX: barRightSideMouseArea.x + rightSectionRowLayout.x
    BarPiece {
        visible: recordWidget.visible
        x: root.rightX + recordWidget.x
        width: recordWidget.width
        opacity: recordWidget.item?.opacity ?? 1 // Fades with it as it closes up
        roundStart: true
        lit: true
        tone: ScreenRecorder.state === "saved" ? Appearance.colors.colPrimary : Appearance.colors.colError
    }
    BarPiece {
        visible: shareWidget.visible
        x: root.rightX + shareWidget.x
        width: shareWidget.width
        roundStart: !recordWidget.visible
        lit: true
        tone: Appearance.colors.colError
    }
    BarPiece {
        visible: trayPart.visible
        x: root.rightX + trayPart.x
        width: trayPart.width
        roundStart: !recordWidget.visible && !shareWidget.visible
        lit: GlobalStates.sysTrayOpen
    }
    BarPiece {
        visible: batteryWidget.visible
        x: root.rightX + batteryWidget.x
        width: batteryWidget.width
        roundStart: !recordWidget.visible && !shareWidget.visible && !trayPart.visible
        lit: Battery.isCharging || Battery.isLowAndUnplugged
        tone: Battery.isLowAndUnplugged ? Appearance.colors.colError : Appearance.colors.colPrimary
    }
    BarPiece {
        x: root.rightX + rightSidebarButton.x
        width: rightSidebarButton.width
        roundStart: !recordWidget.visible && !shareWidget.visible && !trayPart.visible && !batteryWidget.visible
        lit: rightSidebarButton.toggled
    }
    BarPiece {
        x: root.rightX + rightClock.x
        width: rightClock.width
        roundEnd: true
        lit: true
    }
    BarPiece {
        visible: nextEventPart.visible
        x: root.rightX + nextEventPart.x
        width: nextEventPart.width
        roundStart: true
        roundEnd: true
        lit: nextEventPart.close
    }
    // The tray's apps that show (as SysTray picks them), counted on its folded segment
    readonly property int trayCount: SystemTray.items.values.filter(i => !Config.options.bar.tray.hiddenItems.includes(i.id)
        && (!Config.options.bar.tray.filterPassive || i.status !== Status.Passive)).length
    FocusedScrollMouseArea { // Left side | scroll to change brightness
        id: barLeftSideMouseArea
        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
        }
        implicitWidth: leftSectionRowLayout.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight
        onScrollDown: root.brightnessMonitor.setBrightness(root.brightnessMonitor.brightness - 0.05)
        onScrollUp: root.brightnessMonitor.setBrightness(root.brightnessMonitor.brightness + 0.05)
        onMovedAway: GlobalStates.osdBrightnessOpen = false
        // Visual content
        RowLayout {
            id: leftSectionRowLayout
            anchors.fill: parent
            spacing: 0
            Workspaces {
                id: workspacesWidget
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: Appearance.rounding.screenRounding
                Layout.fillHeight: true
                MouseArea {
                    // Right-click to toggle overview
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onPressed: event => {
                        if (event.button === Qt.RightButton) {
                            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
                        }
                    }
                }
            }
        }
    }
    Item { // Middle: what's playing, truly centred on the bar. It comes and goes in three steps, each way the other's
        // reverse. In: the cover's disc fades in growing, the words' segment unfolds out of it (both ends opening from
        // the middle), the words fade in. Out: the words fade, the segment folds back into the disc, the disc fades away
        // shrinking. The last track stays on it till then (Media.qml)
        id: middleSection
        anchors.centerIn: parent
        property real collapse: 0 // 0 open, 1 folded into the cover's segment
        readonly property real openWidth: mediaWidget.implicitWidth
        implicitWidth: !root.mediaShown && opacity === 0 ? 0
            : mediaWidget.coverSegmentWidth + (openWidth - mediaWidget.coverSegmentWidth) * (1 - collapse)
        implicitHeight: 36
        opacity: 0
        scale: 0.5
        visible: opacity > 0
        clip: collapse > 0 // The words' part folds under the slot's edge
        function showPlayer() {
            hideAnim.stop();
            if (opacity === 0) { // From nothing; part-way out, it turns back from where it got to
                collapse = 1;
                mediaWidget.wordsOpacity = 0;
                scale = 0.5;
            }
            showAnim.restart();
        }
        Component.onCompleted: if (root.mediaShown) { opacity = 1; scale = 1; }
        Connections {
            target: root
            function onMediaShownChanged() {
                if (root.mediaShown) {
                    middleSection.showPlayer();
                } else {
                    showAnim.stop();
                    hideAnim.restart();
                }
            }
        }
        SequentialAnimation {
            id: showAnim
            ParallelAnimation {
                NumberAnimation { target: middleSection; property: "opacity"; to: 1; duration: 240; easing.type: Easing.InOutQuad }
                NumberAnimation { target: middleSection; property: "scale"; to: 1; duration: 240; easing.type: Easing.InOutQuad }
            }
            NumberAnimation { target: middleSection; property: "collapse"; to: 0; duration: 300; easing.type: Easing.InOutCubic }
            NumberAnimation { target: mediaWidget; property: "wordsOpacity"; to: 1; duration: 160; easing.type: Easing.OutCubic }
        }
        SequentialAnimation {
            id: hideAnim
            NumberAnimation { target: mediaWidget; property: "wordsOpacity"; to: 0; duration: 140; easing.type: Easing.InCubic }
            NumberAnimation { target: middleSection; property: "collapse"; to: 1; duration: 300; easing.type: Easing.InOutCubic }
            ParallelAnimation {
                NumberAnimation { target: middleSection; property: "opacity"; to: 0; duration: 240; easing.type: Easing.InOutQuad }
                NumberAnimation { target: middleSection; property: "scale"; to: 0.5; duration: 240; easing.type: Easing.InOutQuad }
            }
        }
        // Its segments: the cover's lit in its colour, the ring concentric with its round end, then the words' on glass
        BarPiece {
            id: coverPiece
            anchors.verticalCenter: parent.verticalCenter
            width: mediaWidget.coverSegmentWidth
            roundStart: true
            roundEnd: wordsPiece.width < 1 // Folded: the cover's segment round on its own
            lit: true
            tone: mediaWidget.accentColour
        }
        BarPiece {
            id: wordsPiece
            anchors.verticalCenter: parent.verticalCenter
            x: coverPiece.width + mediaWidget.segmentGap
            width: Math.max(0, parent.width - x)
            opacity: Math.min(1, width / 12) // Its last sliver fades rather than pinching to a dot
            roundEnd: true
        }
        Media {
            id: mediaWidget
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        }
    }
    FocusedScrollMouseArea { // Right side | scroll to change volume
        id: barRightSideMouseArea
        anchors {
            top: parent.top
            bottom: parent.bottom
            left: middleSection.right
            right: parent.right
        }
        implicitWidth: Math.ceil(rightSectionRowLayout.implicitWidth)
        implicitHeight: Appearance.sizes.baseBarHeight
        onScrollDown: Audio.stepVolume(false)
        onScrollUp: Audio.stepVolume(true)
        onMovedAway: GlobalStates.osdVolumeOpen = false;
        onPressed: event => {
            if (event.button === Qt.LeftButton) {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }
        }
        // The tray, battery, status (opens the sidebar) and clock, each on its segment, the accent line under the
        // one pointed at (HoverLine)
        RowLayout {
            id: rightSectionRowLayout
            anchors.fill: parent
            anchors.rightMargin: Appearance.rounding.screenRounding
            spacing: 3
            layoutDirection: Qt.RightToLeft
            // === The clock (rightmost) ===
            ClockWidget {
                id: rightClock
                Layout.alignment: Qt.AlignVCenter
            }
            // === Status indicators ===
            RippleButton {
                id: rightSidebarButton
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: false
                implicitWidth: Math.ceil(indicatorsRowLayout.implicitWidth) + 9 * 2 // Whole pixels (as every right part, or those left of it blur). The icons' own boxes pad them a little more
                // Its segment (BarSegment, under it) is its background: lit while the sidebar is open, with the icons
                // in the accent and a short accent line under them
                implicitHeight: 30
                buttonRadius: 4
                colBackground: "transparent"
                colBackgroundHover: "transparent"
                colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
                colBackgroundToggled: "transparent"
                colBackgroundToggledHover: "transparent"
                colRippleToggled: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
                toggled: GlobalStates.sidebarRightOpen
                property color colText: toggled ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                readonly property bool online: Network.ethernet || Network.wifiStatus === "connected"
                Behavior on colText {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
                onPressed: {
                    GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
                }
                HoverLine { shown: rightSidebarButton.hovered && !rightSidebarButton.toggled; capsule: true }
                Rectangle { // Open: the short accent line under the icons
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                    width: rightSidebarButton.toggled ? 16 : 0
                    height: 2
                    radius: 1
                    color: Appearance.colors.colPrimary
                    opacity: rightSidebarButton.toggled ? 1 : 0
                    Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
                RowLayout {
                    id: indicatorsRowLayout
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: rightSidebarButton.toggled ? -1 : 0 // Room for the line
                    property real realSpacing: 10
                    spacing: 0
                    Revealer {
                        reveal: Audio.sink?.audio?.muted ?? false
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        Behavior on Layout.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "volume_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    Revealer {
                        reveal: Audio.source?.audio?.muted ?? false
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        Behavior on Layout.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "mic_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    HyprlandXkbIndicator {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.rightMargin: indicatorsRowLayout.realSpacing
                        color: rightSidebarButton.colText
                    }
                    Revealer {
                        reveal: Notifications.silent || Notifications.unread > 0
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        implicitHeight: reveal ? notificationUnreadCount.implicitHeight : 0
                        implicitWidth: reveal ? notificationUnreadCount.implicitWidth : 0
                        Behavior on Layout.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        NotificationUnreadCount {
                            id: notificationUnreadCount
                            color: rightSidebarButton.colText
                        }
                    }
                    StatusChip {
                        visible: BluetoothStatus.available
                        Layout.rightMargin: 4
                        icon: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
                        on: BluetoothStatus.connected
                        dim: !BluetoothStatus.enabled
                    }
                    StatusChip {
                        icon: Network.materialSymbol
                        on: rightSidebarButton.online
                        dim: !rightSidebarButton.online
                    }
                }
            }
            // === Battery ===
            BatteryIndicator {
                id: batteryWidget
                visible: Battery.available && Config.options.bar.indicators.battery.show
                Layout.alignment: Qt.AlignVCenter
            }
            // === Systray: folded, an apps disc and how many; open, the icons slide out of it to the left and the
            // disc turns solid with a › to fold them ===
            Item {
                id: trayPart
                visible: root.useShortenedForm === 0 && root.trayCount > 0
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 36 // As every part of the bar
                implicitWidth: Math.ceil(trayRow.implicitWidth) + 4 * 2 // The disc concentric with the segment's round end
                clip: true
                Row {
                    id: trayRow
                    anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                    spacing: 0
                    Revealer {
                        reveal: GlobalStates.sysTrayOpen
                        anchors.verticalCenter: parent.verticalCenter
                        Row {
                            Item { width: 6; height: 1 }
                            SysTray { anchors.verticalCenter: parent.verticalCenter }
                            Item { width: 10; height: 1 }
                        }
                    }
                    Item { // The disc and the count: the button
                        width: trayToggle.width
                        height: 30
                        anchors.verticalCenter: parent.verticalCenter
                        HoverLine { shown: trayToggleMa.containsMouse && !GlobalStates.sysTrayOpen; capsule: true }
                        Row {
                            id: trayToggle
                            anchors.verticalCenter: parent.verticalCenter
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 22
                                height: 22
                                radius: 11
                                color: GlobalStates.sysTrayOpen ? Appearance.colors.colPrimary
                                    : ColorUtils.transparentize(Appearance.colors.colPrimary, trayToggleMa.containsMouse ? 0.66 : 0.78)
                                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: GlobalStates.sysTrayOpen ? "chevron_right" : "apps"
                                    iconSize: 16 // Even, as the disc is: at 15 both glyphs sat half a pixel up and left
                                    color: GlobalStates.sysTrayOpen ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                                }
                            }
                            Revealer {
                                reveal: !GlobalStates.sysTrayOpen
                                anchors.verticalCenter: parent.verticalCenter
                                StyledText {
                                    leftPadding: 5
                                    rightPadding: 6
                                    text: root.trayCount
                                    color: Appearance.colors.colPrimary
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    font.family: Appearance.font.family.numbers
                                    font.variableAxes: ({ "wght": 500 }) // Medium, as the battery's percentage
                                }
                            }
                        }
                        MouseArea {
                            id: trayToggleMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: GlobalStates.sysTrayOpen = !GlobalStates.sysTrayOpen
                        }
                    }
                }
            }
            // === Sharing the screen: who, on a red segment; clicked, a drawer with Stop sharing ===
            ScreenShareIndicator {
                id: shareWidget
                visible: ScreenShare.active && Config.options.bar.screenShare
                Layout.alignment: Qt.AlignVCenter
            }
            // === The screen recorder: the count, then the time on a red segment; saved, a moment in the accent, then it closes up ===
            Loader {
                id: recordWidget
                active: ScreenRecorder.state !== "idle"
                visible: active
                source: "RecordingIndicator.qml" // By its file: not loaded until there's a recording
                Layout.alignment: Qt.AlignVCenter
            }
            // === The next event, a little apart: on its own piece, from half an hour before ===
            Item {
                visible: nextEventPart.visible
                implicitWidth: 4
                implicitHeight: 1
            }
            NextEvent {
                id: nextEventPart
                visible: root.useShortenedForm === 0 && Config.options.calendar.barNext && !!event
                Layout.alignment: Qt.AlignVCenter
            }
            // === Spacer: keeps the right-side pills against the right edge ===
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }
    }


    // Wi-Fi / Bluetooth in the status segment: no background of their own, the icon turns accent while
    // connected (like the small sidebar tiles), and every icon is accent while the sidebar is open
    component StatusChip: Item {
        id: chip
        property string icon
        property bool on: false
        property bool dim: false
        readonly property bool sidebarOpen: rightSidebarButton.toggled
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 24
        implicitHeight: 24
        MaterialSymbol {
            anchors.centerIn: parent
            text: chip.icon
            iconSize: Appearance.font.pixelSize.large
            fill: chip.on ? 1 : 0
            color: chip.sidebarOpen ? rightSidebarButton.colText
                : chip.on ? Appearance.colors.colPrimary
                : chip.dim ? Appearance.colors.colOnLayer1Inactive : Appearance.colors.colOnLayer0
        }
    }
}
