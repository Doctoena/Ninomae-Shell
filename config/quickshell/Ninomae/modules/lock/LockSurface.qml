// Lock screen: one dark glass panel on the right, as the shell's windows are. At its top a well with the time, and
// rimmed rows along its foot: the day and the weather, your next event, what's playing (each only when there is one). Under
// the well a lit drawer that you rise out of, with the greeting and the password field (show/hide, Caps Lock, a
// spinner while checking, red after a wrong password). Keyboard layout, battery and the power buttons along its foot.
// Only what's behind the panel is blurred. With Blur on in Settings the whole wallpaper is.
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
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool failed: context.showFailure
    readonly property bool checking: context.unlockInProgress
    // The date, new each minute: the clock ticks every second while locked, and the rows only need minutes
    readonly property date today: { DateTime.minutes; return new Date(); }
    property bool revealed: false
    property bool showPassword: false // The eye in the field. Off again whenever the field empties (cleared, Esc,
    // unlocked), so a password shown once isn't shown the next time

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

    // ════════════════════════ Background ════════════════════════
    Rectangle {
        anchors.fill: parent
        color: Appearance.m3colors.m3background
    }
    // The wallpaper, settling from a slight zoom as it locks. Blur on: all of it through the blur. Off: drawn as it
    // is, and the blur shows only through the panel's shape (frostMask)
    readonly property bool blurred: Config.options.lock.blur.enable
    property real wallpaperScale: revealed ? 1 : Config.options.lock.blur.extraZoom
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
        scale: root.wallpaperScale
    }
    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 64
        blur: root.blurred ? Math.min(1, Config.options.lock.blur.radius / 64) : 1
        maskEnabled: !root.blurred
        maskSource: frostMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
        opacity: wallpaper.status === Image.Ready ? (root.blurred ? 1 : panel.opacity) : 0
        scale: root.wallpaperScale
    }
    Item { // The panel's shape, where the frost shows
        id: frostMask
        anchors.fill: parent
        layer.enabled: !root.blurred
        visible: false
        Rectangle {
            x: panel.x
            y: panel.y
            width: panel.width
            height: panel.height
            radius: panel.radius
            scale: panel.scale
            transformOrigin: panel.transformOrigin
            transform: Translate { x: slideIn.x }
            color: "white"
        }
    }
    Rectangle { // A light shade at the top, a deeper one at the foot
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.85) }
            GradientStop { position: 0.35; color: "transparent" }
            GradientStop { position: 0.7; color: "transparent" }
            GradientStop { position: 1.0; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.55) }
        }
    }

    // ════════════════════════ The panel ════════════════════════
    Rectangle {
        id: panel
        // Shorter screens: the whole panel a size down rather than squeezed
        readonly property real designHeight: 990
        scale: Math.min(1, (root.height - 64) / designHeight)
        transformOrigin: Item.TopRight
        anchors.right: parent.right
        anchors.rightMargin: 32
        y: 32
        width: 480
        height: (root.height - 64) / scale
        radius: 40
        color: Appearance.colors.colWindowGlass
        border { width: 1; color: Appearance.ink(0.1) }
        opacity: root.revealed ? 1 : 0
        transform: Translate {
            id: slideIn
            x: root.revealed ? 0 : 48
            Behavior on x {
                animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
            }
        }
        Behavior on opacity {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 120; rightMargin: 120 }
            strength: 0.6
        }

        // ── The well: the time, then the rows ──
        Rectangle {
            x: 14
            y: 14
            width: parent.width - 28
            height: drawer.y - 70 - y // Down to the drawer, leaving room for your picture rising out of it
            radius: 28
            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
            border { width: 1; color: Appearance.ink(0.08) }
            Row { // 11:19, the colon in the accent
                id: bigTime
                readonly property string text: DateTime.timeNoAmPm
                readonly property int colon: text.indexOf(":")
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(14, (rows.y - height) / 2 + 10) // Centred over the rows, whichever there are
                BigDigits { text: bigTime.colon < 0 ? bigTime.text : bigTime.text.slice(0, bigTime.colon) }
                BigDigits { visible: bigTime.colon >= 0; text: ":"; color: Appearance.colors.colPrimary }
                BigDigits { visible: bigTime.colon >= 0; text: bigTime.text.slice(bigTime.colon + 1) }
                StyledText { // AM / PM, small beside, when the clock shows it
                    visible: (Config.options.time.showAmPm ?? true) && DateTime.amPm !== ""
                    anchors.baseline: parent.children[0].baseline
                    leftPadding: 8
                    text: DateTime.amPm
                    font.family: Appearance.font.family.title
                    font.pixelSize: 26
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colSubtext
                }
            }
            Column {
                id: rows
                x: 10
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                width: parent.width - 20
                spacing: 6

                // The day and the weather
                Seg {
                    width: parent.width
                    height: 76
                    rl: 18; rr: 18
                    Column {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        StyledText {
                            text: Qt.locale().toString(root.today, "dddd")
                            font.family: Appearance.font.family.title
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            text: Qt.locale().toString(root.today, DateTime.monthFirst ? "MMMM d" : "d MMMM")
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                    }
                    Column {
                        visible: Weather.enabled && (Weather.data.temp ?? "") !== ""
                        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        Row {
                            anchors.right: parent.right
                            spacing: 6
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Weather.data.icon ?? "cloud"
                                iconSize: 20
                                fill: 1
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                text: Weather.data.temp ?? ""
                                font.pixelSize: 22
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                        }
                        StyledText {
                            anchors.right: parent.right
                            text: [Weather.data.condition ?? "", (Weather.data.low ?? "") !== "" ? Translation.tr("low %1").arg(Weather.data.low) : ""]
                                .filter(x => x !== "").join(" · ")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }

                // Your next event in the week ahead (Settings → Lock: it can be left off, its name shows to anyone)
                Seg {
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
                    width: parent.width
                    height: 76
                    rl: 18; rr: 18
                    Rectangle {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 34
                        radius: 2
                        color: nextUp.colour
                    }
                    Column {
                        x: 34
                        width: parent.width - x - whenCol.width - 30
                        anchors.verticalCenter: parent.verticalCenter
                        StyledText {
                            text: nextUp.on ? Translation.tr("On now") : Translation.tr("Next up")
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            font.weight: Font.DemiBold
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: 1.4
                            color: nextUp.colour
                        }
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: nextUp.event?.label ?? nextUp.event?.title ?? ""
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                    }
                    Column {
                        id: whenCol
                        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        StyledText {
                            anchors.right: parent.right
                            text: !nextUp.event ? "" : nextUp.dayWord(nextUp.event.allDay ? Math.max(nextUp.event.first, nextUp.dayStart) : nextUp.event.start)
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            anchors.right: parent.right
                            text: !nextUp.event ? "" : nextUp.event.allDay ? Translation.tr("All day")
                                : Qt.formatTime(new Date(nextUp.event.start), Config.options.time.format)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }

                // What's playing: the cover, its title, the controls joined on the right, a seek line along the foot
                Seg {
                    id: music
                    visible: root.player !== null
                    readonly property string artPath: CoverArt.coverFor(root.player)
                    readonly property bool canSeek: (root.player?.canSeek ?? false) && timing.hasLength
                    readonly property real progress: timing.hasLength ? Math.min(1, timing.position / timing.length) : 0
                    width: parent.width
                    height: 150
                    rl: 18; rr: 18
                    TrackTiming { id: timing; player: root.player }
                    Rectangle {
                        x: 14
                        y: 14
                        width: 76
                        height: 76
                        radius: 14
                        color: Appearance.colors.colLayer4
                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: music.artPath === ""
                            text: "music_note"
                            iconSize: 34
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
                                sourceSize: Qt.size(152, 152)
                            }
                        }
                    }
                    Column {
                        x: 104
                        y: 16
                        width: parent.width - x - 16
                        spacing: 2
                        StyledText {
                            width: parent.width
                            text: StringUtils.cleanMusicTitle(root.player?.trackTitle, root.player?.trackArtist) || Translation.tr("Unknown title")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            width: parent.width
                            text: root.player?.trackArtist ?? ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                    }
                    Row { // Previous | play | next, joined segments, play lit
                        anchors { right: parent.right; rightMargin: 14 }
                        y: 54
                        spacing: 3
                        SegButton {
                            width: 36; height: 36
                            rl: 18
                            icon: "skip_previous"
                            iconSize: 20
                            enabled: root.player?.canGoPrevious ?? false
                            onClicked: root.player?.previous()
                        }
                        SegButton {
                            width: 46; height: 36
                            lit: true
                            icon: (root.player?.isPlaying ?? false) ? "pause" : "play_arrow"
                            iconSize: 20
                            onClicked: root.player?.togglePlaying()
                        }
                        SegButton {
                            width: 36; height: 36
                            rr: 18
                            icon: "skip_next"
                            iconSize: 20
                            enabled: root.player?.canGoNext ?? false
                            onClicked: root.player?.next()
                        }
                    }
                    Item { // The seek line, the times under its ends. Clicked, it seeks there (when the player can)
                        visible: timing.hasLength
                        x: 14
                        y: 108
                        width: parent.width - 28
                        height: 26
                        Rectangle {
                            width: parent.width
                            height: 4
                            radius: 2
                            color: Appearance.ink(0.12)
                            Rectangle {
                                width: parent.width * music.progress
                                height: parent.height
                                radius: 2
                                color: Appearance.colors.colPrimary
                            }
                            Rectangle {
                                x: parent.width * music.progress - width / 2
                                y: -3
                                width: 10
                                height: 10
                                radius: 5
                                color: Appearance.colors.colPrimary
                            }
                        }
                        StyledText {
                            y: 9
                            text: StringUtils.friendlyTimeForSeconds(timing.position)
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            y: 9
                            anchors.right: parent.right
                            text: StringUtils.friendlyTimeForSeconds(timing.length)
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtext
                        }
                        MouseArea {
                            anchors { fill: parent; topMargin: -8; bottomMargin: 12 }
                            enabled: music.canSeek
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                root.player.position = timing.length * Math.max(0, Math.min(1, mouse.x / width));
                                root.forceFieldFocus();
                            }
                        }
                    }
                }
            }
        }

        // ── You: the lit drawer you rise out of, the greeting and the field. It shakes on a wrong password ──
        Item {
            anchors.fill: parent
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
            // The drawer: the accent from the top, a brighter rim, a round bump in its top for your picture
            Item {
                id: drawer
                readonly property real bump: 66
                readonly property real rise: 44
                readonly property color fill: ColorUtils.transparentize(root.accent, 0.72)
                readonly property color rim: ColorUtils.transparentize(root.accent, 0.55)
                x: 14
                y: parent.height - height - 14
                width: parent.width - 28
                height: 300
                Rectangle {
                    anchors.fill: parent
                    radius: 32
                    border { width: 1; color: drawer.rim }
                    gradient: Gradient {
                        GradientStop { position: 0; color: drawer.fill }
                        GradientStop { position: 0.55; color: ColorUtils.transparentize(root.accent, 0.92) }
                        GradientStop { position: 1; color: Appearance.ink(0.04) }
                    }
                }
                Item {
                    x: parent.width / 2 - drawer.bump
                    y: -drawer.rise
                    width: drawer.bump * 2
                    height: drawer.rise + 1
                    clip: true
                    Rectangle {
                        width: drawer.bump * 2
                        height: width
                        radius: drawer.bump
                        color: drawer.fill
                        border { width: 1; color: drawer.rim }
                    }
                }
                Rectangle { // No rim where the bump meets the card
                    x: parent.width / 2 - drawer.bump + 1
                    y: -1
                    width: drawer.bump * 2 - 2
                    height: 2
                    color: drawer.fill
                }
            }
            Rectangle { // Your picture or initial in a fine ring, red after a wrong password
                id: face
                anchors.horizontalCenter: parent.horizontalCenter
                y: drawer.y - drawer.rise
                width: 114
                height: 114
                radius: width / 2
                color: "transparent"
                border { width: 2; color: root.accent }
                Avatar {
                    anchors.centerIn: parent
                    implicitWidth: 96
                    implicitHeight: 96
                    border.width: 0
                    editable: false
                }
            }
            StyledText { // The greeting, or what the password is for, or that it was wrong
                anchors.horizontalCenter: parent.horizontalCenter
                y: face.y + 120
                width: Math.min(implicitWidth, parent.width - 72)
                elide: Text.ElideRight
                text: root.failed ? Translation.tr("Incorrect password")
                    : root.context.targetAction === LockContext.ActionEnum.Poweroff ? Translation.tr("Password to shut down")
                    : root.context.targetAction === LockContext.ActionEnum.Reboot ? Translation.tr("Password to restart")
                    : `${root.greeting()}, ${SystemInfo.username}`
                font.family: Appearance.font.family.title
                font.pixelSize: 22
                font.weight: Font.DemiBold
                color: root.failed ? Appearance.colors.colError
                    : root.context.targetAction !== LockContext.ActionEnum.Unlock ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
            }

            // The field: a rimmed capsule, its rim lit while you type, the accent disc to unlock
            Rectangle {
                id: field
                anchors.horizontalCenter: parent.horizontalCenter
                y: face.y + 164
                width: parent.width - 72
                height: 56
                radius: 28
                color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.3)
                border {
                    width: 1.5
                    color: ColorUtils.transparentize(root.accent, passwordInput.activeFocus || root.failed ? 0.35 : 0.7)
                }
                MaterialSymbol {
                    id: lockIcon
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.failed ? "lock_reset" : "lock"
                    iconSize: 20
                    fill: 1
                    color: root.accent
                }
                StyledTextInput {
                    id: passwordInput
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
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: passwordInput.text.length === 0
                        text: root.failed ? Translation.tr("Try again")
                            : root.context.unlockInProgress ? Translation.tr("Checking…")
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
                    anchors.right: unlockButton.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Rectangle {
                        visible: CapsLock.capsLockActive
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 15
                        color: ColorUtils.transparentize(Appearance.colors.colError, 0.82)
                        MaterialSymbol {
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
                        contentItem: MaterialSymbol {
                            horizontalAlignment: Text.AlignHCenter
                            text: root.showPassword ? "visibility_off" : "visibility"
                            iconSize: 19
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                RippleButton {
                    id: unlockButton
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 44
                    implicitHeight: 44
                    buttonRadius: 22
                    enabled: !root.context.unlockInProgress
                    colBackground: root.failed ? Appearance.colors.colError : Appearance.colors.colPrimary
                    colBackgroundHover: root.failed ? Appearance.colors.colError : Appearance.colors.colPrimaryHover
                    colRipple: Appearance.colors.colPrimaryActive
                    onClicked: root.context.tryUnlock()
                    StyledToolTip {
                        text: root.context.targetAction === LockContext.ActionEnum.Poweroff ? Translation.tr("Shut down")
                            : root.context.targetAction === LockContext.ActionEnum.Reboot ? Translation.tr("Restart")
                            : Translation.tr("Unlock")
                    }
                    contentItem: MaterialSymbol {
                        id: unlockIcon
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        iconSize: 21
                        fill: 1
                        RotationAnimation { // Checking: a spinner turns in the button
                            target: unlockIcon
                            running: root.checking
                            from: 0; to: 360
                            duration: 900
                            loops: Animation.Infinite
                            onStopped: unlockIcon.rotation = 0
                        }
                        text: root.checking ? "progress_activity"
                            : root.context.targetAction === LockContext.ActionEnum.Poweroff ? "power_settings_new"
                            : root.context.targetAction === LockContext.ActionEnum.Reboot ? "restart_alt"
                            : "arrow_forward"
                        color: root.failed ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
                    }
                }
            }
            StyledText {
                visible: root.context.fingerprintsConfigured
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: field.bottom
                anchors.topMargin: 10
                text: Translation.tr("Or touch the fingerprint sensor")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }

        // ── Along the foot: keyboard layout and battery, the power buttons ──
        Row {
            x: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            spacing: 3
            Repeater {
                id: statusPieces // Not "status": the wallpaper fades in on its own status
                model: [
                    { icon: "keyboard_alt", text: HyprlandXkb.currentLayoutCode, warn: false, shown: HyprlandXkb.currentLayoutCode.length > 0 },
                    { icon: Battery.icon, text: Battery.percent + "%", warn: Battery.isLowAndUnplugged, shown: Battery.available }
                ].filter(s => s.shown)
                Seg {
                    required property var modelData
                    required property int index
                    readonly property color ink: modelData.warn ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                    width: statusText.implicitWidth + 50
                    height: 34
                    rl: index === 0 ? 17 : 8
                    rr: index === statusPieces.count - 1 ? 17 : 8
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.icon
                            iconSize: 16
                            fill: 1
                            color: modelData.warn ? Appearance.colors.colError : Appearance.colors.colPrimary
                        }
                        StyledText {
                            id: statusText
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.text
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: parent.parent.ink
                        }
                    }
                }
            }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            spacing: 3
            SegButton {
                width: 40; height: 34
                rl: 17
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
                rr: 17
                icon: "power_settings_new"
                tip: Translation.tr("Shut down")
                targetAction: LockContext.ActionEnum.Poweroff
            }
        }
    }

    // ════════════════════════ Components ════════════════════════
    component BigDigits: StyledText {
        font.family: Appearance.font.family.expressive
        font.pixelSize: 176
        font.weight: Font.DemiBold
        color: Appearance.colors.colOnLayer0
    }
    // A rimmed piece, as the bar's segments and the calendar's rows: joined ones sit 3 px apart, outer ends round
    component Seg: Rectangle {
        property bool lit: false
        property bool hovered: false
        property bool danger: false // Red while pointed at (shut down)
        property real rl: 8
        property real rr: 8
        topLeftRadius: rl
        bottomLeftRadius: rl
        topRightRadius: rr
        bottomRightRadius: rr
        color: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, hovered ? 0.7 : 0.78)
            : danger && hovered ? ColorUtils.transparentize(Appearance.colors.colError, 0.75)
            : Appearance.ink(hovered ? 0.1 : 0.05)
        border { width: 1; color: lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) : Appearance.ink(0.09) }
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    // A segment you can press: an icon, a tooltip, lit when it's on. Typing goes on in the field after
    component SegButton: MouseArea {
        id: segButton
        property string icon
        property string tip
        property bool lit: false
        property bool danger: false
        property real rl: 8
        property real rr: 8
        property int iconSize: 17
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        opacity: enabled ? 1 : Appearance.fadeOff
        onReleased: root.forceFieldFocus()
        Seg {
            anchors.fill: parent
            lit: segButton.lit
            hovered: segButton.containsMouse
            rl: segButton.rl
            rr: segButton.rr
            danger: segButton.danger
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: segButton.icon
            iconSize: segButton.iconSize
            fill: 1
            color: segButton.danger && segButton.containsMouse && !segButton.lit ? Appearance.colors.colError : Appearance.colors.colOnLayer0
        }
        StyledToolTip {
            text: segButton.tip
            extraVisibleCondition: segButton.containsMouse && segButton.tip !== ""
        }
    }
    // Shut down / restart: asks for the password first when the setting is on, lit while it waits for it
    component GuardedButton: SegButton {
        id: guardedButton
        required property var targetAction
        width: 40
        height: 34
        danger: targetAction === LockContext.ActionEnum.Poweroff
        lit: root.context.targetAction === guardedButton.targetAction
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
