// Ninomae SDDM greeter, the twin of the shell's lock screen (modules/lock/LockSurface.qml, K4a): the wallpaper as
// it is, and along the foot three frosted glass pieces joined by small inner corners: the time and the day, this
// machine and its session, you and the password (a lit field, a round accent sign-in). Keyboard, battery and power
// are one glass strip in the top right. Colors come from theme.conf, which matugen regenerates from the wallpaper.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
// The lock screen's password shapes (the shell's shapes library, copied in by install-theme.sh)
import "shapes"
import "shapes/material-shapes.js" as MaterialShapes

Item {
    id: root
    width: Screen.width
    height: Screen.height

    // ── Palette (matugen → theme.conf), with the current values as fallbacks ──
    readonly property color colBackground: config.background_color || "#14121c"
    readonly property color colContainer: config.surface_container || "#211e28"
    readonly property color colContainerHigh: config.surface_container_high || "#2b2833"
    readonly property color colOnSurface: config.on_surface || "#e6e0ee"
    readonly property color colOnSurfaceVariant: config.on_surface_variant || "#cac3d8"
    readonly property color colPrimary: config.primary || "#ccbeff"
    readonly property color colOnPrimary: config.on_primary || "#350097"
    readonly property color colSecondaryContainer: config.secondary_container || "#4d3d88"
    readonly property color colError: config.error || "#ffb4ab"
    // Frosted glass over the blur, with a fine edge (the lock screen's pieces)
    readonly property color colGlass: Qt.alpha(colBackground, 0.5)
    readonly property color colEdge: Qt.alpha(colOnSurface, 0.14)
    readonly property color colInk14: Qt.alpha(colOnSurface, 0.14)
    readonly property color colInk30: Qt.alpha(colOnSurface, 0.3)
    // Corner radii: the lock screen's
    readonly property int radiusOuter: 44     // The dock's outer corners
    readonly property int radiusInner: 14     // Where its pieces join
    readonly property int radiusRow: 12       // popup rows
    readonly property int radiusPopup: 20

    // ── Fonts (bundled: the sddm user cannot read ~/.local/share/fonts) ──
    FontLoader { id: fontMain; source: "fonts/RobotoFlex.ttf" }
    FontLoader { id: fontExpressive; source: "fonts/SpaceGrotesk.ttf" }
    FontLoader { id: fontIcons; source: "fonts/MaterialSymbolsRounded.ttf" }
    // Same Roboto Flex tuning as quickshell's Appearance.font.variableAxes.main
    readonly property var mainAxes: ({ "YTUC": 716, "YTFI": 716, "YTAS": 716, "YTLC": 490, "XTRA": 488, "wdth": 105, "GRAD": 175, "wght": 350 })

    // ── Motion: the shell's drawer and expressive curves ──
    readonly property var curveDrawerOpen: [0.12, 0.9, 0.22, 1.08, 1, 1]
    readonly property var curveFastSpatial: [0.42, 1.67, 0.21, 0.90, 1, 1]
    readonly property var curveEffects: [0.34, 0.80, 0.34, 1.00, 1, 1]
    readonly property var curveDecel: [0.05, 0.7, 0.1, 1, 1, 1]

    // ── State ──
    property date now: new Date()
    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property string userName: userModel.lastUser
    property string userRealName: ""
    property string userIcon: ""
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property string sessionName: ""
    readonly property bool manualUser: userModel.count === 0
    property bool busy: false
    property bool failed: false
    property string infoMessage: ""
    property string openPopup: ""   // "", "users", "sessions"
    property bool revealed: false
    property real shakeOffset: 0
    // Laptop battery, read from sysfs (needs QML_XHR_ALLOW_FILE_READ=1, set in 99-ninomae-theme.conf).
    // -1 = no battery (or not readable): the chip stays hidden
    property int batteryPercent: -1
    property bool batteryCharging: false
    // Blur and dim from theme.conf: the lock screen's blur (sync-theme.sh writes it from Settings), dim off
    readonly property real blurAmount: Number(config.blur || 0)
    readonly property real dimAmount: Number(config.dim || 0)
    // The clock as the shell shows it: 12-hour without AM/PM when theme.conf says so (sync-theme.sh), else 24-hour
    readonly property bool clock12: String(config.clock12) === "true"
    // The password as shapes, as the lock screen's "Shapes instead of dots" (sync-theme.sh), else dots
    readonly property bool passwordShapes: String(config.passwordShapes) !== "false"

    function login() {
        const user = manualUser ? manualUserInput.text.trim() : userName
        if (user.length === 0) {
            manualUserInput.forceActiveFocus()
            return
        }
        busy = true
        failed = false
        infoMessage = ""
        sddm.login(user, passwordInput.text, sessionIndex)
    }

    function focusPassword() {
        if (manualUser && manualUserInput.text.length === 0)
            manualUserInput.forceActiveFocus()
        else
            passwordInput.forceActiveFocus()
    }

    // Where a point along the dock lands on screen: the dock scales down from its bottom centre on narrow screens
    function dockX(localX) {
        return dock.x + dock.width * (1 - dock.scale) / 2 + localX * dock.scale
    }

    function greeting() {
        const h = now.getHours()
        if (h < 5) return "Up late"
        if (h < 12) return "Good morning"
        if (h < 18) return "Good afternoon"
        return "Good evening"
    }

    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: root.now = new Date()
    }

    function readSysfs(path, done) {
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = () => { if (xhr.readyState === XMLHttpRequest.DONE) done(xhr.responseText.trim()) }
        xhr.open("GET", "file://" + path)
        xhr.send()
    }
    function readBattery() {
        for (const name of ["BAT0", "BAT1", "BAT2"]) {
            const dir = "/sys/class/power_supply/" + name
            readSysfs(dir + "/capacity", text => {
                const value = parseInt(text)
                if (isNaN(value)) return
                root.batteryPercent = value
                readSysfs(dir + "/status", status => root.batteryCharging = status === "Charging" || status === "Full")
            })
        }
    }
    Timer {
        interval: 30000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.readBattery()
    }

    // ════════════════════════ Background ════════════════════════
    Rectangle { anchors.fill: parent; color: root.colBackground }

    // The wallpaper, settling from a slight zoom. Blur set in theme.conf: all of it through the blur. None: drawn as
    // it is, and the blur shows only through the pieces' shapes (frostMask), as the lock screen's
    property real wallpaperScale: revealed ? 1.0 : 1.08
    Behavior on wallpaperScale { NumberAnimation { duration: 1600; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDecel } }
    Image {
        id: wallpaper
        anchors.fill: parent
        source: config.background
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        scale: root.wallpaperScale
        Behavior on opacity { NumberAnimation { duration: 600 } }
    }
    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 64
        blur: root.blurAmount > 0 ? root.blurAmount : 1
        maskEnabled: root.blurAmount <= 0
        maskSource: frostMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
        opacity: wallpaper.status === Image.Ready ? (root.blurAmount > 0 ? 1 : dock.opacity) : 0
        scale: root.wallpaperScale
    }
    Item { // The pieces' shapes, where the frost shows (as the dock places them)
        id: frostMask
        anchors.fill: parent
        layer.enabled: root.blurAmount <= 0
        visible: false
        Item {
            x: dock.x; y: dock.y
            width: dock.width; height: dock.height
            scale: dock.scale
            transformOrigin: dock.transformOrigin
            Repeater {
                model: [timePiece, placePiece, youPiece]
                Rectangle {
                    required property Item modelData
                    x: modelData.x + (modelData === youPiece ? root.shakeOffset : 0) // The frost shakes with it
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
    Rectangle { // An even dim, only when theme.conf asks for one
        anchors.fill: parent
        visible: root.dimAmount > 0
        color: root.colBackground
        opacity: root.dimAmount
    }
    Rectangle { // A light shade at the top for the strip, a deeper one at the foot under the pieces
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(root.colBackground, 0.15) }
            GradientStop { position: 0.35; color: "transparent" }
            GradientStop { position: 0.7; color: "transparent" }
            GradientStop { position: 1.0; color: Qt.alpha(root.colBackground, 0.45) }
        }
    }

    // Clicking empty space closes popups and returns focus to the password field
    MouseArea {
        anchors.fill: parent
        onClicked: { root.openPopup = ""; root.focusPassword() }
    }

    // ════════════════════════ Top right: keyboard and battery, then power, one strip ════════════════════════
    GlassPiece {
        id: topRight
        anchors.right: parent.right
        anchors.rightMargin: 28
        y: root.revealed ? 28 : -60
        Behavior on y { NumberAnimation { duration: 520; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDrawerOpen } }
        height: 48
        radius: 24
        width: statusRow.implicitWidth + 16
        Row {
            id: statusRow
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            StripChip {
                icon: "keyboard_alt"
                text: {
                    const l = keyboard.layouts[keyboard.currentLayout]
                    return l ? (l.longName.toLowerCase().indexOf("dvorak") >= 0 ? "dvorak" : l.shortName) : "us"
                }
                enabled: keyboard.layouts.length > 1
                onClicked: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
            }
            Rectangle { visible: root.batteryPercent >= 0; anchors.verticalCenter: parent.verticalCenter; width: 4; height: 4; radius: 2; color: root.colInk30 }
            StripChip { // Battery (laptops)
                visible: root.batteryPercent >= 0
                enabled: false
                icon: root.batteryCharging ? "bolt" : "battery_android_full"
                text: root.batteryPercent + "%"
                warn: root.batteryPercent <= 20 && !root.batteryCharging
            }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 24; color: root.colInk14 }
            Item { width: 2; height: 1 }
            RoundButton { icon: "dark_mode"; tip: "Sleep"; visible: sddm.canSuspend; onClicked: sddm.suspend() }
            RoundButton { icon: "restart_alt"; tip: "Restart"; visible: sddm.canReboot; onClicked: sddm.reboot() }
            RoundButton { icon: "power_settings_new"; tip: "Shut down"; danger: true; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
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
        Behavior on y { NumberAnimation { duration: 650; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDrawerOpen } }
        Behavior on opacity { NumberAnimation { duration: 400 } }

        // ── The time and the day ──
        GlassPiece {
            id: timePiece
            width: Math.max(400, timeRow.implicitWidth + 96)
            height: 150
            topLeftRadius: root.radiusOuter; bottomLeftRadius: root.radiusOuter
            topRightRadius: root.radiusInner; bottomRightRadius: root.radiusInner
            Row {
                id: timeRow
                anchors.centerIn: parent
                spacing: 22
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.clock12 ? Qt.formatTime(root.now, "h:mm AP").replace(/\s*[AaPp][Mm]$/, "") : Qt.formatTime(root.now, "h:mm")
                    color: root.colOnSurface
                    font.family: fontExpressive.name
                    font.pixelSize: 104
                    font.weight: Font.DemiBold
                    font.letterSpacing: -4
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Label { text: Qt.formatDate(root.now, "dddd"); color: root.colOnSurface; font.pixelSize: 24; font.weight: Font.DemiBold }
                    Label { text: Qt.formatDate(root.now, "MMMM d"); color: root.colOnSurfaceVariant; font.pixelSize: 19 }
                }
            }
        }

        // ── This machine, and which session ──
        GlassPiece {
            id: placePiece
            width: placeRow.implicitWidth + 80
            height: 150
            radius: root.radiusInner
            Row {
                id: placeRow
                anchors.centerIn: parent
                spacing: 18
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 64; height: 64; radius: 32
                    color: Qt.alpha(root.colPrimary, 0.18)
                    border.width: 1
                    border.color: Qt.alpha(root.colPrimary, 0.5)
                    Image { id: distroLogo; anchors.centerIn: parent; width: 30; height: 30; source: "fedora-symbolic.svg"; sourceSize: Qt.size(60, 60); visible: false }
                    MultiEffect { anchors.fill: distroLogo; source: distroLogo; brightness: 1; colorization: 1; colorizationColor: root.colPrimary }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: "Signing in to"; color: root.colOnSurfaceVariant; font.pixelSize: 14 }
                    Label { text: sddm.hostName || "this computer"; color: root.colOnSurface; font.pixelSize: 24; font.weight: Font.DemiBold }
                }
                Item { width: 6; height: 1 }
                Capsule { // The session: opens the list when there's more than one
                    id: sessionChip
                    anchors.verticalCenter: parent.verticalCenter
                    height: 50
                    width: sessionRow.implicitWidth + 40
                    active: root.openPopup === "sessions"
                    enabled: sessionModel.count > 1
                    onClicked: root.openPopup = root.openPopup === "sessions" ? "" : "sessions"
                    Row {
                        id: sessionRow
                        anchors.centerIn: parent
                        spacing: 7
                        Icon { anchors.verticalCenter: parent.verticalCenter; text: "desktop_windows"; filled: true; color: root.colPrimary; font.pixelSize: 19 }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: root.sessionName; color: root.colOnSurface; font.pixelSize: 15; width: Math.min(implicitWidth, 200); elide: Text.ElideRight }
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: sessionModel.count > 1
                            text: "expand_more"
                            color: root.colOnSurfaceVariant
                            font.pixelSize: 18
                            rotation: sessionChip.active ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: 250; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDrawerOpen } }
                        }
                    }
                }
            }
        }

        // ── Who, and the password ──
        GlassPiece {
            id: youPiece
            width: youRow.implicitWidth + 64
            height: 150
            topLeftRadius: root.radiusInner; bottomLeftRadius: root.radiusInner
            topRightRadius: root.radiusOuter; bottomRightRadius: root.radiusOuter
            transform: Translate { x: root.shakeOffset }
            MouseArea { anchors.fill: parent; onClicked: root.focusPassword() } // Keep clicks inside the piece
            Glow { // Behind the picture
                colour: root.failed ? root.colError : root.colPrimary
                strength: 0.45
                reach: 60
                centreX: youRow.x + avatarBox.x + avatarBox.width / 2
                centreY: youPiece.height / 2
            }
            Row {
                id: youRow
                anchors.centerIn: parent
                spacing: 18
                Item { // The picture in its ring: switches users when there are several
                    id: avatarBox
                    anchors.verticalCenter: parent.verticalCenter
                    width: 72; height: 72
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "transparent"
                        border.width: 3
                        border.color: root.failed ? root.colError : root.colPrimary
                        Behavior on border.color { ColorAnimation { duration: 150 } }
                    }
                    Avatar { anchors.centerIn: parent; size: 62; source: root.manualUser ? "" : root.userIcon }
                    MouseArea {
                        anchors.fill: parent
                        enabled: userModel.count > 1
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.openPopup = root.openPopup === "users" ? "" : "users"
                    }
                }
                Column { // Greeting (or what went wrong) over the name; typed in when there's no user list
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(150, nameRow.implicitWidth)
                    Label {
                        text: root.failed ? "Incorrect password" : root.greeting()
                        color: root.failed ? root.colError : root.colOnSurfaceVariant
                        font.pixelSize: 14
                    }
                    Row {
                        id: nameRow
                        visible: !root.manualUser
                        spacing: 4
                        Label { text: root.userRealName || root.userName; color: root.colOnSurface; font.pixelSize: 24; font.weight: Font.DemiBold }
                        Icon { // Switch user
                            visible: userModel.count > 1
                            anchors.verticalCenter: parent.verticalCenter
                            text: "unfold_more"
                            color: root.colOnSurfaceVariant
                            font.pixelSize: 19
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -6
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openPopup = root.openPopup === "users" ? "" : "users"
                            }
                        }
                    }
                    Capsule {
                        visible: root.manualUser
                        width: 190; height: 38
                        active: manualUserInput.activeFocus
                        onClicked: manualUserInput.forceActiveFocus()
                        TextInput {
                            id: manualUserInput
                            anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            color: root.colOnSurface
                            font.family: fontMain.name
                            font.variableAxes: root.mainAxes
                            font.pixelSize: 16
                            selectionColor: root.colSecondaryContainer
                            clip: true
                            onAccepted: passwordInput.forceActiveFocus()
                            Label {
                                visible: !parent.text && !parent.activeFocus
                                text: "Username"
                                color: Qt.alpha(root.colOnSurface, 0.6)
                                font.pixelSize: 16
                            }
                        }
                    }
                }
                Rectangle { // The field: lit in the accent, red after a wrong password
                    id: field
                    anchors.verticalCenter: parent.verticalCenter
                    width: 320
                    height: 58
                    radius: 29
                    color: Qt.alpha(root.colBackground, 0.4)
                    LitCapsule {
                        anchors.fill: parent
                        colour: root.failed ? root.colError : root.colPrimary
                        strength: passwordInput.activeFocus || root.failed ? 1.3 : 0.8
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.focusPassword() }

                    TextInput {
                        id: passwordInput
                        anchors { left: parent.left; leftMargin: 24; right: capsBadge.visible ? capsBadge.left : confirmButton.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        height: 26
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        color: root.passwordShapes ? "transparent" : root.colOnSurface // Shapes: drawn by hand below
                        passwordCharacter: "●"
                        selectionColor: "transparent"
                        selectedTextColor: "transparent"
                        cursorDelegate: Rectangle { // Dots: its own caret (the shapes draw theirs)
                            width: 2
                            radius: 1
                            color: root.colPrimary
                            visible: !root.passwordShapes && passwordInput.activeFocus && !root.busy
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                NumberAnimation { to: 1; duration: 500 }
                                NumberAnimation { to: 0; duration: 500 }
                            }
                        }
                        font.pixelSize: 16
                        font.letterSpacing: 3
                        enabled: !root.busy
                        opacity: root.busy ? 0.45 : 1
                        focus: true
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                        onTextChanged: if (text.length > 0) { root.failed = false; root.infoMessage = "" }
                        onAccepted: root.login()
                        Keys.onEscapePressed: text = ""
                    }

                    Label {
                        anchors { left: passwordInput.left; verticalCenter: passwordInput.verticalCenter }
                        visible: passwordInput.text.length === 0
                        text: root.busy ? "Signing in…" : root.failed ? "Try again" : "Password"
                        color: root.failed ? root.colError : Qt.alpha(root.colOnSurface, 0.55)
                        font.pixelSize: 16
                    }

                    // Material-shape password characters, as the lock screen's (modules/lock/PasswordChars.qml)
                    Item {
                        visible: root.passwordShapes
                        anchors { left: passwordInput.left; right: passwordInput.right; top: passwordInput.top; bottom: passwordInput.bottom }
                        clip: true
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.min(0, parent.width - width - 4)
                            spacing: 2 // 20 px apart, as the lock screen's
                            Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                            Repeater {
                                model: passwordInput.text.length
                                delegate: Item {
                                    required property int index
                                    width: 18
                                    height: 18
                                    ShapeCanvas {
                                        id: dot
                                        anchors.centerIn: parent
                                        // The lock screen's shapes, in its order
                                        readonly property var shapes: [MaterialShapes.getClover4Leaf, MaterialShapes.getArrow, MaterialShapes.getPill,
                                            MaterialShapes.getSoftBurst, MaterialShapes.getDiamond, MaterialShapes.getClamShell, MaterialShapes.getPentagon]
                                        roundedPolygon: shapes[parent.index % shapes.length]()
                                        polygonIsNormalized: true
                                        width: size
                                        height: size
                                        property real size: 0
                                        color: root.colPrimary
                                        scale: 0.5
                                        opacity: 0
                                        Component.onCompleted: appear.start()
                                        ParallelAnimation {
                                            id: appear
                                            NumberAnimation { target: dot; property: "opacity"; to: 1; duration: 60 }
                                            NumberAnimation { target: dot; property: "scale"; to: 1; duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveFastSpatial }
                                            NumberAnimation { target: dot; property: "size"; to: 18; duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveFastSpatial }
                                            ColorAnimation { target: dot; property: "color"; to: root.colOnSurface; duration: 1000 }
                                        }
                                    }
                                }
                            }

                            Rectangle { // Caret
                                anchors.verticalCenter: parent.verticalCenter
                                width: 2; height: 18; radius: 1
                                color: root.colPrimary
                                visible: passwordInput.activeFocus && !root.busy
                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 1; duration: 500 }
                                    NumberAnimation { to: 0; duration: 500 }
                                }
                            }
                        }
                    }

                    Rectangle { // Caps Lock, when it's on
                        id: capsBadge
                        visible: keyboard.capsLock
                        anchors { right: confirmButton.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        width: 30; height: 30; radius: 15
                        color: Qt.alpha(root.colError, 0.18)
                        Icon { anchors.centerIn: parent; text: "keyboard_capslock"; color: root.colError; font.pixelSize: 17 }
                    }

                    Glow {
                        colour: root.failed ? root.colError : root.colPrimary
                        strength: 0.3
                        reach: 44
                        centreX: confirmButton.x + confirmButton.width / 2
                        centreY: confirmButton.y + confirmButton.height / 2
                    }
                    Rectangle {
                        id: confirmButton
                        anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                        width: 48; height: 48
                        radius: 24
                        readonly property color base: root.failed ? root.colError : root.colPrimary
                        color: confirmMouse.pressed ? Qt.darker(base, 1.08)
                             : confirmMouse.containsMouse ? Qt.lighter(base, 1.06) : base
                        scale: confirmMouse.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveFastSpatial } }
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Icon {
                            anchors.centerIn: parent
                            text: root.busy ? "progress_activity" : "arrow_forward"
                            filled: true
                            color: root.colOnPrimary
                            font.pixelSize: 23
                            RotationAnimator on rotation {
                                running: root.busy
                                from: 0; to: 360; duration: 900
                                loops: Animation.Infinite
                            }
                            onTextChanged: if (!root.busy) rotation = 0
                        }
                        MouseArea {
                            id: confirmMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.busy
                            onClicked: root.login()
                        }
                    }
                }
            }
        }
    }

    // What PAM says (or Caps Lock in words), in a capsule over the password piece
    GlassPiece {
        id: notice
        readonly property string message: root.infoMessage !== "" ? root.infoMessage : ""
        property string shownMessage: ""
        onMessageChanged: if (message !== "") shownMessage = message
        x: root.dockX(youPiece.x + youPiece.width) - width - 12
        y: dock.y + (1 - dock.scale) * dock.height - height - 10
        width: noticeRow.implicitWidth + 32
        height: 40
        radius: 20
        opacity: message !== "" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveEffects } }
        Row {
            id: noticeRow
            anchors.centerIn: parent
            spacing: 8
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "info"; filled: true; color: root.colPrimary; font.pixelSize: 18 }
            Label { anchors.verticalCenter: parent.verticalCenter; text: notice.shownMessage; color: root.colOnSurface; font.pixelSize: 14; font.weight: Font.Medium }
        }
    }

    // ════════════════════════ Popups ════════════════════════
    PopupCard { // Rises over the password piece, from the picture
        shown: root.openPopup === "users"
        x: root.dockX(youPiece.x + youRow.x)
        y: dock.y + (1 - dock.scale) * dock.height - height - 10 + (shown ? 0 : 12)
        transformOrigin: Item.Bottom
        Repeater {
            model: userModel
            delegate: PopupItem {
                required property int index
                required property string name
                required property string realName
                required property string icon
                readonly property bool current: index === root.userIndex
                selected: current
                label: realName || name
                sublabel: realName ? name : ""
                avatar: icon
                onCurrentChanged: if (current) { root.userName = name; root.userRealName = realName; root.userIcon = icon }
                Component.onCompleted: {
                    if (name === userModel.lastUser) root.userIndex = index
                    if (current) { root.userName = name; root.userRealName = realName; root.userIcon = icon }
                }
                onClicked: { root.userIndex = index; root.openPopup = ""; passwordInput.text = ""; root.focusPassword() }
            }
        }
    }

    PopupCard { // Rises over the session capsule
        shown: root.openPopup === "sessions"
        x: Math.min(root.width - width - 16, sessionChip.mapToItem(root, 0, 0).x)
        y: dock.y + (1 - dock.scale) * dock.height - height - 10 + (shown ? 0 : 12)
        transformOrigin: Item.Bottom
        Repeater {
            model: sessionModel
            delegate: PopupItem {
                required property int index
                required property string name
                readonly property bool current: index === root.sessionIndex
                selected: current
                label: name
                iconName: "desktop_windows"
                onCurrentChanged: if (current) root.sessionName = name
                Component.onCompleted: if (current) root.sessionName = name
                onClicked: { root.sessionIndex = index; root.openPopup = ""; root.focusPassword() }
            }
        }
    }

    // ════════════════════════ Wrong-password shake ════════════════════════
    SequentialAnimation {
        id: shake
        NumberAnimation { target: root; property: "shakeOffset"; to: -18; duration: 50 }
        NumberAnimation { target: root; property: "shakeOffset"; to: 18; duration: 50 }
        NumberAnimation { target: root; property: "shakeOffset"; to: -9; duration: 40 }
        NumberAnimation { target: root; property: "shakeOffset"; to: 9; duration: 40 }
        NumberAnimation { target: root; property: "shakeOffset"; to: 0; duration: 30 }
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false
            root.failed = true
            passwordInput.text = ""
            shake.restart()
            root.focusPassword()
        }
        function onLoginSucceeded() {
            root.revealed = false
        }
        function onInformationMessage(message) {
            root.infoMessage = message
        }
    }

    Keys.onEscapePressed: root.openPopup = ""

    Component.onCompleted: {
        revealed = true
        focusPassword()
    }

    // ════════════════════════ Components ════════════════════════
    component Label: Text {
        font.family: fontMain.name
        font.variableAxes: root.mainAxes
        renderType: Text.NativeRendering
    }

    // Same approach as quickshell's MaterialSymbol: curve rendering avoids artifacts on filled glyphs
    component Icon: Text {
        property bool filled: false
        renderType: filled ? Text.CurveRendering : Text.NativeRendering
        font.family: fontIcons.name
        font.hintingPreference: Font.PreferFullHinting
        font.variableAxes: ({ "FILL": filled ? 1 : 0, "opsz": 24 })
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    // A frosted piece's glass: a tint over the blur behind it, a fine edge, the light along its top
    component GlassPiece: Rectangle {
        color: root.colGlass
        border.width: 1
        border.color: root.colEdge
        Rectangle { // The light along the top: brightest in the middle
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 30; rightMargin: 30 }
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.3) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }

    // A lit capsule (the shell's LitCapsule): its colour strongest at the left end, fading by the middle, a fine rim
    component LitCapsule: Rectangle {
        id: lit
        property color colour: root.colPrimary
        property real strength: 1
        radius: height / 2
        color: "transparent"
        border { width: 1; color: Qt.alpha(lit.colour, 0.25 * lit.strength) }
        Rectangle {
            anchors { fill: parent; margins: 1 }
            radius: Math.max(0, lit.radius - 1)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.alpha(lit.colour, 0.28 * lit.strength) }
                GradientStop { position: 0.55; color: Qt.alpha(lit.colour, 0.08 * lit.strength) }
                GradientStop { position: 1; color: Qt.alpha(lit.colour, 0.05 * lit.strength) }
            }
        }
    }

    // A soft round glow behind something (the shell's Halo)
    component Glow: Shape {
        id: glow
        property color colour
        property real strength: 0.4
        property real reach: 40
        property real centreX: 0
        property real centreY: 0
        x: centreX - reach
        y: centreY - reach
        width: reach * 2
        height: reach * 2
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: glow.reach; centerY: glow.reach
                focalX: centerX; focalY: centerY
                centerRadius: glow.reach
                GradientStop { position: 0.0; color: Qt.alpha(glow.colour, glow.strength) }
                GradientStop { position: 1.0; color: "transparent" }
            }
            PathRectangle { width: glow.width; height: glow.height }
        }
    }

    // A control's capsule: a soft fill with a fine rim, a shade brighter when hovered, tinted while its list is open
    component Capsule: Rectangle {
        id: capsule
        property bool active: false
        signal clicked()
        radius: height / 2
        color: active ? Qt.alpha(root.colPrimary, 0.14) : Qt.alpha(root.colOnSurface, capsuleMouse.containsMouse && enabled ? 0.075 : 0.045)
        border { width: 1; color: active ? Qt.alpha(root.colPrimary, 0.5) : Qt.alpha(root.colOnSurface, capsuleMouse.containsMouse && enabled ? 0.14 : 0.08) }
        Behavior on color { ColorAnimation { duration: 150 } }
        MouseArea {
            id: capsuleMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: capsule.enabled
            cursorShape: capsule.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: capsule.clicked()
        }
    }

    // An icon and its words in the status strip, clickable when enabled
    component StripChip: Rectangle {
        id: chip
        property string icon
        property string text
        property bool warn: false
        signal clicked()
        anchors.verticalCenter: parent?.verticalCenter
        height: 34
        width: chipRow.implicitWidth + 20
        radius: 17
        color: chipMouse.containsMouse && enabled ? Qt.alpha(root.colOnSurface, 0.08) : "transparent"
        Behavior on color { ColorAnimation { duration: 150 } }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 7
            Icon { anchors.verticalCenter: parent.verticalCenter; text: chip.icon; filled: true; color: chip.warn ? root.colError : root.colPrimary; font.pixelSize: 19 }
            Label { anchors.verticalCenter: parent.verticalCenter; text: chip.text; color: chip.warn ? root.colError : root.colOnSurface; font.pixelSize: 15 }
        }
        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: chip.enabled
            cursorShape: chip.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: chip.clicked()
        }
    }

    // A round power button in the status strip
    component RoundButton: Rectangle {
        id: btn
        property string icon
        property string tip
        property bool danger: false
        signal clicked()
        anchors.verticalCenter: parent?.verticalCenter
        width: 34; height: 34
        radius: 17
        color: btnMouse.containsMouse ? (danger ? Qt.alpha(root.colError, 0.25) : Qt.alpha(root.colOnSurface, 0.12)) : Qt.alpha(root.colOnSurface, 0.06)
        scale: btnMouse.pressed ? 0.92 : 1
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveFastSpatial } }
        Icon {
            anchors.centerIn: parent
            text: btn.icon
            color: btn.danger ? root.colError : root.colOnSurface
            font.pixelSize: 18
        }
        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    component Avatar: Item {
        id: avatar
        property string source
        property real size: 28
        width: size; height: size
        // sddm's stock placeholder face looks out of place; use the M3 account icon instead
        readonly property bool hasImage: img.status === Image.Ready && source.indexOf("/.face.icon") < 0
        Image {
            id: img
            anchors.fill: parent
            source: avatar.source ? avatar.source : ""
            sourceSize: Qt.size(avatar.size * 2, avatar.size * 2)
            fillMode: Image.PreserveAspectCrop
            visible: false
        }
        Rectangle { id: avatarMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            visible: avatar.hasImage
            source: img
            maskEnabled: true
            maskSource: avatarMask
        }
        Rectangle {
            anchors.fill: parent
            visible: !avatar.hasImage
            radius: width / 2
            color: root.colSecondaryContainer
            Icon { anchors.centerIn: parent; text: "person"; filled: true; color: root.colPrimary; font.pixelSize: avatar.size * 0.6 }
        }
    }

    // Solid popup card (users / sessions)
    component PopupCard: Rectangle {
        id: popupCard
        property bool shown: false
        default property alias items: list.data
        width: Math.max(240, list.implicitWidth + 16)
        height: list.implicitHeight + 16
        radius: root.radiusPopup
        color: root.colContainer
        border.width: 1
        border.color: root.colEdge
        opacity: shown ? 1 : 0
        visible: opacity > 0
        scale: shown ? 1 : 0.94
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveEffects } }
        Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDrawerOpen } }
        Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDrawerOpen } }
        Column {
            id: list
            anchors { fill: parent; margins: 8 }
            spacing: 2
        }
    }

    component PopupItem: Rectangle {
        id: item
        property bool selected: false
        property string label
        property string sublabel
        property string avatar
        property string iconName
        signal clicked()
        width: 290
        height: sublabel ? 54 : 44
        radius: root.radiusRow
        // Neutral row; the chosen one shows as an accent squircle behind its icon and its name in accent
        // (the shell's Wi-Fi / Bluetooth menus)
        color: itemMouse.containsMouse ? root.colContainerHigh : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
        Row {
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 12
            Avatar { visible: item.iconName === ""; anchors.verticalCenter: parent.verticalCenter; size: 36; source: item.avatar }
            Rectangle {
                visible: item.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30; radius: 10
                color: item.selected ? root.colPrimary : root.colContainerHigh
                Behavior on color { ColorAnimation { duration: 120 } }
                Icon { anchors.centerIn: parent; text: item.iconName; filled: item.selected; font.pixelSize: 17; color: item.selected ? root.colOnPrimary : root.colOnSurfaceVariant }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: item.width - x - 52   // leave room for the check mark
                Label { width: parent.width; elide: Text.ElideRight; text: item.label; font.pixelSize: 14; font.weight: item.selected ? Font.DemiBold : Font.Normal; color: item.selected ? root.colPrimary : root.colOnSurface }
                Label { visible: item.sublabel !== ""; text: item.sublabel; font.pixelSize: 12; color: root.colOnSurfaceVariant }
            }
        }
        Icon {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            visible: item.selected
            text: "check"
            font.pixelSize: 20
            color: root.colPrimary
        }
        MouseArea {
            id: itemMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: item.clicked()
        }
    }
}
