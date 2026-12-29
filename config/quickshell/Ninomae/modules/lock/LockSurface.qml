// Lock screen: a solid frame around the wallpaper, thick at the foot, and everything sits in it. In the foot: the time with
// the day and the weather, you with the password field in the middle, and what's playing. Two tabs hang into the picture
// from the frame's top: your next event on the left (when there is one), and keyboard layout, battery and power on the
// right. The frame slides in from past the screen's edges as it locks, and back out as it unlocks.
// With Blur on in Settings the wallpaper is blurred.
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
MouseArea {
    id: root
    required property LockContext context
    readonly property bool requirePasswordToPower: Config.options.lock.security.requirePasswordToPower
    readonly property color accent: root.failed ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color accentInk: root.failed ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    readonly property color frameColour: Appearance.m3colors.m3background
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool failed: context.showFailure
    readonly property bool checking: context.unlockInProgress && !context.leaving
    // The date, new each minute: the clock ticks every second while locked, and the rest only needs minutes
    readonly property date today: { DateTime.minutes; return new Date(); }
    property bool revealed: false
    property bool showPassword: false // The eye in the field. Off again whenever the field empties (cleared, Esc,
    // unlocked), so a password shown once isn't shown the next time
    // Smaller screens: the frame and all in it a size down rather than squeezed
    readonly property real k: Math.min(1, width / 1780, height / 900)
    // The frame: 0 past the screen's edges, 1 in place
    property real framed: revealed && !context.leaving ? 1 : 0
    Behavior on framed {
        NumberAnimation {
            duration: root.context.leaving ? root.context.leaveTime : 650
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.context.leaving ? Appearance.animationCurves.emphasizedAccel : Appearance.animationCurves.emphasizedDecel
        }
    }

    function forceFieldFocus() {
        passwordInput.forceActiveFocus();
    }
    function greeting() {
        const h = root.today.getHours();
        if (h < 5) return Translation.tr("Up late");
        if (h < 12) return Translation.tr("Good morning");
        if (h < 18) return Translation.tr("Good afternoon");
        return Translation.tr("Good evening");
    }
    Connections {
        target: root.context
        function onShouldReFocus() {
            root.forceFieldFocus();
        }
    }
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onPressed: mouse => root.forceFieldFocus()
    onPositionChanged: mouse => root.forceFieldFocus()
    Component.onCompleted: {
        forceFieldFocus();
        revealed = true;
    }
    Keys.onPressed: event => {
        root.context.resetClearTimer();
        if (event.key === Qt.Key_Escape) // Esc to clear
            root.context.currentText = "";
        forceFieldFocus();
    }

    // ════════════════════════ The wallpaper ════════════════════════
    Rectangle {
        anchors.fill: parent
        color: root.frameColour
    }
    readonly property bool blurred: Config.options.lock.blur.enable
    property real wallpaperScale: revealed ? 1 : Config.options.lock.blur.extraZoom // It settles as it locks
    Behavior on wallpaperScale {
        NumberAnimation {
            duration: 1200
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.standardDecel
        }
    }
    Image {
        id: wallpaper
        anchors.fill: parent
        // The wallpaper's size version for this screen's shape, as the desktop shows (WallpaperVariants)
        source: WallpaperVariants.forScreen(Config.wallpaperPath, root.width, root.height)
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.width, root.height)
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        visible: !root.blurred // The blur draws it then
        scale: root.wallpaperScale
    }
    MultiEffect {
        anchors.fill: parent
        visible: root.blurred && wallpaper.status === Image.Ready
        source: wallpaper
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 64
        blur: Math.min(1, Config.options.lock.blur.radius / 64)
        scale: root.wallpaperScale
    }

    // ════════════════════════ The frame ════════════════════════
    Item { // Its opening, onto the wallpaper
        id: opening
        readonly property real past: 32 // This far outside the screen while the frame is away
        readonly property real side: -past + (14 * root.k + past) * root.framed
        x: side
        y: side
        width: root.width - side * 2
        height: root.height - side + past - (128 * root.k + past) * root.framed
    }
    Rectangle { // One border, thick enough to reach past the screen all round
        readonly property int thick: Math.ceil(128 * root.k) + 60
        x: opening.x - thick
        y: opening.y - thick
        width: opening.width + thick * 2
        height: opening.height + thick * 2
        radius: thick + 30 * root.k
        color: "transparent"
        border { width: thick; color: root.frameColour }
    }

    // ── Top left: your next event in the week ahead (Settings → Lock: it can be left off, its name shows to anyone) ──
    FrameTab {
        id: nextUp
        readonly property real nowMs: root.today.getTime()
        readonly property real dayStart: new Date(root.today).setHours(0, 0, 0, 0)
        readonly property var event: {
            if (!Config.options.lock.nextEvent) return null;
            const until = dayStart + 8 * 86400000;
            return CalendarService.shown.filter(e => (e.allDay ? e.last >= dayStart : e.end > nowMs) && e.first < until)
                .sort((a, b) => (a.allDay ? a.first : a.start) - (b.allDay ? b.first : b.start))[0] ?? null;
        }
        readonly property bool on: !!event && (event.allDay ? event.first <= dayStart : event.start <= nowMs)
        readonly property color colour: event?.colour ?? Appearance.colors.colPrimary
        function dayWord(ms) {
            const n = Math.round((new Date(ms).setHours(0, 0, 0, 0) - dayStart) / 86400000);
            return n <= 0 ? Translation.tr("Today") : n === 1 ? Translation.tr("Tomorrow") : Qt.locale().toString(new Date(ms), "dddd");
        }
        visible: event !== null
        width: eventRow.width + 22 + 20
        Row {
            id: eventRow
            x: 22
            y: 12
            height: 28
            spacing: 12
            Rectangle {
                width: 4
                height: parent.height
                radius: 2
                color: nextUp.colour
            }
            Words {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 320)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: nextUp.event?.label ?? nextUp.event?.title ?? ""
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            Words {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    const e = nextUp.event;
                    if (!e) return "";
                    if (nextUp.on) return Translation.tr("On now");
                    return nextUp.dayWord(e.allDay ? Math.max(e.first, nextUp.dayStart) : e.start) + ", "
                        + (e.allDay ? Translation.tr("All day") : Qt.formatTime(new Date(e.start), Config.options.time.format));
                }
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colSubtext
            }
        }
    }

    // ── Top right: keyboard layout and battery, the power buttons ──
    FrameTab {
        atRight: true
        width: toolRow.width + 12 + 22
        Row {
            id: toolRow
            x: 12
            y: 2
            spacing: 3
            Repeater {
                id: statusPieces // Not "status": the wallpaper fades in on its own status
                model: [
                    { icon: "keyboard_alt", text: HyprlandXkb.currentLayoutCode, warn: false, shown: HyprlandXkb.currentLayoutCode.length > 0 },
                    { icon: Battery.icon, text: Battery.percent + "%", warn: Battery.isLowAndUnplugged, shown: Battery.available }
                ].filter(s => s.shown)
                Piece {
                    required property var modelData
                    required property int index
                    width: statusRow.width + 32
                    height: 44
                    rl: index === 0 ? 22 : 6
                    rr: index === statusPieces.count - 1 ? 22 : 6
                    tinted: modelData.warn
                    tone: Appearance.colors.colError
                    Row {
                        id: statusRow
                        anchors.centerIn: parent
                        spacing: 8
                        Glyph {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.icon
                            iconSize: 19
                            fill: 1
                            color: modelData.warn ? Appearance.colors.colError : Appearance.colors.colSubtext
                        }
                        Words {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.text
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: modelData.warn ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                        }
                    }
                }
            }
            Item { width: 8; height: 1; visible: statusPieces.count > 0 }
            PieceButton {
                width: 50; height: 44
                rl: 22
                icon: "bedtime"
                tip: Translation.tr("Sleep")
                onClicked: Session.suspend()
            }
            GuardedButton {
                icon: "restart_alt"
                tip: Translation.tr("Restart")
                targetAction: LockContext.ActionEnum.Reboot
            }
            GuardedButton {
                rr: 22
                icon: "power_settings_new"
                tip: Translation.tr("Shut down")
                targetAction: LockContext.ActionEnum.Poweroff
            }
        }
    }

    // ════════════════════════ The foot ════════════════════════
    Item {
        id: foot
        y: opening.y + opening.height
        width: root.width / root.k
        height: 128
        scale: root.k
        transformOrigin: Item.TopLeft
        // On a very wide screen its ends keep to the middle, as the bar's (Settings → Bar)
        readonly property real margin: 36 + GlobalStates.barInsetOn(root) / root.k

        // ── The time, the day and the weather ──
        Row {
            x: foot.margin
            height: parent.height
            spacing: 20
            Row { // 11:19, the colon in the accent
                id: bigTime
                readonly property string text: DateTime.timeNoAmPm
                readonly property int colon: text.indexOf(":")
                anchors.verticalCenter: parent.verticalCenter
                BigDigits { text: bigTime.colon < 0 ? bigTime.text : bigTime.text.slice(0, bigTime.colon) }
                BigDigits { visible: bigTime.colon >= 0; text: ":"; color: Appearance.colors.colPrimary }
                BigDigits { id: minutes; visible: bigTime.colon >= 0; text: bigTime.text.slice(bigTime.colon + 1) }
                Words { // AM / PM, small beside, when the clock shows it
                    visible: (Config.options.time.showAmPm ?? true) && DateTime.amPm !== ""
                    anchors.baseline: minutes.baseline
                    leftPadding: 6
                    text: DateTime.amPm
                    font.pixelSize: 20
                    color: Appearance.colors.colSubtext
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Words {
                    text: Qt.locale().toString(root.today, DateTime.monthFirst ? "dddd, MMMM d" : "dddd d MMMM")
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
                Row {
                    visible: Weather.enabled && (Weather.data.temp ?? "") !== ""
                    spacing: 7
                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Weather.data.icon ?? "cloud"
                        iconSize: 18
                        fill: 1
                        color: Appearance.colors.colPrimary
                    }
                    Words {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 210)
                        elide: Text.ElideRight
                        text: [Weather.data.temp ?? "", Weather.data.condition ?? ""].filter(x => x !== "").join(" · ")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }

        // ── You: your picture and the greeting, the field, unlock. It shakes on a wrong password ──
        Row {
            id: you
            anchors.centerIn: parent
            spacing: 3
            transform: Translate { id: shakeTranslate }
            SequentialAnimation {
                id: wrongPasswordShakeAnim
                NumberAnimation { target: shakeTranslate; property: "x"; to: -18; duration: 50 }
                NumberAnimation { target: shakeTranslate; property: "x"; to: 18; duration: 50 }
                NumberAnimation { target: shakeTranslate; property: "x"; to: -9; duration: 40 }
                NumberAnimation { target: shakeTranslate; property: "x"; to: 9; duration: 40 }
                NumberAnimation { target: shakeTranslate; property: "x"; to: 0; duration: 30 }
            }
            Connections {
                target: GlobalStates
                function onScreenUnlockFailedChanged() {
                    if (GlobalStates.screenUnlockFailed) wrongPasswordShakeAnim.restart();
                }
            }
            Piece {
                width: 250
                height: 72
                rl: 36
                Avatar {
                    x: 8
                    y: 8
                    implicitWidth: 56
                    implicitHeight: 56
                    border.width: 0
                    editable: false
                }
                Column {
                    x: 76
                    width: parent.width - x - 10
                    anchors.verticalCenter: parent.verticalCenter
                    Words { // The greeting, or what the password is for
                        readonly property bool asks: root.context.targetAction !== LockContext.ActionEnum.Unlock
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.context.targetAction === LockContext.ActionEnum.Poweroff ? Translation.tr("Password to shut down")
                            : root.context.targetAction === LockContext.ActionEnum.Reboot ? Translation.tr("Password to restart")
                            : root.greeting()
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: asks ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                    Words {
                        width: parent.width
                        elide: Text.ElideRight
                        text: SystemInfo.username
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
            Piece {
                id: field
                width: 330
                height: 72
                tinted: root.failed
                tone: root.accent
                Glyph {
                    id: lockIcon
                    x: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.context.leaving ? "lock_open" : root.failed ? "lock_reset" : "lock"
                    iconSize: 22
                    fill: 1
                    color: root.accent
                }
                StyledTextInput {
                    id: passwordInput
                    renderType: root.k < 1 ? Text.QtRendering : Text.NativeRendering
                    anchors.left: lockIcon.right
                    anchors.leftMargin: 10
                    anchors.right: fieldExtras.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    height: 26
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    enabled: !root.context.unlockInProgress
                    opacity: root.checking ? 0.45 : 1 // Dims while it's being checked
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.letterSpacing: root.showPassword ? 0 : 3
                    // Dots are drawn by PasswordChars when material shapes are on
                    readonly property bool materialShapeChars: Config.options.lock.materialShapeChars
                    color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, materialShapeChars && !root.showPassword ? 1 : 0)
                    onTextChanged: root.context.currentText = text
                    onAccepted: root.context.tryUnlock()
                    Keys.onPressed: event => root.context.resetClearTimer()
                    Connections {
                        target: root.context
                        function onCurrentTextChanged() {
                            passwordInput.text = root.context.currentText;
                            if (root.context.currentText === "") root.showPassword = false;
                        }
                    }
                    Words {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: passwordInput.text.length === 0
                        text: root.failed ? Translation.tr("Wrong password, try again")
                            : root.checking ? Translation.tr("Checking…")
                            : root.context.fingerprintsConfigured ? Translation.tr("Password or fingerprint")
                            : Translation.tr("Password")
                        color: root.failed ? Appearance.colors.colError : Appearance.colors.colSubtext
                        font.pixelSize: Appearance.font.pixelSize.normal
                    }
                    Loader {
                        active: passwordInput.materialShapeChars && !root.showPassword
                        anchors.fill: parent
                        sourceComponent: PasswordChars {
                            length: root.context.currentText.length
                        }
                    }
                }
                Row { // Caps Lock, when it's on, and show/hide
                    id: fieldExtras
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Rectangle {
                        visible: CapsLock.capsLockActive
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 15
                        color: ColorUtils.transparentize(Appearance.colors.colError, 0.82)
                        Glyph {
                            anchors.centerIn: parent
                            text: "keyboard_capslock"
                            iconSize: 17
                            color: Appearance.colors.colError
                        }
                        StyledToolTip { text: Translation.tr("Caps Lock is on") }
                    }
                    RippleButton {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: 34
                        implicitHeight: 34
                        buttonRadius: 17
                        focusPolicy: Qt.NoFocus
                        colBackground: "transparent"
                        colBackgroundHover: Appearance.ink(0.08)
                        onClicked: {
                            root.showPassword = !root.showPassword;
                            root.forceFieldFocus();
                        }
                        StyledToolTip { text: root.showPassword ? Translation.tr("Hide password") : Translation.tr("Show password") }
                        contentItem: Glyph {
                            horizontalAlignment: Text.AlignHCenter
                            text: root.showPassword ? "visibility_off" : "visibility"
                            iconSize: 19
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
            PieceButton { // Unlock, or what the password is for
                width: 84; height: 72
                rr: 36
                solid: true
                tone: root.accent
                toneInk: root.accentInk
                iconSize: 28
                spinning: root.checking
                enabled: !root.context.unlockInProgress
                dims: false
                icon: root.checking ? "progress_activity"
                    : root.context.targetAction === LockContext.ActionEnum.Poweroff ? "power_settings_new"
                    : root.context.targetAction === LockContext.ActionEnum.Reboot ? "restart_alt"
                    : "arrow_forward"
                tip: root.context.targetAction === LockContext.ActionEnum.Poweroff ? Translation.tr("Shut down")
                    : root.context.targetAction === LockContext.ActionEnum.Reboot ? Translation.tr("Restart")
                    : Translation.tr("Unlock")
                onClicked: root.context.tryUnlock()
            }
        }

        // ── What's playing: the cover, its title over a seek line, and its buttons ──
        Row {
            id: music
            readonly property string artPath: CoverArt.coverFor(root.player)
            readonly property bool canSeek: (root.player?.canSeek ?? false) && timing.hasLength
            readonly property real progress: timing.hasLength ? Math.min(1, timing.position / timing.length) : 0
            visible: root.player !== null
            anchors { right: parent.right; rightMargin: foot.margin; verticalCenter: parent.verticalCenter }
            spacing: 3
            Piece {
                width: 280
                height: 72
                rl: 22
                TrackTiming { id: timing; player: root.player }
                Rectangle {
                    x: 8
                    y: 8
                    width: 56
                    height: 56
                    radius: 15
                    color: Appearance.colors.colLayer4
                    Glyph {
                        anchors.centerIn: parent
                        visible: music.artPath === ""
                        text: "music_note"
                        iconSize: 28
                        color: Appearance.colors.colOnLayer4
                    }
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        visible: music.artPath !== ""
                        StyledImage {
                            anchors.fill: parent
                            source: music.artPath
                            fillMode: Image.PreserveAspectCrop
                            cache: false
                            sourceSize: Qt.size(112, 112)
                        }
                    }
                }
                Column {
                    x: 76
                    y: timing.hasLength ? 9 : 16
                    width: parent.width - x - 14
                    Words {
                        width: parent.width
                        text: StringUtils.cleanMusicTitle(root.player?.trackTitle, root.player?.trackArtist) || Translation.tr("Unknown title")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    Words {
                        width: parent.width
                        text: root.player?.trackArtist ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                }
                Rectangle { // Clicked, it seeks there (when the player can)
                    visible: timing.hasLength
                    x: 76
                    y: 57
                    width: parent.width - x - 16
                    height: 4
                    radius: 2
                    color: Appearance.ink(0.14)
                    Rectangle {
                        width: parent.width * music.progress
                        height: parent.height
                        radius: 2
                        color: Appearance.colors.colPrimary
                    }
                    MouseArea {
                        anchors { fill: parent; topMargin: -7; bottomMargin: -9 }
                        enabled: music.canSeek
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            root.player.position = timing.length * Math.max(0, Math.min(1, mouse.x / width));
                            root.forceFieldFocus();
                        }
                    }
                }
            }
            PieceButton {
                width: 50; height: 72
                icon: "skip_previous"
                enabled: root.player?.canGoPrevious ?? false
                onClicked: root.player?.previous()
            }
            PieceButton {
                width: 58; height: 72
                solid: true
                icon: (root.player?.isPlaying ?? false) ? "pause" : "play_arrow"
                onClicked: root.player?.togglePlaying()
            }
            PieceButton {
                width: 54; height: 72
                rr: 22
                icon: "skip_next"
                enabled: root.player?.canGoNext ?? false
                onClicked: root.player?.next()
            }
        }
    }

    // ════════════════════════ Components ════════════════════════
    // Native rendering is sharpest, but breaks up when it's scaled
    component Words: StyledText { renderType: root.k < 1 ? Text.QtRendering : Text.NativeRendering }
    component Glyph: MaterialSymbol { renderType: fill !== 0 || root.k < 1 ? Text.CurveRendering : Text.NativeRendering }
    component BigDigits: Words {
        font.family: Appearance.font.family.numbers
        font.variableAxes: Appearance.font.variableAxes.numbersLight
        font.pixelSize: 88
        color: Appearance.colors.colOnLayer0
    }
    // A tab filling a top corner of the opening, with the frame's curves where it meets the edges
    component FrameTab: Rectangle {
        id: tab
        property bool atRight: false
        x: atRight ? opening.x + opening.width - width + 1 : opening.x - 1
        y: opening.y - 1
        height: 58
        bottomLeftRadius: atRight ? 26 : 0
        bottomRightRadius: atRight ? 0 : 26
        color: root.frameColour
        scale: root.k
        transformOrigin: atRight ? Item.TopRight : Item.TopLeft
        RoundCorner { // Beside it, along the top
            x: tab.atRight ? -width : tab.width
            implicitSize: 26
            color: root.frameColour
            corner: tab.atRight ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft
        }
        RoundCorner { // Under it, along the side
            x: tab.atRight ? tab.width - width : 0
            y: tab.height
            implicitSize: 26
            color: root.frameColour
            corner: tab.atRight ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft
        }
    }
    // A flat piece, as the bar's and the drawers': joined ones sit 3 px apart, the outer ends round
    component Piece: Rectangle {
        property bool tinted: false
        property bool solid: false
        property bool hovered: false
        property color tone: Appearance.colors.colPrimary
        property real rl: 6
        property real rr: 6
        topLeftRadius: rl
        bottomLeftRadius: rl
        topRightRadius: rr
        bottomRightRadius: rr
        color: solid ? (hovered ? Qt.lighter(tone, 1.06) : tone)
            : tinted ? ColorUtils.transparentize(tone, hovered ? 0.72 : 0.79)
            : Appearance.ink(hovered ? 0.11 : 0.065)
        border { width: solid ? 0 : 1; color: tinted ? ColorUtils.transparentize(tone, 0.7) : Appearance.ink(0.09) }
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    // A piece you can press, with an icon and a tooltip. Typing goes on in the field after
    component PieceButton: MouseArea {
        id: pieceButton
        property string icon
        property string tip
        property bool tinted: false
        property bool solid: false
        property bool danger: false // Red while pointed at (shut down)
        property bool spinning: false
        property bool dims: true // While it can't be pressed
        property color tone: Appearance.colors.colPrimary
        property color toneInk: Appearance.colors.colOnPrimary
        property real rl: 6
        property real rr: 6
        property int iconSize: 22
        readonly property bool warns: danger && containsMouse && !tinted
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        opacity: enabled || !dims ? 1 : Appearance.fadeOff
        onReleased: root.forceFieldFocus()
        Piece {
            anchors.fill: parent
            solid: pieceButton.solid
            tinted: pieceButton.tinted || pieceButton.warns
            hovered: pieceButton.containsMouse && pieceButton.enabled
            tone: pieceButton.warns ? Appearance.colors.colError : pieceButton.tone
            rl: pieceButton.rl
            rr: pieceButton.rr
        }
        Glyph {
            id: pieceIcon
            anchors.centerIn: parent
            text: pieceButton.icon
            iconSize: pieceButton.iconSize
            fill: 1
            color: pieceButton.solid ? pieceButton.toneInk : pieceButton.warns ? Appearance.colors.colError
                : pieceButton.tinted ? pieceButton.tone : Appearance.colors.colOnLayer0
            RotationAnimation {
                target: pieceIcon
                running: pieceButton.spinning
                from: 0; to: 360
                duration: 900
                loops: Animation.Infinite
                onStopped: pieceIcon.rotation = 0
            }
        }
        StyledToolTip {
            text: pieceButton.tip
            extraVisibleCondition: pieceButton.containsMouse && pieceButton.tip !== ""
        }
    }
    // Shut down / restart: asks for the password first when the setting is on, lit while it waits for it
    component GuardedButton: PieceButton {
        id: guardedButton
        required property var targetAction
        width: 50
        height: 44
        danger: targetAction === LockContext.ActionEnum.Poweroff
        tinted: root.context.targetAction === guardedButton.targetAction
        onClicked: {
            if (!root.requirePasswordToPower) {
                root.context.unlocked(guardedButton.targetAction);
                return;
            }
            if (root.context.targetAction === guardedButton.targetAction) {
                root.context.resetTargetAction();
            } else {
                root.context.targetAction = guardedButton.targetAction;
                root.context.shouldReFocus();
            }
        }
    }
}
