// Lock screen (K4a): the wallpaper sharp, and along the foot three frosted glass pieces joined by small inner corners:
// the time with the day and weather, what's playing washed in its cover's colour (only while something plays), and
// you with the password (a lit field, a round accent Unlock, show/hide, Caps Lock, a spinner while checking, red after
// a wrong password). Only what's behind the pieces is blurred; with Blur on in Settings the whole wallpaper is.
// Keyboard layout, battery, weather and the power buttons are one glass strip in the top right.
import QtQuick
import QtQuick.Effects
import Quickshell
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
    readonly property color glass: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.5)
    readonly property color glassHover: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.9)
    readonly property color edge: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.86)
    readonly property int outerRadius: 44 // The dock's outer corners; where pieces join, a small one
    readonly property int innerRadius: 14
    readonly property bool playing: MprisController.activePlayer !== null
    readonly property bool failed: context.showFailure
    readonly property bool checking: context.unlockInProgress
    property bool revealed: false
    property bool showPassword: false // The eye in the field. Off again whenever the field empties (cleared, Esc,
    // unlocked), so a password shown once isn't shown the next time

    function forceFieldFocus() {
        passwordInput.forceActiveFocus();
    }
    function greeting() {
        const h = DateTime.clock.date.getHours();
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
    // is, and the blur shows only through the pieces' shapes (frostMask)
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
        opacity: wallpaper.status === Image.Ready ? (root.blurred ? 1 : dock.opacity) : 0
        scale: root.wallpaperScale
    }
    Item { // The pieces' shapes, where the frost shows (as the dock places them)
        id: frostMask
        anchors.fill: parent
        layer.enabled: !root.blurred
        visible: false
        Item {
            x: dock.x
            y: dock.y
            width: dock.width
            height: dock.height
            scale: dock.scale
            transformOrigin: dock.transformOrigin
            Repeater {
                model: [timePiece, playerPiece, youPiece]
                Rectangle {
                    required property Item modelData
                    visible: modelData.visible
                    x: modelData.x + (modelData === youPiece ? shakeTranslate.x : 0) // The frost shakes with it
                    width: modelData.width
                    height: modelData.height
                    topLeftRadius: modelData.topLeftRadius
                    bottomLeftRadius: modelData.bottomLeftRadius
                    topRightRadius: modelData.topRightRadius
                    bottomRightRadius: modelData.bottomRightRadius
                    color: "white"
                }
            }
        }
    }
    Rectangle { // A light shade at the top for the strip, a deeper one at the foot under the pieces
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.85) }
            GradientStop { position: 0.35; color: "transparent" }
            GradientStop { position: 0.7; color: "transparent" }
            GradientStop { position: 1.0; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.55) }
        }
    }

    // ════════════════════════ Top right: status and power, one strip ════════════════════════
    GlassPiece {
        anchors.right: parent.right
        anchors.rightMargin: 28
        y: root.revealed ? 28 : -60
        radius: height / 2
        height: 48
        width: statusRow.implicitWidth + 16
        Behavior on y {
            animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
        }
        Row {
            id: statusRow
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            Repeater {
                // Keyboard layout, battery, weather: whichever there are, dots between
                model: [
                    { icon: "keyboard_alt", text: HyprlandXkb.currentLayoutCode, warn: false, shown: HyprlandXkb.currentLayoutCode.length > 0 },
                    { icon: Battery.icon, text: Battery.percent + "%", warn: Battery.isLowAndUnplugged, shown: Battery.available },
                    { icon: Weather.data.icon ?? "cloud", text: Weather.data.temp ?? "", warn: false, shown: Weather.enabled && (Weather.data.temp ?? "") !== "" }
                ].filter(s => s.shown)
                Row {
                    required property var modelData
                    required property int index
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12
                    Rectangle {
                        visible: parent.index > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4; height: 4; radius: 2
                        color: Appearance.ink(0.3)
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.icon
                            fill: 1
                            iconSize: 19
                            color: modelData.warn ? Appearance.colors.colError : Appearance.colors.colPrimary
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.text
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: modelData.warn ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                        }
                    }
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1; height: 24
                color: Appearance.ink(0.14)
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                RoundButton {
                    iconName: "dark_mode"
                    tip: Translation.tr("Sleep")
                    onClicked: Session.suspend()
                }
                GuardedRoundButton {
                    iconName: "restart_alt"
                    tip: Translation.tr("Restart")
                    targetAction: LockContext.ActionEnum.Reboot
                }
                GuardedRoundButton {
                    iconName: "power_settings_new"
                    tip: Translation.tr("Shut down")
                    targetAction: LockContext.ActionEnum.Poweroff
                }
            }
            Item { width: 1; height: 1 }
        }
    }

    // ════════════════════════ The foot: three joined pieces ════════════════════════
    Row {
        id: dock
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height - height - 32 + (root.revealed ? 0 : 40)
        opacity: root.revealed ? 1 : 0
        spacing: 8
        // Narrower screens: the whole dock a size down rather than squeezed
        scale: Math.min(1, (root.width - 48) / implicitWidth)
        transformOrigin: Item.Bottom
        Behavior on y {
            animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
        }
        Behavior on opacity {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        // ── The time, the day and the weather ──
        GlassPiece {
            id: timePiece
            width: Math.max(400, timeRow.implicitWidth + 96)
            height: 150
            topLeftRadius: root.outerRadius
            bottomLeftRadius: root.outerRadius
            topRightRadius: root.innerRadius
            bottomRightRadius: root.innerRadius
            Row {
                id: timeRow
                anchors.centerIn: parent
                spacing: 22
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: DateTime.time
                    color: Appearance.colors.colOnLayer0
                    font.family: Appearance.font.family.expressive
                    font.pixelSize: 104
                    font.weight: Font.DemiBold
                    font.letterSpacing: -4
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    StyledText {
                        text: Qt.locale().toString(DateTime.clock.date, "dddd")
                        font.family: Appearance.font.family.title
                        font.pixelSize: 24
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        text: Qt.locale().toString(DateTime.clock.date, "MMMM d")
                        font.pixelSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colSubtext
                    }
                    Row {
                        visible: Weather.enabled && (Weather.data.temp ?? "") !== ""
                        topPadding: 4
                        spacing: 5
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.data.icon ?? "cloud"
                            iconSize: 17
                            fill: 1
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (Weather.data.condition ?? "") !== "" ? `${Weather.data.temp} · ${Weather.data.condition}` : Weather.data.temp
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
        }

        // ── What's playing (only while something plays), washed in its cover's colour ──
        GlassPiece {
            id: playerPiece
            visible: root.playing
            width: playerRow.implicitWidth + 80
            height: 150
            radius: root.innerRadius
            readonly property MprisPlayer player: MprisController.activePlayer
            readonly property string artPath: CoverArt.coverFor(player)
            TrackTiming { id: timing; player: playerPiece.player }
            ColorQuantizer {
                id: coverColours
                source: playerPiece.artPath
                depth: 0 // One colour: the cover's average
                rescaleSize: 16
            }
            readonly property color tint: artPath !== "" && coverColours.colors.length > 0 ? coverColours.colors[0] : Appearance.colors.colPrimary
            Rectangle { // The wash: the cover's colour from the left, gone by the right
                anchors.fill: parent
                anchors.margins: 1
                radius: root.innerRadius - 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: ColorUtils.transparentize(playerPiece.tint, 0.78) }
                    GradientStop { position: 0.6; color: ColorUtils.transparentize(playerPiece.tint, 0.95) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            Halo {
                colour: playerPiece.tint
                strength: 0.55
                reach: 72
                centreX: playerRow.x + cover.x + cover.width / 2
                centreY: playerPiece.height / 2
            }
            Row {
                id: playerRow
                anchors.centerIn: parent
                spacing: 20
                Rectangle {
                    id: cover
                    anchors.verticalCenter: parent.verticalCenter
                    width: 92
                    height: 92
                    radius: 22
                    color: Appearance.colors.colLayer4
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: playerPiece.artPath === ""
                        text: "music_note"
                        iconSize: 40
                        color: Appearance.colors.colOnLayer4
                    }
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        visible: playerPiece.artPath !== ""
                        StyledImage {
                            anchors.fill: parent
                            source: playerPiece.artPath
                            fillMode: Image.PreserveAspectCrop
                            cache: false
                            sourceSize: Qt.size(184, 184)
                        }
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 300
                    spacing: 4
                    StyledText {
                        width: parent.width
                        text: StringUtils.cleanMusicTitle(playerPiece.player?.trackTitle, playerPiece.player?.trackArtist) || Translation.tr("Unknown title")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: Appearance.font.family.title
                        font.weight: Font.Black
                        font.pixelSize: 24
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        width: parent.width
                        visible: text !== ""
                        text: playerPiece.player?.trackArtist ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.Medium
                        color: ColorUtils.mix(Appearance.colors.colOnLayer0, playerPiece.tint, 0.55)
                    }
                    Row { // Progress, with the times either side
                        visible: timing.hasLength
                        topPadding: 8
                        spacing: 10
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: StringUtils.friendlyTimeForSeconds(timing.position)
                            font.family: Appearance.font.family.expressive
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 220
                            height: 8
                            radius: 4
                            color: Appearance.ink(0.1)
                            Rectangle {
                                width: Math.max(height, parent.width * (timing.hasLength ? Math.min(1, timing.position / timing.length) : 0))
                                height: parent.height
                                radius: 4
                                color: ColorUtils.mix(playerPiece.tint, "white", 0.15)
                            }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: StringUtils.friendlyTimeForSeconds(timing.length)
                            font.family: Appearance.font.family.expressive
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                Rectangle { // Previous | play | next, one segmented capsule (the media panel's)
                    anchors.verticalCenter: parent.verticalCenter
                    height: 50
                    width: controlsRow.implicitWidth + 8
                    radius: 25
                    color: Appearance.ink(0.05)
                    border { width: 1; color: Appearance.ink(0.1) }
                    Row {
                        id: controlsRow
                        anchors.centerIn: parent
                        PlayerButton {
                            iconName: "skip_previous"
                            enabled: playerPiece.player?.canGoPrevious ?? false
                            onClicked: playerPiece.player?.previous()
                        }
                        RippleButton {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: 58
                            implicitHeight: 42
                            buttonRadius: 21
                            focusPolicy: Qt.NoFocus
                            colBackground: playerPiece.tint
                            colBackgroundHover: ColorUtils.mix(playerPiece.tint, "white", 0.85)
                            colRipple: ColorUtils.mix(playerPiece.tint, "white", 0.7)
                            onClicked: {
                                playerPiece.player?.togglePlaying();
                                root.forceFieldFocus();
                            }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: (playerPiece.player?.isPlaying ?? false) ? "pause" : "play_arrow"
                                iconSize: 25
                                fill: 1
                                // Readable on the cover's colour, light or dark
                                color: playerPiece.tint.hslLightness > 0.65 ? "#1c1b1f" : "white"
                            }
                        }
                        PlayerButton {
                            iconName: "skip_next"
                            enabled: playerPiece.player?.canGoNext ?? false
                            onClicked: playerPiece.player?.next()
                        }
                    }
                }
            }
        }

        // ── You and the password ──
        GlassPiece {
            id: youPiece
            width: youRow.implicitWidth + 64
            height: 150
            topLeftRadius: root.innerRadius
            bottomLeftRadius: root.innerRadius
            topRightRadius: root.outerRadius
            bottomRightRadius: root.outerRadius
            // Shake on a wrong password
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
            Halo { // A soft glow behind your picture
                colour: root.failed ? Appearance.colors.colError : Appearance.colors.colPrimary
                strength: 0.45
                reach: 60
                centreX: youRow.x + avatar.x + avatar.width / 2
                centreY: youPiece.height / 2
            }
            Row {
                id: youRow
                anchors.centerIn: parent
                spacing: 18
                Avatar { // Your picture or initial, its ring red after a wrong password
                    id: avatar
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 72
                    implicitHeight: 72
                    border.width: 3
                    editable: false
                    border.color: root.failed ? Appearance.colors.colError : Appearance.colors.colPrimary
                }
                Column { // Who (or what the password is for), and a hint for the fingerprint sensor
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(150, nameText.implicitWidth)
                    spacing: 0
                    StyledText {
                        width: Math.max(parent.width, implicitWidth)
                        text: root.failed ? Translation.tr("Incorrect password")
                            : root.context.targetAction === LockContext.ActionEnum.Poweroff ? Translation.tr("Password to shut down")
                            : root.context.targetAction === LockContext.ActionEnum.Reboot ? Translation.tr("Password to restart")
                            : root.greeting()
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: root.failed ? Appearance.colors.colError
                            : root.context.targetAction !== LockContext.ActionEnum.Unlock ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                    StyledText {
                        id: nameText
                        text: SystemInfo.username
                        font.family: Appearance.font.family.title
                        font.pixelSize: 24
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        visible: root.context.fingerprintsConfigured
                        topPadding: 2
                        text: Translation.tr("Or touch the fingerprint sensor")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtext
                    }
                }
                Rectangle { // The field: lit in the accent, red after a wrong password
                    id: field
                    anchors.verticalCenter: parent.verticalCenter
                    width: 320
                    height: 58
                    radius: 29
                    color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.6)
                    LitCapsule {
                        anchors.fill: parent
                        colour: root.failed ? Appearance.colors.colError : Appearance.colors.colPrimary
                        strength: passwordInput.activeFocus || root.failed ? 1.3 : 0.8
                    }
                    StyledTextInput {
                        id: passwordInput
                        anchors.left: parent.left
                        anchors.leftMargin: 24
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
                            color: root.failed ? Appearance.colors.colError : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.45)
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
                        anchors.rightMargin: 4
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
                            colBackgroundHover: root.glassHover
                            onClicked: {
                                root.showPassword = !root.showPassword;
                                root.forceFieldFocus();
                            }
                            StyledToolTip { text: root.showPassword ? Translation.tr("Hide password") : Translation.tr("Show password") }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: root.showPassword ? "visibility_off" : "visibility"
                                iconSize: 20
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                    Halo {
                        colour: root.failed ? Appearance.colors.colError : Appearance.colors.colPrimary
                        strength: 0.3
                        reach: 44
                        centreX: unlockButton.x + unlockButton.width / 2
                        centreY: unlockButton.y + unlockButton.height / 2
                    }
                    RippleButton {
                        id: unlockButton
                        anchors.right: parent.right
                        anchors.rightMargin: 5
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: 48
                        implicitHeight: 48
                        buttonRadius: 24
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
                            iconSize: 23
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
            }
        }
    }

    // ════════════════════════ Components ════════════════════════
    // A frosted piece's glass: a tint over the blur behind it, a fine edge, the light along its top
    component GlassPiece: Rectangle {
        color: root.glass
        border.width: 1
        border.color: root.edge
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 30; rightMargin: 30 }
            strength: 0.3
        }
    }
    component PlayerButton: RippleButton {
        id: playerButton
        property string iconName
        anchors.verticalCenter: parent?.verticalCenter
        implicitWidth: 46
        implicitHeight: 42
        buttonRadius: 21
        focusPolicy: Qt.NoFocus
        colBackground: "transparent"
        colBackgroundHover: root.glassHover
        onReleased: root.forceFieldFocus() // Typing goes on in the field
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            text: playerButton.iconName
            iconSize: 24
            fill: 1
            color: Appearance.colors.colOnLayer0
        }
    }
    // A round button in the status strip
    component RoundButton: RippleButton {
        id: roundButton
        property string iconName
        property string tip
        property bool danger: false
        anchors.verticalCenter: parent?.verticalCenter
        implicitWidth: 34
        implicitHeight: 34
        buttonRadius: 17
        colBackground: Appearance.ink(0.06)
        colBackgroundHover: danger ? ColorUtils.transparentize(Appearance.colors.colError, 0.75) : Appearance.ink(0.12)
        colBackgroundToggled: Appearance.colors.colPrimary
        colBackgroundToggledHover: Appearance.colors.colPrimaryHover
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: roundButton.iconName
            iconSize: 18
            color: roundButton.toggled ? Appearance.colors.colOnPrimary
                : roundButton.danger ? Appearance.colors.colError
                : Appearance.colors.colOnLayer0
        }
        StyledToolTip { text: roundButton.tip }
    }
    // Shut down / restart: asks for the password first when the setting is on
    component GuardedRoundButton: RoundButton {
        id: guardedBtn
        required property var targetAction
        danger: targetAction === LockContext.ActionEnum.Poweroff
        toggled: root.context.targetAction === guardedBtn.targetAction
        onClicked: {
            if (!root.requirePasswordToPower) {
                root.context.unlocked(guardedBtn.targetAction);
                return;
            }
            if (root.context.targetAction === guardedBtn.targetAction) {
                root.context.resetTargetAction();
            } else {
                root.context.targetAction = guardedBtn.targetAction;
                root.context.shouldReFocus();
            }
        }
    }
}
