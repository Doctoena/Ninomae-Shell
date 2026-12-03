//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
// Tells the services they're in a window of their own, not the shell (no battery warnings or shutdown countdown)
//@ pragma Env NINOMAE_SETTINGS_APP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma Env QT_SCALE_FACTOR=1
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings
import qs.modules.welcome

// First-run setup (W3a): a small desktop on the left that shows what each step sets, live, and the steps, words and
// choices in a well on the right. Opened at login until it's finished or skipped (services/FirstRunExperience.qml),
// at the step it was left on; and again from Settings → About or `ninomae setup`. Every choice applies straight away
ApplicationWindow {
    id: root
    readonly property string userState: FileUtils.trimFileProtocol(`${Directories.state}/user`)
    readonly property string doneFile: `${userState}/first_run.txt`
    readonly property string stepFile: `${userState}/welcome_step.txt`
    readonly property var steps: [
        { name: Translation.tr("Welcome"), icon: "waving_hand", title: Translation.tr("Welcome, %1").arg(SystemInfo.username),
            about: Translation.tr("A desktop that takes its colours from your wallpaper. A few quick choices and you're set, in about two minutes.") },
        { name: Translation.tr("Look"), icon: "palette", title: Translation.tr("Make it yours"),
            about: Translation.tr("The shell, your apps, the browser and the login screen take their colours from the wallpaper") },
        { name: Translation.tr("Input"), icon: "mouse", title: Translation.tr("Screens and input"),
            about: Translation.tr("How big things are, and how the mouse and keyboard feel") },
        { name: Translation.tr("Layout"), icon: "dashboard", title: Translation.tr("Arrange your windows"),
            about: TilingLayouts.about(TilingLayouts.chosen) },
        { name: Translation.tr("Time"), icon: "schedule", title: Translation.tr("Time and weather"),
            about: Translation.tr("On the bar, the lock screen and in the clock drawer") },
        { name: Translation.tr("Gaming"), icon: "sports_esports", title: Translation.tr("Built for games"),
            about: Translation.tr("Your Steam, Lutris and other games in one launcher") },
        { name: Translation.tr("Basics"), icon: "keyboard", title: Translation.tr("Getting around"),
            about: Translation.tr("Point at one to see its keys") }
    ]
    readonly property int last: steps.length - 1
    property int current: 0
    property bool finishedBefore: false // Run again: closing it needs no question
    property bool asking: false // Closing part way: what then?
    onKeysPageChanged: { hoverKeys = []; panel.contentY = 0; }
    property int keysPage: 0 // Basics: windows, then the shell
    property var hoverKeys: []
    property var monitors: []
    property bool hasTouchpad: false
    readonly property bool typing: activeFocusItem instanceof TextInput // In the city: Enter isn't Next

    visible: true
    title: Translation.tr("Ninomae Welcome")
    width: 1240 // As the window rule "welcome" floats it
    height: 744
    minimumWidth: 900
    minimumHeight: 620
    readonly property bool glass: true // As Settings: the rows and fields read it
    color: Appearance.colors.colWindowGlass
    flags: snapshotDir !== "" ? Qt.Window | Qt.WindowTransparentForInput : Qt.Window
    onClosing: Qt.quit() // Closed by the compositor: not finished, so it's back at the next login
    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme();
        Config.readWriteDelay = 0; // Each choice sets one option at a time, no need to batch
    }
    onCurrentChanged: {
        asking = false;
        hoverKeys = [];
        panel.contentY = 0;
        if (snapshotDir === "" && !finishedBefore) stepView.setText(String(current));
    }

    function go(i) { root.current = Math.max(0, Math.min(root.last, i)); }
    function next() {
        if (root.asking) return;
        if (root.current < root.last) root.go(root.current + 1);
        else if (root.keysPage === 0) root.keysPage = 1;
        else root.finish();
    }
    function back() {
        if (root.current === root.last && root.keysPage > 0) root.keysPage = 0;
        else root.go(root.current - 1);
    }
    function leave() { // Esc, ✕
        if (root.finishedBefore) root.later();
        else root.asking = !root.asking;
    }
    function later() { Qt.quit(); }
    // Done for good. Written by a detached shell, so it completes though the window is closing
    function finish() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && echo "Setup has been finished or skipped" > "$1"; rm -f "$2"', "welcome", root.doneFile, root.stepFile]);
        Qt.quit();
    }
    function settings(page) { Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh"), page]); }
    // The live shortcut for a bind, by its description in keybinds.lua ("Category: Comment"), so the rows show the
    // right keys for the keyboard layout
    function bindFor(category, comment) {
        for (const column of HyprlandKeybinds.keybinds.children ?? [])
            for (const section of column.children ?? [])
                if (section.name === category)
                    for (const kb of section.keybinds)
                        if (kb.comment === comment) return [...kb.mods, root.keyLabel(kb.key)];
        return [];
    }
    function keyLabel(key) {
        const names = { "Return": "Enter", "Slash": "/", "Delete": "Del", "Semicolon": ";", "Apostrophe": "'", "Period": ".",
                        "Comma": ",", "Escape": "Esc", "grave": "`", "Left": "←", "Right": "→", "Up": "↑", "Down": "↓", "mouse:272": Translation.tr("drag") };
        return names[key] ?? key;
    }

    FileView {
        path: root.doneFile
        printErrors: false
        onLoaded: { // Run again: from the beginning, whichever of the two files is read first
            root.finishedBefore = true;
            if (root.snapshotDir === "") root.go(0);
        }
    }
    FileView { // The step it was left on
        id: stepView
        path: root.stepFile
        printErrors: false
        onLoaded: if (root.snapshotDir === "" && !root.finishedBefore && root.current === 0) root.go(Number(text()) || 0)
    }
    Process { // Screens and whether there's a touchpad; again whenever the window comes back (from Settings → Display)
        id: devices
        running: true
        command: ["sh", "-c", 'printf "{\\"m\\":%s,\\"d\\":%s}" "$(hyprctl -j monitors)" "$(hyprctl -j devices)"']
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const all = JSON.parse(text);
                    root.monitors = all.m;
                    root.hasTouchpad = all.d.mice.some(m => m.name.includes("touchpad"));
                } catch (e) {}
            }
        }
    }
    onActiveChanged: if (active) devices.running = true
    Shortcut { sequences: ["Escape"]; onActivated: root.leave() }
    Shortcut { sequences: ["Return", "Enter"]; enabled: !root.typing; onActivated: root.next() }
    Shortcut { sequence: "Ctrl+PgDown"; onActivated: root.go(root.current + 1) }
    Shortcut { sequence: "Ctrl+PgUp"; onActivated: root.back() }

    // For checking the design: NINOMAE_WELCOME_SNAPSHOT=/dir renders every step to /dir/page-N.png and quits
    readonly property string snapshotDir: Quickshell.env("NINOMAE_WELCOME_SNAPSHOT") ?? ""
    property int shot: -1
    Timer {
        running: root.snapshotDir !== ""
        interval: 2200
        repeat: true
        onTriggered: {
            const n = root.shot; // Shown since the last tick: capture it, then on to the next
            const onward = () => {
                root.shot = n + 1;
                if (root.shot <= root.last) root.current = root.shot;
                else if (root.shot === root.last + 1) root.keysPage = 1;
                else if (root.shot === root.last + 2) root.asking = true;
                else { stop(); quitTimer.start(); }
            };
            if (n < 0) onward();
            else frame.grabToImage(r => { r.saveToFile(`${root.snapshotDir}/page-${n + 1}.png`); onward(); });
        }
    }
    Timer { id: quitTimer; interval: 900; onTriggered: Qt.quit() }

    Item { // Everything visible (one item, so it can also be rendered to an image)
        id: frame
        anchors.fill: parent
        Rectangle { visible: root.snapshotDir !== ""; anchors.fill: parent; color: Appearance.colors.colLayer0 }
        EdgeLight { anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 160; rightMargin: 160 } strength: 0.4 }

        Scene {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: well.left; margins: 12 }
            step: root.current
            monitors: root.monitors
            // What's pointed at, else the page's first
            litKeys: root.hoverKeys.length > 0 ? root.hoverKeys : root.keysPage === 0 ? root.bindFor("Apps", "Terminal") : root.bindFor("Shell", "Toggle overview/launcher")
        }
        GlassWell {
            id: well
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 12 }
            width: Math.max(420, Math.min(500, root.width * 0.41))
            radius: 22

            Rectangle { // The steps
                id: stepBar
                anchors { left: parent.left; top: parent.top; right: close.left; leftMargin: 18; topMargin: 18; rightMargin: 10 }
                height: 46
                radius: 23
                color: Appearance.recess(0.25)
                border { width: 1; color: Appearance.ink(0.1) }
                RowLayout {
                    anchors { fill: parent; margins: 3 }
                    spacing: 0
                    Repeater {
                        model: root.steps
                        RippleButton {
                            id: stepButton
                            required property var modelData
                            required property int index
                            readonly property bool here: index === root.current
                            Layout.fillWidth: !here
                            Layout.preferredWidth: here ? stepName.implicitWidth + 56 : 30
                            Layout.fillHeight: true
                            padding: 0
                            horizontalPadding: 0
                            buttonRadius: height / 2
                            colBackground: "transparent"
                            colBackgroundHover: Appearance.ink(0.08)
                            colRipple: Appearance.ink(0.16)
                            onClicked: root.go(index)
                            contentItem: Item {
                                LitCapsule { anchors.fill: parent; visible: stepButton.here; strength: 1.8 }
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 7
                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: stepButton.index < root.current ? "check" : stepButton.modelData.icon
                                        iconSize: 18
                                        fill: stepButton.here ? 1 : 0
                                        color: stepButton.here ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                                    }
                                    StyledText {
                                        id: stepName
                                        visible: stepButton.here
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: stepButton.modelData.name
                                        font.pixelSize: Appearance.font.pixelSize.smallie
                                        font.weight: Font.Medium
                                        color: Appearance.colors.colInk
                                    }
                                }
                            }
                            StyledToolTip { extraVisibleCondition: stepButton.hovered && !stepButton.here; text: stepButton.modelData.name }
                        }
                    }
                }
            }
            RippleButton {
                id: close
                anchors { right: parent.right; rightMargin: 18; verticalCenter: stepBar.verticalCenter }
                implicitWidth: 36; implicitHeight: 36
                padding: 0
                buttonRadius: 18
                colBackground: Appearance.ink(0.04)
                colBackgroundHover: Appearance.ink(0.1)
                colRipple: Appearance.ink(0.16)
                onClicked: root.leave()
                contentItem: Item { MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 18; color: Appearance.colors.colOnLayer1 } }
            }

            component Step: Loader { // A step's choices: built when it's first shown, then kept
                property int at
                property bool seen: false
                readonly property bool here: root.current === at
                onHereChanged: if (here) seen = true
                Component.onCompleted: if (here) seen = true
                Layout.fillWidth: true
                active: seen
                visible: here
            }
            StyledFlickable {
                id: panel
                anchors { left: parent.left; right: parent.right; top: stepBar.bottom; bottom: foot.top; leftMargin: 24; rightMargin: 24; topMargin: 22; bottomMargin: 12 }
                contentHeight: column.implicitHeight
                clip: true
                ColumnLayout {
                    id: column
                    width: panel.width
                    // The first step's words sit in the middle of the panel
                    y: root.current === 0 ? Math.max(0, (panel.height - implicitHeight) / 2 - 20) : 0
                    spacing: 10
                    Avatar { visible: root.current === 0; implicitWidth: 92; implicitHeight: 92; Layout.bottomMargin: 8; tooltipBeside: true }
                    StyledText {
                        visible: root.current === 0
                        text: "NINOMAE"
                        color: Appearance.colors.colPrimary
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        font.letterSpacing: 6
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: root.steps[root.current].title
                        font.family: Appearance.font.family.title
                        font.pixelSize: root.current === 0 ? 44 : 30
                        font.weight: root.current === 0 ? Font.Black : Font.Bold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.topMargin: -6
                        Layout.bottomMargin: 8
                        wrapMode: Text.Wrap
                        text: root.steps[root.current].about
                        font.pixelSize: root.current === 0 ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }

                    // 1 · Welcome
                    Step {
                        at: 0
                        sourceComponent: ColumnLayout {
                            spacing: 10
                            WelcomeRow {
                                visible: !Network.ethernet && Network.wifiStatus !== "connected"
                                symbol: "wifi_off"
                                text: Translation.tr("You're not online")
                                detail: Translation.tr("The weather and your games need it")
                                RippleButtonWithIcon { materialIcon: "wifi"; mainText: Translation.tr("Choose Wi-Fi"); onClicked: Quickshell.execDetached(["qs", "-c", "Ninomae", "ipc", "call", "controlCenter", "open", "wifi"]) }
                            }
                            WelcomeRow {
                                symbol: "account_circle"
                                text: Translation.tr("Your picture")
                                detail: Translation.tr("On the lock screen, login screen and sidebar")
                                RippleButtonWithIcon { materialIcon: "edit"; mainText: Translation.tr("Choose"); onClicked: Quickshell.execDetached([Quickshell.shellPath("scripts/set-avatar.sh")]) }
                            }
                        }
                    }

                    // 2 · Look
                    Step {
                        at: 1
                        sourceComponent: ColumnLayout {
                            spacing: 10
                            WelcomeRow {
                                symbol: "contrast"
                                text: Translation.tr("Light or dark")
                                ConfigSelectionArray {
                                    Layout.fillWidth: false
                                    currentValue: Appearance.m3colors.darkmode
                                    onSelected: dark => Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath, "--mode", dark ? "dark" : "light", "--noswitch"])
                                    options: [{ displayName: Translation.tr("Light"), icon: "light_mode", value: false }, { displayName: Translation.tr("Dark"), icon: "dark_mode", value: true }]
                                }
                            }
                            WelcomeRow { symbol: "blur_on"; text: Translation.tr("Glass panels"); detail: Translation.tr("What's behind shows through, blurred"); option: "appearance.glass" }
                            WallpaperTiles { Layout.fillWidth: true }
                        }
                    }

                    // 3 · Screens and input
                    Step {
                        at: 2
                        sourceComponent: ColumnLayout {
                            spacing: 10
                            WelcomeRow {
                                symbol: "monitor"
                                text: Translation.tr("Screens")
                                detail: Translation.tr("Scale, refresh rate and arrangement")
                                RippleButtonWithIcon { materialIcon: "tune"; mainText: Translation.tr("Change"); onClicked: root.settings("Display") }
                            }
                            WelcomeRow {
                                symbol: "keyboard"
                                text: Translation.tr("Keyboard layout")
                                detail: KeyboardLayout.current
                                RippleButtonWithIcon { materialIcon: "tune"; mainText: Translation.tr("Change"); onClicked: root.settings("Input") }
                            }
                            WelcomeRow { visible: root.hasTouchpad; symbol: "touchpad_mouse"; text: Translation.tr("Natural scrolling"); detail: Translation.tr("Touchpad: the page follows your fingers"); option: "input.touchpad.naturalScroll" }
                            WelcomeRow { visible: root.hasTouchpad; symbol: "touch_app"; text: Translation.tr("Tap to click"); option: "input.touchpad.tapToClick" }
                            WelcomeRow {
                                symbol: "mouse"
                                text: Translation.tr("Mouse acceleration")
                                ConfigSelectionArray {
                                    Layout.fillWidth: false
                                    option: "input.mouse.accelProfile"
                                    options: [{ displayName: Translation.tr("Off"), value: "flat" }, { displayName: Translation.tr("On"), value: "adaptive" }]
                                }
                            }
                            WelcomeRow {
                                symbol: "speed"
                                text: Translation.tr("Pointer speed")
                                ConfigSelectionArray {
                                    Layout.fillWidth: false
                                    option: "input.mouse.sensitivity"
                                    options: [{ displayName: Translation.tr("Slow"), value: -0.5 }, { displayName: Translation.tr("Normal"), value: 0 }, { displayName: Translation.tr("Fast"), value: 0.5 }]
                                }
                            }
                        }
                    }

                    // 4 · Layout
                    Step {
                        at: 3
                        sourceComponent: ColumnLayout {
                            spacing: 10
                            LayoutTiles { Layout.fillWidth: true }
                            WelcomeRow {
                                symbol: "toast"
                                text: Translation.tr("Bar")
                                ConfigSelectionArray {
                                    Layout.fillWidth: false
                                    option: "bar.cornerStyle"
                                    options: [{ displayName: Translation.tr("Hug"), value: 0 }, { displayName: Translation.tr("Float"), value: 1 }, { displayName: Translation.tr("Square"), value: 2 }]
                                }
                            }
                            WelcomeRow {
                                symbol: "swap_vert"
                                text: Translation.tr("Position")
                                ConfigSelectionArray {
                                    Layout.fillWidth: false
                                    option: "bar.bottom"
                                    options: [{ displayName: Translation.tr("Top"), icon: "arrow_upward", value: false }, { displayName: Translation.tr("Bottom"), icon: "arrow_downward", value: true }]
                                }
                            }
                        }
                    }

                    // 5 · Time and weather
                    Step {
                        at: 4
                        sourceComponent: ColumnLayout {
                            spacing: 10
                            WelcomeRow {
                                symbol: "schedule"
                                text: Translation.tr("Clock")
                                ConfigSelectionArray {
                                    Layout.fillWidth: false
                                    option: "time.format"
                                    options: [{ displayName: Translation.tr("12-hour"), value: "h:mm AP" }, { displayName: Translation.tr("24-hour"), value: "HH:mm" }]
                                }
                            }
                            WelcomeRow {
                                symbol: "event"
                                text: Translation.tr("Date")
                                ConfigSelectionArray {
                                    Layout.fillWidth: false
                                    option: "time.dateFormat"
                                    options: [{ displayName: Translation.tr("Day first"), value: "ddd, dd/MM" }, { displayName: Translation.tr("Month first"), value: "ddd, MM/dd" }]
                                }
                            }
                            WelcomeRow { symbol: "partly_cloudy_day"; text: Translation.tr("Weather"); option: "bar.weather.enable" }
                            WelcomeRow { visible: Config.options.bar.weather.enable; symbol: "my_location"; text: Translation.tr("Use my location"); option: "bar.weather.enableGPS" }
                            WelcomeRow {
                                visible: Config.options.bar.weather.enable && !Config.options.bar.weather.enableGPS
                                symbol: "location_city"
                                text: Translation.tr("City")
                                detail: root.cityStatus
                                StyledTextField {
                                    implicitWidth: 190
                                    text: WeatherLocation.city
                                    onTextEdited: WeatherLocation.setCity(text)
                                    onAccepted: focus = false
                                }
                            }
                            WelcomeRow {
                                visible: Config.options.bar.weather.enable
                                symbol: "device_thermostat"
                                text: Translation.tr("Units")
                                ConfigSelectionArray {
                                    Layout.fillWidth: false
                                    option: "bar.weather.useUSCS"
                                    options: [{ displayName: Translation.tr("<b>°C</b>&nbsp; Celsius"), value: false }, { displayName: Translation.tr("<b>°F</b>&nbsp; Fahrenheit"), value: true }]
                                }
                            }
                        }
                    }

                    // 6 · Gaming
                    Step {
                        at: 5
                        sourceComponent: ColumnLayout {
                            spacing: 10
                            WelcomeRow { symbol: "sports_esports"; text: Translation.tr("Game launcher"); detail: Translation.tr("Covers, playtime, news, achievements"); keys: root.bindFor("Shell", "Toggle game launcher") }
                            WelcomeRow { symbol: "movie"; text: Translation.tr("Gameplay clips"); detail: Translation.tr("While you play, %1 saves the last minute").arg((l => l === "`" ? Translation.tr("the ~ ` key") : l)(Config.options.gameLauncher.clipKeyLabel || "`")); option: "gameLauncher.clipsEnabled" }
                            WelcomeRow { visible: Config.options.gameLauncher.clipsEnabled; symbol: "mic"; text: Translation.tr("Your mic in clips"); detail: Translation.tr("Off: only the game's sound"); option: "gameLauncher.clipMic" }
                            WelcomeRow { symbol: "point_scan"; text: Translation.tr("Crosshair"); detail: Translation.tr("Turned on per game, from its page"); keys: root.bindFor("Shell", "Show/hide crosshair") }
                            WelcomeRow {
                                symbol: "login"
                                text: "Steam"
                                detail: Translation.tr("Open it once and sign in, then close it. A notification offers to theme it")
                                RippleButtonWithIcon { materialIcon: "open_in_new"; mainText: Translation.tr("Open"); onClicked: Quickshell.execDetached(["sh", "-c", "command -v steam >/dev/null && exec steam || notify-send -a Ninomae Steam \"It isn't installed\""]) }
                            }
                        }
                    }

                    // 7 · Basics: windows, then the shell
                    Step {
                        at: 6
                        sourceComponent: ColumnLayout {
                            spacing: 10
                            ConfigSelectionArray {
                                Layout.fillWidth: true
                                minimumWidth: column.width
                                currentValue: root.keysPage
                                onSelected: page => root.keysPage = page
                                options: [{ displayName: Translation.tr("Windows"), icon: "select_window", value: 0 }, { displayName: Translation.tr("The shell"), icon: "widgets", value: 1 }]
                            }
                            Repeater {
                                model: root.keysPage === 0 ? [
                                    ["terminal", Translation.tr("Open a terminal"), "Apps", "Terminal"],
                                    ["close", Translation.tr("Close the window"), "Window", "Close active window"],
                                    ["counter_1", Translation.tr("Go to a workspace"), "Workspace", "Go to workspace 1-10"],
                                    ["move_item", Translation.tr("Move the window to one"), "Workspace", "Move window to workspace 1-10"],
                                    ["drag_pan", Translation.tr("Move the window"), "Window", "Move"],
                                    ["picture_in_picture", Translation.tr("Float or tile"), "Window", "Float/Tile"],
                                    ["fullscreen", Translation.tr("Fullscreen"), "Window", "Fullscreen"]
                                ] : [
                                    ["apps", Translation.tr("Apps and search"), "Shell", "Toggle overview/launcher"],
                                    ["side_navigation", Translation.tr("Sidebar"), "Shell", "Toggle right sidebar"],
                                    ["settings", Translation.tr("Settings"), "Apps", "Ninomae Settings"],
                                    ["content_paste", Translation.tr("Clipboard history"), "Shell", "Clipboard history"],
                                    ["screenshot_region", Translation.tr("Screenshot"), "Screen", "Screenshot"],
                                    ["power_settings_new", Translation.tr("Power menu"), "Shell", "Power menu"],
                                    ["keyboard", Translation.tr("Every shortcut"), "Shell", "Keybinds"]
                                ]
                                WelcomeRow {
                                    required property var modelData
                                    symbol: modelData[0]
                                    text: modelData[1]
                                    keys: root.bindFor(modelData[2], modelData[3])
                                    visible: keys.length > 0
                                    onHoveredChanged: if (hovered) root.hoverKeys = keys
                                }
                            }
                            StyledText {
                                visible: root.keysPage === 1
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                wrapMode: Text.Wrap
                                text: Translation.tr("Left alone, it locks after 5 minutes and sleeps after 15. Run setup again from Settings → About.")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }
            }

            Item { // Back and Next, or what closing it part way means
                id: foot
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 24; rightMargin: 24; bottomMargin: 18 }
                height: root.asking ? 92 : 46
                Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                component Quiet: RippleButton {
                    id: quiet
                    property string label
                    implicitHeight: 44
                    implicitWidth: quietText.implicitWidth + 28
                    padding: 0
                    buttonRadius: 22
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.ink(0.07)
                    colRipple: Appearance.ink(0.14)
                    contentItem: Item { StyledText { id: quietText; anchors.centerIn: parent; text: quiet.label; color: Appearance.colors.colSubtext } }
                }
                Item {
                    visible: !root.asking && foot.height < 60
                    anchors.fill: parent
                    Quiet {
                        anchors { left: parent.left; leftMargin: -10; verticalCenter: parent.verticalCenter }
                        label: root.current === 0 ? Translation.tr("Skip setup") : Translation.tr("Back")
                        onClicked: root.current === 0 ? root.leave() : root.back()
                    }
                    DiscButton {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        readonly property bool end: root.current === root.last && root.keysPage === 1
                        symbol: end ? "check" : "arrow_forward"
                        label: root.current === 0 ? Translation.tr("Get started") : end ? Translation.tr("Finish") : Translation.tr("Next")
                        keyHint: "↵"
                        implicitWidth: 190
                        onClicked: root.next()
                    }
                }
                Item {
                    visible: root.asking && foot.height > 80
                    anchors.fill: parent
                    StyledText {
                        width: parent.width
                        text: Translation.tr("Leave setup? Later opens it again at your next login")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnLayer1
                    }
                    Quiet { anchors { left: parent.left; leftMargin: -10; bottom: parent.bottom } label: Translation.tr("Keep going"); onClicked: root.asking = false }
                    Quiet { anchors { right: laterButton.left; rightMargin: 4; bottom: parent.bottom } label: Translation.tr("Skip for good"); onClicked: root.finish() }
                    DiscButton { id: laterButton; anchors { right: parent.right; bottom: parent.bottom } implicitWidth: 136; symbol: "schedule"; label: Translation.tr("Later"); onClicked: root.later() }
                }
            }
        }
    }

    // Under the city: the place it found, or what's wrong
    readonly property string cityStatus: {
        const city = WeatherLocation.city.trim();
        if (city === "") return Translation.tr("Type a city");
        if (Weather.cityNotFound) return Translation.tr("Not found. Check the spelling");
        if (Weather.locationValid && Weather._geocodedCity.trim() === city) return Weather.resolvedPlace;
        return Translation.tr("Looking it up…");
    }
}
