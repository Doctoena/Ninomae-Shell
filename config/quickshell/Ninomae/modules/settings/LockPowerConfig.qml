import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import Quickshell.Services.UPower
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.lock
ContentPage {
    id: page
    readonly property var lock: Config.options.lock
    readonly property var battery: Config.options.battery
    // One of hypridle's timeouts
    component IdleRow: ConfigComboBox {
        required property string kind
        required property var choices // Seconds
        readonly property int seconds: IdleTimes[kind]
        visible: seconds > 0
        currentValue: seconds
        fallbackText: page.duration(seconds)
        options: choices.concat(IdleTimes.never).map(s => ({ displayName: page.duration(s), value: s }))
        onSelected: v => IdleTimes.set(kind, v)
    }
    ShellState { id: idle; target: "idle" } // Stay awake
    function duration(seconds) { // "5 min", "1 h"
        if (seconds >= IdleTimes.never) return Translation.tr("Never");
        if (seconds >= 3600 && seconds % 3600 === 0)
            return Translation.tr("%1 h").arg(seconds / 3600);
        if (seconds < 60) return Translation.tr("%1 s").arg(seconds);
        return Translation.tr("%1 min").arg(Math.round(seconds / 60));
    }

    ContentSection {
        title: Translation.tr("Lock and login screen")
        icon: "lock"
        // A little lock screen as yours looks, beside the look, so a change shows right there
        RowLayout {
            Layout.fillWidth: true
            spacing: 2
            Rectangle { // The preview's box, beside the rows
                Layout.fillHeight: true
                implicitWidth: lockPreview.width + 12
                implicitHeight: lockPreview.height + 12
                radius: 12
                color: Appearance.ink(0.045)
                // The wallpaper (blurred as set) in its frame
                ClippingRectangle {
                    id: lockPreview
                    anchors.centerIn: parent
                    width: 264
                    height: Math.round(width * 9 / 16)
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer2
                    StyledImage {
                        id: previewWallpaper
                        anchors.fill: parent
                        source: Config.wallpaperPath
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 560
                        asynchronous: true
                        visible: blurRow.shown === 0
                    }
                    MultiEffect { // The blur, scaled down to the preview's size
                        anchors.fill: parent
                        visible: blurRow.shown > 0
                        source: previewWallpaper
                        blurEnabled: true
                        blurMax: 32
                        blur: Math.min(1, blurRow.shown * (lockPreview.width / 1920) / 8)
                    }
                    Item { // The frame: a border past the picture's edges, thick at the foot
                        id: previewFrame
                        readonly property real k: 1.25 * lockPreview.width / 1920 // The lock screen's sizes, a little larger
                        readonly property real side: Math.round(14 * k)
                        readonly property real foot: Math.round(128 * k)
                        readonly property color colour: Appearance.m3colors.m3background
                        anchors.fill: parent
                        Rectangle {
                            readonly property int thick: previewFrame.foot + 10
                            x: previewFrame.side - thick
                            y: previewFrame.side - thick
                            width: parent.width + (thick - previewFrame.side) * 2
                            height: parent.height - previewFrame.side - previewFrame.foot + thick * 2
                            radius: thick + 30 * previewFrame.k
                            color: "transparent"
                            border { width: thick; color: previewFrame.colour }
                        }
                        Rectangle { // Your next event
                            visible: page.lock.nextEvent
                            width: Math.round(250 * previewFrame.k)
                            height: previewFrame.side + Math.round(52 * previewFrame.k)
                            bottomRightRadius: 26 * previewFrame.k
                            color: previewFrame.colour
                            Rectangle {
                                x: Math.round(36 * previewFrame.k)
                                y: previewFrame.side + 1
                                width: Math.round(170 * previewFrame.k); height: 3; radius: 1.5
                                color: Appearance.ink(0.35)
                            }
                        }
                        Rectangle { // Battery and power
                            anchors.right: parent.right
                            width: Math.round(280 * previewFrame.k)
                            height: previewFrame.side + Math.round(52 * previewFrame.k)
                            bottomLeftRadius: 26 * previewFrame.k
                            color: previewFrame.colour
                            Rectangle {
                                anchors { right: parent.right; rightMargin: Math.round(30 * previewFrame.k) }
                                y: previewFrame.side
                                width: Math.round(220 * previewFrame.k); height: Math.round(36 * previewFrame.k); radius: height / 2
                                color: Appearance.ink(0.09)
                            }
                        }
                        Item { // The foot: the time, you with the field, what's playing
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: previewFrame.foot
                            StyledText {
                                x: Math.round(36 * previewFrame.k)
                                anchors.verticalCenter: parent.verticalCenter
                                text: DateTime.timeNoAmPm
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: Appearance.font.variableAxes.numbersLight
                                font.pixelSize: Math.round(88 * previewFrame.k)
                                color: Appearance.colors.colOnLayer0
                            }
                            Row {
                                id: previewYou
                                readonly property real tall: Math.round(76 * previewFrame.k)
                                anchors.centerIn: parent
                                spacing: 1
                                Rectangle { // You
                                    width: previewYou.tall * 1.3; height: previewYou.tall
                                    topLeftRadius: height / 2; bottomLeftRadius: height / 2; topRightRadius: 2; bottomRightRadius: 2
                                    color: Appearance.ink(0.09)
                                    Rectangle {
                                        x: 2; y: 2
                                        width: parent.height - 4; height: width; radius: width / 2
                                        color: Appearance.colors.colSecondaryContainer
                                    }
                                }
                                Rectangle { // The field
                                    width: 72; height: previewYou.tall
                                    radius: 2
                                    color: Appearance.ink(0.09)
                                    Row { // Dots
                                        visible: !page.lock.materialShapeChars
                                        anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                                        spacing: 3
                                        Repeater {
                                            model: 6
                                            Rectangle { width: 4; height: 4; radius: 2; color: Appearance.colors.colOnLayer1 }
                                        }
                                    }
                                    Loader { // Or the lock screen's own shapes
                                        active: page.lock.materialShapeChars
                                        anchors { fill: parent; leftMargin: 3; rightMargin: 3 }
                                        sourceComponent: PasswordChars { length: 3 }
                                    }
                                }
                                Rectangle { // Unlock
                                    width: previewYou.tall; height: previewYou.tall
                                    topRightRadius: height / 2; bottomRightRadius: height / 2; topLeftRadius: 2; bottomLeftRadius: 2
                                    color: Appearance.colors.colPrimary
                                }
                            }
                            Rectangle { // What's playing
                                anchors { right: parent.right; rightMargin: Math.round(36 * previewFrame.k); verticalCenter: parent.verticalCenter }
                                width: Math.round(250 * previewFrame.k); height: previewYou.tall
                                radius: 22 * previewFrame.k
                                color: Appearance.ink(0.09)
                            }
                        }
                    }
                }
            }
            ContentSubsection { // The look: no name, the preview beside says it
                Layout.alignment: Qt.AlignVCenter
                Layout.topMargin: 0
                ConfigSwitch {
                    text: Translation.tr("Shapes instead of dots")
                    description: Translation.tr("What your password looks like as you type")
                    option: "lock.materialShapeChars"
                }
                ConfigSwitch {
                    text: Translation.tr("Your next event")
                    description: Translation.tr("Anyone at the screen can read its name")
                    option: "lock.nextEvent"
                }
                SettingRow { // One slider for lock.blur's switch and amount: 0 is off
                    id: blurRow
                    text: Translation.tr("Wallpaper blur")
                    description: Translation.tr("0 is sharp")
                    property real dragged: -1 // While dragging (saved when let go)
                    readonly property real shown: dragged >= 0 ? dragged : page.lock.blur.enable ? Math.min(60, page.lock.blur.radius) : 0
                    function save(amount) {
                        page.lock.blur.enable = amount > 0;
                        if (amount > 0) page.lock.blur.radius = amount;
                    }
                    CapsuleSlider {
                        Layout.fillWidth: false
                        Layout.preferredWidth: 200
                        level: blurRow.shown
                        to: 60 // The lock screen's blur is at its strongest there
                        stepSize: 5
                        unit: "px"
                        onMoved: value => blurRow.dragged = Math.round(value)
                        onPressedChanged: if (!pressed) {
                            if (blurRow.dragged >= 0) blurRow.save(blurRow.dragged);
                            blurRow.dragged = -1;
                        }
                        onAccepted: figure => blurRow.save(Math.round(figure))
                    }
                }
            }
        }
        SettingRow { // The login screen, the lock screen's twin: only when it has to be set up or updated (your password, once)
            id: login
            readonly property bool old: LoginScreen.state === "old"
            visible: old || LoginScreen.state === "missing"
            text: Translation.tr("Login screen")
            description: Translation.tr("To look like this one. Opens a terminal, which asks for your password once")
            RippleButtonWithIcon {
                materialIcon: login.old ? "sync" : "login"
                mainText: login.old ? Translation.tr("Update") : Translation.tr("Set up")
                onClicked: LoginScreen.setUp()
            }
        }
    }
    ContentSection { // hypridle's timeouts (services/IdleTimes.qml), in the order they happen
        visible: IdleTimes.loaded
        title: Translation.tr("When you're away")
        icon: "timer"
        IdleRow {
            kind: "lock"
            text: Translation.tr("Lock after")
            icon: "lock_clock"
            description: Translation.tr("Super+L locks straight away")
            choices: [60, 120, 180, 300, 600, 900, 1800, 3600]
        }
        IdleRow {
            kind: "screenOff"
            text: Translation.tr("Screen off after")
            icon: "desktop_access_disabled"
            description: Translation.tr("Any key or the mouse wakes it")
            choices: [120, 300, 600, 900, 1800, 3600]
        }
        ConfigComboBox {
            text: Translation.tr("Screen off when locked")
            icon: "lock"
            description: Translation.tr("Sooner, so the lock screen doesn't stand still for long")
            currentValue: page.lock.screenOffAfter
            fallbackText: page.duration(page.lock.screenOffAfter)
            options: [10, 30, 60, 120, 300].map(s => ({ displayName: page.duration(s), value: s }))
                .concat({ displayName: Translation.tr("As above"), value: 0 })
            onSelected: v => page.lock.screenOffAfter = v
        }
        IdleRow {
            kind: "sleep"
            text: Translation.tr("Sleep after")
            icon: "bedtime"
            description: Translation.tr("Nothing runs while it sleeps")
            choices: [300, 600, 900, 1800, 3600, 7200]
        }
        ConfigSwitch {
            text: Translation.tr("Wait for downloads")
            description: Translation.tr("It sleeps once Steam is done. The screen still locks and turns off")
            option: "power.awakeForDownloads"
        }
        ConfigSwitch {
            visible: idle.value.awake !== undefined
            text: Translation.tr("Stay awake")
            description: Translation.tr("None of these happen until you turn it off or restart")
            checked: idle.value.awake ?? false
            onClicked: {
                idle.tell("setAwake", !(idle.value.awake ?? false));
                checked = Qt.binding(() => idle.value.awake ?? false);
            }
        }
    }
    ContentSection {
        title: Translation.tr("Power")
        icon: "bolt"
        ConfigChoiceRow { // The control centre's
            text: Translation.tr("Power mode")
            description: PowerProfiles.profile === PowerProfile.PowerSaver ? Translation.tr("Quieter and cooler, but slower")
                : PowerProfiles.profile === PowerProfile.Performance ? Translation.tr("Full speed for games, louder fans")
                : Translation.tr("Fast when it needs to be")
            currentValue: PowerProfiles.profile
            options: [
                { displayName: Translation.tr("Power saver"), icon: "eco", value: PowerProfile.PowerSaver },
                { displayName: Translation.tr("Balanced"), icon: "balance", value: PowerProfile.Balanced },
                { displayName: Translation.tr("Performance"), icon: "bolt", value: PowerProfile.Performance }
            ].filter(m => m.value !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
            onSelected: value => PowerProfiles.profile = value
        }
    }
    ContentSection {
        title: Translation.tr("Security")
        icon: "shield"
        ConfigSwitch {
            text: Translation.tr("Lock at login")
            description: Translation.tr("For logins that skip the password, like auto-login")
            option: "lock.launchOnStartup"
        }
        ConfigSwitch {
            text: Translation.tr("Unlock the keyring too")
            description: Translation.tr("Where apps keep your passwords. Off, they ask for it")
            option: "lock.security.unlockKeyring"
        }
        ConfigSwitch {
            text: Translation.tr("Password to power off")
            description: Translation.tr("For the power buttons on the lock screen")
            option: "lock.security.requirePasswordToPower"
        }
    }

    ContentSection {
        title: Translation.tr("Battery")
        icon: "battery_full"
        visible: Battery.available // Only on machines with one
        // The battery as a slim bar filled to its level, each threshold a tick on it with its name under
        SettingsCard {
            Item {
                id: batteryBar
                Layout.fillWidth: true
                implicitHeight: 44
                readonly property real level: Math.max(0, Math.min(1, Battery.percentage))
                readonly property real trackHeight: 14
                readonly property real trackY: 6
                function at(percent) { return Math.round(Math.max(0, Math.min(1, percent / 100)) * width); }
                // Shown thresholds, lowest first
                readonly property var marks: [
                    { on: page.battery.automaticSuspend, at: page.battery.suspend, text: Translation.tr("Shuts down %1 %").arg(page.battery.suspend), tone: Appearance.colors.colError },
                    { on: true, at: page.battery.critical, text: Translation.tr("Critical %1 %").arg(page.battery.critical), tone: Appearance.colors.colError },
                    { on: true, at: page.battery.low, text: Translation.tr("Low %1 %").arg(page.battery.low), tone: Appearance.colors.colTertiary },
                    { on: page.battery.full <= 100, at: page.battery.full, text: Translation.tr("Charged %1 %").arg(page.battery.full), tone: Appearance.colors.colPrimary }
                ].filter(m => m.on).sort((a, b) => a.at - b.at)
                // Where each name goes: centred on its tick, pushed right clear of the one before, kept inside
                readonly property var labelX: {
                    const xs = [];
                    let end = -Infinity;
                    for (const m of marks) {
                        const w = labelMetrics.advanceWidth(m.text);
                        const x = Math.min(width - w, Math.max(0, at(m.at) - w / 2, end + 10));
                        xs.push(x);
                        end = x + w;
                    }
                    return xs;
                }
                FontMetrics { id: labelMetrics; font.family: Appearance.font.family.main; font.pixelSize: Appearance.font.pixelSize.smallest }
                Rectangle { // The track
                    y: batteryBar.trackY
                    width: parent.width
                    height: batteryBar.trackHeight
                    radius: height / 2
                    color: Appearance.ink(0.09)
                }
                Rectangle { // Filled to the level
                    id: batteryFill
                    y: batteryBar.trackY
                    width: Math.max(height, batteryBar.width * batteryBar.level)
                    height: batteryBar.trackHeight
                    radius: height / 2
                    color: Appearance.colors.colPrimary
                }
                Repeater {
                    model: batteryBar.marks
                    delegate: Item {
                        id: mark
                        required property var modelData
                        required property int index
                        Rectangle { // The tick
                            x: Math.min(batteryBar.width - width, Math.max(0, batteryBar.at(mark.modelData.at) - 1))
                            y: batteryBar.trackY - 3
                            width: 2
                            height: batteryBar.trackHeight + 6
                            radius: 1
                            color: mark.modelData.tone
                        }
                        StyledText { // Its name and level
                            x: batteryBar.labelX[mark.index] ?? 0
                            y: batteryBar.trackY + batteryBar.trackHeight + 6
                            text: mark.modelData.text
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                StyledText { // The level: on the fill when there's room, else just after it
                    readonly property bool onFill: batteryFill.width > implicitWidth + 16
                    x: onFill ? batteryFill.width - implicitWidth - 8 : batteryFill.width + 6
                    y: batteryBar.trackY
                    height: batteryBar.trackHeight
                    verticalAlignment: Text.AlignVCenter
                    text: (Battery.isCharging ? "⚡ " : "") + Math.round(batteryBar.level * 100) + " %"
                    font.family: Appearance.font.family.numbers
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: Font.Bold
                    color: onFill ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
            }
        }
        ContentSubsection {
            title: Translation.tr("Warnings")
            ConfigSpinBox {
                text: Translation.tr("Low at")
                description: Translation.tr("A notification when it drops to this")
                option: "battery.low"
                suffix: "%"
                from: 1
                to: 50
                stepSize: 1
            }
            ConfigSpinBox {
                text: Translation.tr("Critical at")
                description: Translation.tr("A louder one when it's nearly empty")
                option: "battery.critical"
                suffix: "%"
                from: 1
                to: 25
                stepSize: 1
            }
        }
        ContentSubsection {
            title: Translation.tr("Charging")
            // Off is battery.full at 101 (the level is never reached): the switch writes that, the level shows while it's on
            ConfigSwitch {
                text: Translation.tr("Tell me when it's charged")
                description: Translation.tr("A notification to unplug the charger")
                checked: Config.options.battery.full <= 100
                onClicked: Config.set("battery.full", Config.options.battery.full <= 100 ? 101 : 100)
            }
            ConfigSpinBox {
                visible: Config.options.battery.full <= 100
                text: Translation.tr("Charged at")
                option: "battery.full"
                suffix: "%"
                from: 90
                to: 100
                stepSize: 1
            }
        }
        ContentSubsection {
            title: Translation.tr("When it runs out")
            ConfigSwitch {
                text: Translation.tr("Shut down when it's empty")
                description: Translation.tr("With a notification first, so you can cancel")
                option: "battery.automaticSuspend"
            }
            ConfigSpinBox {
                text: Translation.tr("Shut down at")
                description: Translation.tr("So it doesn't die mid-sleep")
                visible: page.battery.automaticSuspend
                option: "battery.suspend"
                suffix: "%"
                from: 1
                to: 60
                stepSize: 1
            }
        }
    }
}
