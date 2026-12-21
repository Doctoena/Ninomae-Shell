// Ninomae SDDM greeter, the twin of the shell's lock screen (modules/lock/LockSurface.qml): one dark glass panel on
// the right. At its top a well with the time, and rimmed rows along its foot: the day and this computer, the session
// (a click opens the list), what PAM says when it says something. Under the well a lit drawer that you rise out of,
// with the greeting and the password field. Keyboard layout, battery and the power buttons along its foot. Colors come
// from theme.conf, which matugen regenerates from the wallpaper.
import QtQuick
import QtQuick.Effects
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
    // The accent, red after a wrong password
    readonly property color colAccent: failed ? colError : colPrimary
    function ink(a) { return Qt.alpha(colOnSurface, a) }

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
    // -1 = no battery (or not readable): its segment stays hidden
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
    // it is, and the blur shows only through the panel's shape (frostMask), as the lock screen's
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
        opacity: wallpaper.status === Image.Ready ? (root.blurAmount > 0 ? 1 : panel.opacity) : 0
        scale: root.wallpaperScale
    }
    Item { // The panel's shape, where the frost shows
        id: frostMask
        anchors.fill: parent
        layer.enabled: root.blurAmount <= 0
        visible: false
        Rectangle {
            x: panel.x; y: panel.y
            width: panel.width; height: panel.height
            radius: panel.radius
            scale: panel.scale
            transformOrigin: panel.transformOrigin
            transform: Translate { x: slideIn.x }
            color: "white"
        }
    }
    Rectangle { // An even dim, only when theme.conf asks for one
        anchors.fill: parent
        visible: root.dimAmount > 0
        color: root.colBackground
        opacity: root.dimAmount
    }
    Rectangle { // A light shade at the top, a deeper one at the foot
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
        color: Qt.alpha(root.colBackground, 0.8)
        border { width: 1; color: root.ink(0.1) }
        opacity: root.revealed ? 1 : 0
        transform: Translate {
            id: slideIn
            x: root.revealed ? 0 : 48
            Behavior on x { NumberAnimation { duration: 650; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDrawerOpen } }
        }
        Behavior on opacity { NumberAnimation { duration: 400 } }
        MouseArea { anchors.fill: parent; onClicked: { root.openPopup = ""; root.focusPassword() } } // Keep clicks inside
        Rectangle { // The light along the top: brightest in the middle
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 120; rightMargin: 120 }
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.45) }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        // ── The well: the time, then the rows ──
        Rectangle {
            id: well
            x: 14
            y: 14
            width: parent.width - 28
            height: drawer.y - 70 - y // Down to the drawer, leaving room for your picture rising out of it
            radius: 28
            color: Qt.alpha(root.colBackground, 0.6)
            border { width: 1; color: root.ink(0.08) }
            Row { // 11:19, the colon in the accent
                id: bigTime
                readonly property string text: root.clock12 ? Qt.formatTime(root.now, "h:mm AP").replace(/\s*[AaPp][Mm]$/, "") : Qt.formatTime(root.now, "hh:mm")
                readonly property int colon: text.indexOf(":")
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(14, (rows.y - height) / 2 + 10) // Centred over the rows
                BigDigits { text: bigTime.colon < 0 ? bigTime.text : bigTime.text.slice(0, bigTime.colon) }
                BigDigits { visible: bigTime.colon >= 0; text: ":"; color: root.colPrimary }
                BigDigits { visible: bigTime.colon >= 0; text: bigTime.text.slice(bigTime.colon + 1) }
            }
            Column {
                id: rows
                x: 10
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                width: parent.width - 20
                spacing: 6

                Seg { // What PAM says, when it says something
                    visible: root.infoMessage !== ""
                    width: parent.width
                    height: noticeText.implicitHeight + 28
                    rl: 18; rr: 18
                    Icon { x: 18; anchors.verticalCenter: parent.verticalCenter; text: "info"; filled: true; color: root.colPrimary; font.pixelSize: 20 }
                    Label {
                        id: noticeText
                        x: 48
                        width: parent.width - x - 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.infoMessage
                        wrapMode: Text.Wrap
                        color: root.colOnSurface
                        font.pixelSize: 15
                    }
                }

                Seg { // The day, and the computer you're signing in to
                    width: parent.width
                    height: 76
                    rl: 18; rr: 18
                    Column {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        Label { text: Qt.formatDate(root.now, "dddd"); color: root.colOnSurface; font.pixelSize: 22; font.weight: Font.DemiBold }
                        Label { text: Qt.formatDate(root.now, "MMMM d"); color: root.colOnSurfaceVariant; font.pixelSize: 15 }
                    }
                    Row {
                        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        spacing: 12
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Label { anchors.right: parent.right; text: "Signing in to"; color: root.colOnSurfaceVariant; font.pixelSize: 13 }
                            Label {
                                anchors.right: parent.right
                                width: Math.min(implicitWidth, 170)
                                elide: Text.ElideRight
                                text: sddm.hostName || "this computer"
                                color: root.colOnSurface
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40; height: 40; radius: 20
                            color: Qt.alpha(root.colPrimary, 0.16)
                            border { width: 1; color: Qt.alpha(root.colPrimary, 0.45) }
                            Image { id: distroLogo; anchors.centerIn: parent; width: 20; height: 20; source: "fedora-symbolic.svg"; sourceSize: Qt.size(40, 40); visible: false }
                            MultiEffect { anchors.fill: distroLogo; source: distroLogo; brightness: 1; colorization: 1; colorizationColor: root.colPrimary }
                        }
                    }
                }

                SegButton { // The session: opens the list when there's more than one
                    id: sessionRow
                    width: parent.width
                    height: 64
                    rl: 18; rr: 18
                    lit: root.openPopup === "sessions"
                    enabled: sessionModel.count > 1
                    onClicked: root.openPopup = root.openPopup === "sessions" ? "" : "sessions"
                    Rectangle {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: 36; height: 36; radius: 12
                        color: Qt.alpha(root.colPrimary, 0.16)
                        Icon { anchors.centerIn: parent; text: "desktop_windows"; filled: true; color: root.colPrimary; font.pixelSize: 19 }
                    }
                    Column {
                        x: 62
                        width: parent.width - x - 48
                        anchors.verticalCenter: parent.verticalCenter
                        Label { text: "Session"; color: root.colOnSurfaceVariant; font.pixelSize: 13 }
                        Label { width: parent.width; elide: Text.ElideRight; text: root.sessionName; color: root.colOnSurface; font.pixelSize: 16; font.weight: Font.DemiBold }
                    }
                    Icon {
                        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        visible: sessionModel.count > 1
                        text: "expand_more"
                        color: root.colOnSurfaceVariant
                        font.pixelSize: 20
                        rotation: sessionRow.lit ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 250; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDrawerOpen } }
                    }
                }
            }
        }

        // ── You: the lit drawer you rise out of, the greeting and the field. It shakes on a wrong password ──
        Item {
            id: you
            anchors.fill: parent
            transform: Translate { x: root.shakeOffset }
            // The drawer: the accent from the top, a brighter rim, a round bump in its top for your picture
            Item {
                id: drawer
                readonly property real bump: 66
                readonly property real rise: 44
                readonly property color fill: Qt.alpha(root.colAccent, 0.28)
                readonly property color rim: Qt.alpha(root.colAccent, 0.45)
                x: 14
                y: parent.height - height - 14
                width: parent.width - 28
                height: root.manualUser ? 366 : 300 // Room for the username too when it's typed in
                Rectangle {
                    anchors.fill: parent
                    radius: 32
                    border { width: 1; color: drawer.rim }
                    gradient: Gradient {
                        GradientStop { position: 0; color: drawer.fill }
                        GradientStop { position: 0.55; color: Qt.alpha(root.colAccent, 0.08) }
                        GradientStop { position: 1; color: root.ink(0.04) }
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
            Item { // Your picture in a fine ring: switches users when there are several
                id: face
                anchors.horizontalCenter: parent.horizontalCenter
                y: drawer.y - drawer.rise
                width: 114
                height: 114
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border { width: 2; color: root.colAccent }
                    Behavior on border.color { ColorAnimation { duration: 150 } }
                }
                Avatar { anchors.centerIn: parent; size: 96; source: root.manualUser ? "" : root.userIcon }
                MouseArea {
                    anchors.fill: parent
                    enabled: userModel.count > 1
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.openPopup = root.openPopup === "users" ? "" : "users"
                }
            }
            Row { // The greeting with your name (or what went wrong); the arrows switch users
                id: greetingRow
                anchors.horizontalCenter: parent.horizontalCenter
                y: face.y + 120
                spacing: 6
                Label {
                    width: Math.min(implicitWidth, you.width - 100)
                    elide: Text.ElideRight
                    text: root.failed ? "Incorrect password"
                        : root.manualUser ? root.greeting()
                        : `${root.greeting()}, ${root.userRealName || root.userName}`
                    color: root.failed ? root.colError : root.colOnSurface
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                Icon {
                    visible: userModel.count > 1 && !root.failed
                    anchors.verticalCenter: parent.verticalCenter
                    text: "unfold_more"
                    color: root.colOnSurfaceVariant
                    font.pixelSize: 20
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openPopup = root.openPopup === "users" ? "" : "users"
                    }
                }
            }

            Rectangle { // The username, typed in when there's no list of users
                id: userField
                visible: root.manualUser
                anchors.horizontalCenter: parent.horizontalCenter
                y: face.y + 164
                width: parent.width - 72
                height: 56
                radius: 28
                color: Qt.alpha(root.colBackground, 0.7)
                border { width: 1.5; color: Qt.alpha(root.colAccent, manualUserInput.activeFocus ? 0.65 : 0.3) }
                MouseArea { anchors.fill: parent; onClicked: manualUserInput.forceActiveFocus() }
                Icon { id: userIcon; x: 18; anchors.verticalCenter: parent.verticalCenter; text: "person"; filled: true; color: root.colAccent; font.pixelSize: 20 }
                TextInput {
                    id: manualUserInput
                    anchors { left: userIcon.right; leftMargin: 10; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                    color: root.colOnSurface
                    font.family: fontMain.name
                    font.variableAxes: root.mainAxes
                    font.pixelSize: 16
                    selectionColor: root.colSecondaryContainer
                    clip: true
                    onAccepted: passwordInput.forceActiveFocus()
                    Label {
                        visible: !parent.text
                        text: "Username"
                        color: root.colOnSurfaceVariant
                        font.pixelSize: 16
                    }
                }
            }

            // The field: a rimmed capsule, its rim lit while you type, the accent disc to sign in
            Rectangle {
                id: field
                anchors.horizontalCenter: parent.horizontalCenter
                y: face.y + (root.manualUser ? 230 : 164)
                width: parent.width - 72
                height: 56
                radius: 28
                color: Qt.alpha(root.colBackground, 0.7)
                border { width: 1.5; color: Qt.alpha(root.colAccent, passwordInput.activeFocus || root.failed ? 0.65 : 0.3) }
                MouseArea { anchors.fill: parent; onClicked: root.focusPassword() }
                Icon { id: lockIcon; x: 18; anchors.verticalCenter: parent.verticalCenter; text: root.failed ? "lock_reset" : "lock"; filled: true; color: root.colAccent; font.pixelSize: 20 }

                TextInput {
                    id: passwordInput
                    anchors { left: lockIcon.right; leftMargin: 10; right: capsBadge.visible ? capsBadge.left : confirmButton.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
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
                    color: root.failed ? root.colError : root.colOnSurfaceVariant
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

                Rectangle {
                    id: confirmButton
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    width: 44; height: 44
                    radius: 22
                    readonly property color base: root.colAccent
                    color: confirmMouse.pressed ? Qt.darker(base, 1.08)
                         : confirmMouse.containsMouse ? Qt.lighter(base, 1.06) : base
                    scale: confirmMouse.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveFastSpatial } }
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Icon {
                        anchors.centerIn: parent
                        text: root.busy ? "progress_activity" : "arrow_forward"
                        filled: true
                        color: root.failed ? root.colBackground : root.colOnPrimary
                        font.pixelSize: 21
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

        // ── Along the foot: keyboard layout and battery, the power buttons ──
        Row {
            x: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            spacing: 3
            SegButton { // The keyboard layout: a click switches to the next one, when there are more
                width: layoutRow.implicitWidth + 32
                height: 34
                rl: 17
                rr: root.batteryPercent >= 0 ? 8 : 17
                enabled: keyboard.layouts.length > 1
                onClicked: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                Row {
                    id: layoutRow
                    anchors.centerIn: parent
                    spacing: 6
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: "keyboard_alt"; filled: true; color: root.colPrimary; font.pixelSize: 16 }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            const l = keyboard.layouts[keyboard.currentLayout]
                            return l ? (l.longName.toLowerCase().indexOf("dvorak") >= 0 ? "dvorak" : l.shortName) : "us"
                        }
                        color: root.colOnSurface
                        font.pixelSize: 14
                    }
                }
            }
            Seg { // Battery (laptops)
                visible: root.batteryPercent >= 0
                readonly property bool warn: root.batteryPercent <= 20 && !root.batteryCharging
                width: batteryRow.implicitWidth + 32
                height: 34
                rr: 17
                Row {
                    id: batteryRow
                    anchors.centerIn: parent
                    spacing: 5
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: root.batteryCharging ? "bolt" : "battery_android_full"; filled: true; color: parent.parent.warn ? root.colError : root.colPrimary; font.pixelSize: 16 }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: root.batteryPercent + "%"; color: parent.parent.warn ? root.colError : root.colOnSurface; font.pixelSize: 14 }
                }
            }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            spacing: 3
            readonly property var shown: [sddm.canSuspend, sddm.canReboot, sddm.canPowerOff]
            readonly property int first: shown.indexOf(true)
            readonly property int last: shown.lastIndexOf(true)
            SegButton { visible: sddm.canSuspend; width: 40; height: 34; rl: parent.first === 0 ? 17 : 8; rr: parent.last === 0 ? 17 : 8; icon: "bedtime"; onClicked: sddm.suspend() }
            SegButton { visible: sddm.canReboot; width: 40; height: 34; rl: parent.first === 1 ? 17 : 8; rr: parent.last === 1 ? 17 : 8; icon: "restart_alt"; onClicked: sddm.reboot() }
            SegButton { visible: sddm.canPowerOff; width: 40; height: 34; rl: parent.first === 2 ? 17 : 8; rr: 17; icon: "power_settings_new"; danger: true; onClicked: sddm.powerOff() }
        }

        // ════════════════════════ Popups, in the panel ════════════════════════
        PopupCard { // Rises over your picture
            shown: root.openPopup === "users"
            x: (panel.width - width) / 2
            y: face.y - height - 10 + (shown ? 0 : 12)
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

        PopupCard { // Rises over the session row
            shown: root.openPopup === "sessions"
            x: (panel.width - width) / 2
            y: well.y + rows.y + sessionRow.y - height - 8 + (shown ? 0 : 12)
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

    component BigDigits: Text {
        font.family: fontExpressive.name
        font.pixelSize: 176
        font.weight: Font.DemiBold
        color: root.colOnSurface
        renderType: Text.NativeRendering
    }

    // A rimmed piece, as the shell's bar segments and the calendar's rows: joined ones sit 3 px apart, outer ends round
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
        color: lit ? Qt.alpha(root.colPrimary, hovered ? 0.3 : 0.22)
            : danger && hovered ? Qt.alpha(root.colError, 0.25)
            : root.ink(hovered ? 0.1 : 0.05)
        border { width: 1; color: lit ? Qt.alpha(root.colPrimary, 0.55) : root.ink(0.09) }
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    // A segment you can press: an icon (or its own contents), lit while its list is open
    component SegButton: Seg {
        id: segButton
        property string icon
        signal clicked()
        hovered: segMouse.containsMouse && enabled
        scale: segMouse.pressed && enabled ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveFastSpatial } }
        Icon {
            visible: segButton.icon !== ""
            anchors.centerIn: parent
            text: segButton.icon
            filled: true
            color: segButton.danger && segButton.hovered ? root.colError : root.colOnSurface
            font.pixelSize: 17
        }
        MouseArea {
            id: segMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: segButton.enabled
            cursorShape: segButton.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: segButton.clicked()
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
        radius: 20
        color: root.colContainer
        border.width: 1
        border.color: root.ink(0.14)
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
        radius: 12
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
