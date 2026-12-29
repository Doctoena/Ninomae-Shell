// Ninomae SDDM greeter, the twin of the shell's lock screen (modules/lock/LockSurface.qml): a solid frame around the
// wallpaper, thick at the foot, and everything sits in it. In the foot: the time with the day and this computer, you with
// the password field in the middle, and the session (a click opens the list). Two tabs hang into the picture from the
// frame's top: what PAM says on the left, when it says something, and keyboard layout, battery and power on the right.
// Colors come from theme.conf, which matugen regenerates from the wallpaper.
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
    FontLoader { id: fontNumbers; source: "fonts/Rubik.ttf" }
    FontLoader { id: fontIcons; source: "fonts/MaterialSymbolsRounded.ttf" }
    // Same Roboto Flex tuning as quickshell's Appearance.font.variableAxes.main
    readonly property var mainAxes: ({ "YTUC": 716, "YTFI": 716, "YTAS": 716, "YTLC": 490, "XTRA": 488, "wdth": 105, "GRAD": 175, "wght": 350 })

    // ── Motion: the shell's drawer and expressive curves ──
    readonly property var curveDrawerOpen: [0.12, 0.9, 0.22, 1.08, 1, 1]
    readonly property var curveFastSpatial: [0.42, 1.67, 0.21, 0.90, 1, 1]
    readonly property var curveEffects: [0.34, 0.80, 0.34, 1.00, 1, 1]
    readonly property var curveAccel: [0.3, 0, 0.8, 0.15, 1, 1]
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
    // Smaller screens: the frame and all in it a size down rather than squeezed
    readonly property real k: Math.min(1, width / 1780, height / 900)
    // On a screen wider than this shape the foot's ends keep to its middle, as the bar's (GlobalStates.barInsetOn;
    // sync-theme.sh writes it from Settings)
    readonly property real middleInset: {
        const shape = { "21:9": 43 / 18, "16:9": 16 / 9 }[String(config.wideMiddle || "")]
        const inset = shape ? Math.round((width - height * shape) / 2) : 0
        return inset >= 100 ? inset : 0
    }
    // The frame: 0 past the screen's edges, 1 in place
    property real framed: revealed ? 1 : 0
    Behavior on framed { NumberAnimation { duration: root.revealed ? 800 : 260; easing.type: Easing.BezierSpline; easing.bezierCurve: root.revealed ? root.curveDecel : root.curveAccel } }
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

    // Native rendering is sharpest, but breaks up when it's scaled
    readonly property int textRender: k < 1 ? Text.QtRendering : Text.NativeRendering

    // ════════════════════════ The wallpaper ════════════════════════
    Rectangle { anchors.fill: parent; color: root.colBackground }

    // It settles from a slight zoom. Blurred when theme.conf says so
    property real wallpaperScale: revealed ? 1.0 : 1.08
    Behavior on wallpaperScale { NumberAnimation { duration: 1600; easing.type: Easing.BezierSpline; easing.bezierCurve: root.curveDecel } }
    Image {
        id: wallpaper
        anchors.fill: parent
        source: config.background
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        visible: root.blurAmount <= 0 // The blur draws it then
        scale: root.wallpaperScale
        Behavior on opacity { NumberAnimation { duration: 600 } }
    }
    MultiEffect {
        anchors.fill: parent
        visible: root.blurAmount > 0 && wallpaper.status === Image.Ready
        source: wallpaper
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 64
        blur: root.blurAmount
        opacity: wallpaper.opacity
        scale: root.wallpaperScale
    }
    Rectangle { // An even dim, only when theme.conf asks for one
        anchors.fill: parent
        visible: root.dimAmount > 0
        color: root.colBackground
        opacity: root.dimAmount
    }

    // Clicking empty space closes popups and returns focus to the password field
    MouseArea {
        anchors.fill: parent
        onClicked: { root.openPopup = ""; root.focusPassword() }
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
        border { width: thick; color: root.colBackground }
    }

    // ── Top left: what PAM says, when it says something ──
    FrameTab {
        visible: root.infoMessage !== ""
        width: noticeRow.width + 22 + 20
        Row {
            id: noticeRow
            x: 22
            y: 12
            height: 28
            spacing: 10
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "info"; filled: true; color: root.colPrimary; font.pixelSize: 20 }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, root.width / root.k * 0.5)
                elide: Text.ElideRight
                text: root.infoMessage.trim().replace(/\s*\n\s*/g, " ")
                color: root.colOnSurface
                font.pixelSize: 16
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
            readonly property var shown: [sddm.canSuspend, sddm.canReboot, sddm.canPowerOff]
            readonly property int first: shown.indexOf(true)
            readonly property int last: shown.lastIndexOf(true)
            PieceButton { // The keyboard layout: a click switches to the next one, when there are more
                width: layoutRow.implicitWidth + 32
                height: 44
                rl: 22
                rr: root.batteryPercent >= 0 ? 6 : 22
                enabled: keyboard.layouts.length > 1
                onClicked: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                Row {
                    id: layoutRow
                    anchors.centerIn: parent
                    spacing: 8
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: "keyboard_alt"; filled: true; color: root.colOnSurfaceVariant; font.pixelSize: 19 }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            const l = keyboard.layouts[keyboard.currentLayout]
                            return l ? (l.longName.toLowerCase().indexOf("dvorak") >= 0 ? "dvorak" : l.shortName) : "us"
                        }
                        color: root.colOnSurface
                        font.pixelSize: 15
                    }
                }
            }
            Piece { // Battery (laptops)
                id: battery
                visible: root.batteryPercent >= 0
                readonly property bool warn: root.batteryPercent <= 20 && !root.batteryCharging
                width: batteryRow.implicitWidth + 32
                height: 44
                rr: 22
                tinted: warn
                tone: root.colError
                Row {
                    id: batteryRow
                    anchors.centerIn: parent
                    spacing: 8
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: root.batteryCharging ? "bolt" : "battery_android_full"; filled: true; color: battery.warn ? root.colError : root.colOnSurfaceVariant; font.pixelSize: 19 }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: root.batteryPercent + "%"; color: battery.warn ? root.colError : root.colOnSurface; font.pixelSize: 15 }
                }
            }
            Item { width: 8; height: 1; visible: toolRow.first >= 0 }
            PieceButton { visible: sddm.canSuspend; width: 50; height: 44; rl: toolRow.first === 0 ? 22 : 6; rr: toolRow.last === 0 ? 22 : 6; icon: "bedtime"; onClicked: sddm.suspend() }
            PieceButton { visible: sddm.canReboot; width: 50; height: 44; rl: toolRow.first === 1 ? 22 : 6; rr: toolRow.last === 1 ? 22 : 6; icon: "restart_alt"; onClicked: sddm.reboot() }
            PieceButton { visible: sddm.canPowerOff; width: 50; height: 44; rl: toolRow.first === 2 ? 22 : 6; rr: 22; icon: "power_settings_new"; danger: true; onClicked: sddm.powerOff() }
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
        readonly property real margin: 36 + root.middleInset / root.k
        MouseArea { anchors.fill: parent; onClicked: { root.openPopup = ""; root.focusPassword() } }

        // ── The time, the day and the computer you're signing in to ──
        Row {
            x: foot.margin
            height: parent.height
            spacing: 20
            Row { // 11:19, the colon in the accent
                id: bigTime
                readonly property string text: root.clock12 ? Qt.formatTime(root.now, "h:mm AP").replace(/\s*[AaPp][Mm]$/, "") : Qt.formatTime(root.now, "hh:mm")
                readonly property int colon: text.indexOf(":")
                anchors.verticalCenter: parent.verticalCenter
                BigDigits { text: bigTime.colon < 0 ? bigTime.text : bigTime.text.slice(0, bigTime.colon) }
                BigDigits { visible: bigTime.colon >= 0; text: ":"; color: root.colPrimary }
                BigDigits { visible: bigTime.colon >= 0; text: bigTime.text.slice(bigTime.colon + 1) }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Label { text: Qt.formatDate(root.now, "dddd d MMMM"); color: root.colOnSurface; font.pixelSize: 18; font.weight: Font.DemiBold }
                Row {
                    spacing: 7
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: "computer"; filled: true; color: root.colPrimary; font.pixelSize: 18 }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 210)
                        elide: Text.ElideRight
                        text: sddm.hostName || "This computer"
                        color: root.colOnSurfaceVariant
                        font.pixelSize: 15
                    }
                }
            }
        }

        // ── You: your picture and the greeting, the field, sign in. It shakes on a wrong password ──
        Row {
            id: you
            anchors.centerIn: parent
            spacing: 3
            transform: Translate { x: root.shakeOffset }
            PieceButton { // Switches users when there are several
                visible: !root.manualUser
                width: 250
                height: 72
                rl: 36
                enabled: userModel.count > 1
                onClicked: root.openPopup = root.openPopup === "users" ? "" : "users"
                Avatar { x: 8; y: 8; size: 56; source: root.userIcon }
                Column {
                    x: 76
                    width: parent.width - x - (userModel.count > 1 ? 40 : 10)
                    anchors.verticalCenter: parent.verticalCenter
                    Label { width: parent.width; elide: Text.ElideRight; text: root.greeting(); color: root.colOnSurfaceVariant; font.pixelSize: 13 }
                    Label { width: parent.width; elide: Text.ElideRight; text: root.userRealName || root.userName; color: root.colOnSurface; font.pixelSize: 18; font.weight: Font.DemiBold }
                }
                Icon {
                    visible: userModel.count > 1
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: "unfold_more"
                    color: root.colOnSurfaceVariant
                    font.pixelSize: 20
                }
            }
            Piece { // Or the username, typed in when there's no list of users
                visible: root.manualUser
                width: 250
                height: 72
                rl: 36
                MouseArea { anchors.fill: parent; onClicked: manualUserInput.forceActiveFocus() }
                Icon { id: userIcon; x: 24; anchors.verticalCenter: parent.verticalCenter; text: "person"; filled: true; color: root.colAccent; font.pixelSize: 22 }
                TextInput {
                    id: manualUserInput
                    anchors { left: userIcon.right; leftMargin: 10; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    color: root.colOnSurface
                    font.family: fontMain.name
                    font.variableAxes: root.mainAxes
                    font.pixelSize: 16
                    renderType: root.textRender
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
            Piece {
                id: field
                width: 330
                height: 72
                tinted: root.failed
                tone: root.colAccent
                MouseArea { anchors.fill: parent; onClicked: root.focusPassword() }
                Icon { id: lockIcon; x: 20; anchors.verticalCenter: parent.verticalCenter; text: root.failed ? "lock_reset" : "lock"; filled: true; color: root.colAccent; font.pixelSize: 22 }

                TextInput {
                    id: passwordInput
                    anchors { left: lockIcon.right; leftMargin: 10; right: capsBadge.visible ? capsBadge.left : parent.right; rightMargin: capsBadge.visible ? 10 : 20; verticalCenter: parent.verticalCenter }
                    height: 26
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    renderType: root.textRender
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
                    text: root.busy ? "Signing in…" : root.failed ? "Wrong password, try again" : "Password"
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
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    width: 30; height: 30; radius: 15
                    color: Qt.alpha(root.colError, 0.18)
                    Icon { anchors.centerIn: parent; text: "keyboard_capslock"; color: root.colError; font.pixelSize: 17 }
                }
            }
            PieceButton {
                width: 84
                height: 72
                rr: 36
                solid: true
                tone: root.colAccent
                iconSize: 28
                spinning: root.busy
                icon: root.busy ? "progress_activity" : "arrow_forward"
                enabled: !root.busy
                onClicked: root.login()
            }
        }

        // ── The session: opens the list when there's more than one ──
        PieceButton {
            id: sessionPiece
            anchors { right: parent.right; rightMargin: foot.margin; verticalCenter: parent.verticalCenter }
            width: 280
            height: 72
            rl: 22
            rr: 22
            tinted: root.openPopup === "sessions"
            enabled: sessionModel.count > 1
            onClicked: root.openPopup = root.openPopup === "sessions" ? "" : "sessions"
            Icon { x: 20; anchors.verticalCenter: parent.verticalCenter; text: "desktop_windows"; filled: true; color: root.colPrimary; font.pixelSize: 22 }
            Column {
                x: 58
                width: parent.width - x - 48
                anchors.verticalCenter: parent.verticalCenter
                Label { text: "Session"; color: root.colOnSurfaceVariant; font.pixelSize: 13 }
                Label { width: parent.width; elide: Text.ElideRight; text: root.sessionName; color: root.colOnSurface; font.pixelSize: 16; font.weight: Font.DemiBold }
            }
            Icon {
                anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                visible: sessionModel.count > 1
                text: "unfold_more"
                color: root.colOnSurfaceVariant
                font.pixelSize: 20
            }
        }

        // ── The lists, rising out of the foot over the picture ──
        PopupCard {
            shown: root.openPopup === "users"
            x: you.x
            y: -height - 10 + (shown ? 0 : 12)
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
        PopupCard {
            shown: root.openPopup === "sessions"
            x: sessionPiece.x + sessionPiece.width - width
            y: -height - 10 + (shown ? 0 : 12)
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
        renderType: root.textRender
    }

    // Same approach as quickshell's MaterialSymbol: curve rendering avoids artifacts on filled glyphs
    component Icon: Text {
        property bool filled: false
        renderType: filled || root.k < 1 ? Text.CurveRendering : Text.NativeRendering
        font.family: fontIcons.name
        font.hintingPreference: Font.PreferFullHinting
        font.variableAxes: ({ "FILL": filled ? 1 : 0, "opsz": 24 })
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    component BigDigits: Text {
        font.family: fontNumbers.name
        font.variableAxes: ({ "wght": 300 })
        font.pixelSize: 88
        color: root.colOnSurface
        renderType: root.textRender
    }

    // The curve where the frame's edges meet: the frame's colour filling a square but for a quarter circle
    component Curve: Item {
        property bool atRight: false // In its top right corner instead of the top left
        width: 26
        height: 26
        clip: true
        Rectangle {
            x: parent.atRight ? -46 : -20
            y: -20
            width: 92
            height: 92
            radius: 46
            color: "transparent"
            border { width: 20; color: root.colBackground }
        }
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
        color: root.colBackground
        scale: root.k
        transformOrigin: atRight ? Item.TopRight : Item.TopLeft
        Curve { x: tab.atRight ? -width : tab.width; atRight: tab.atRight } // Beside it, along the top
        Curve { x: tab.atRight ? tab.width - width : 0; y: tab.height; atRight: tab.atRight } // Under it, along the side
    }

    // A flat piece, as the bar's and the drawers': joined ones sit 3 px apart, the outer ends round
    component Piece: Rectangle {
        property bool tinted: false
        property bool solid: false
        property bool hovered: false
        property color tone: root.colPrimary
        property real rl: 6
        property real rr: 6
        topLeftRadius: rl
        bottomLeftRadius: rl
        topRightRadius: rr
        bottomRightRadius: rr
        color: solid ? (hovered ? Qt.lighter(tone, 1.06) : tone)
            : tinted ? Qt.alpha(tone, hovered ? 0.28 : 0.21)
            : root.ink(hovered ? 0.11 : 0.065)
        border { width: solid ? 0 : 1; color: tinted ? Qt.alpha(tone, 0.3) : root.ink(0.09) }
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    // A piece you can press: an icon, or its own contents
    component PieceButton: Piece {
        id: pieceButton
        property string icon
        property int iconSize: 22
        property bool danger: false // Red while pointed at (shut down)
        property bool spinning: false
        readonly property bool warns: danger && hovered
        signal clicked()
        hovered: pieceMouse.containsMouse && enabled
        tinted: warns
        tone: warns ? root.colError : root.colPrimary
        Icon {
            id: pieceIcon
            visible: pieceButton.icon !== ""
            anchors.centerIn: parent
            text: pieceButton.icon
            filled: true
            color: pieceButton.solid ? (root.failed ? root.colBackground : root.colOnPrimary) : pieceButton.warns ? root.colError : root.colOnSurface
            font.pixelSize: pieceButton.iconSize
            RotationAnimator {
                target: pieceIcon
                running: pieceButton.spinning
                from: 0; to: 360; duration: 900
                loops: Animation.Infinite
                onStopped: pieceIcon.rotation = 0
            }
        }
        MouseArea {
            id: pieceMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: pieceButton.enabled
            cursorShape: pieceButton.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pieceButton.clicked()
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
