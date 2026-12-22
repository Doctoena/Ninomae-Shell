import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.lock
ContentPage {
    id: page
    readonly property var lock: Config.options.lock
    readonly property var battery: Config.options.battery
    // One of hypridle's timeouts as a dropdown piece, in the away row
    component IdlePiece: StyledComboBox {
        required property string kind
        required property var choices // Seconds
        readonly property int seconds: IdleTimes[kind]
        visible: seconds > 0
        Layout.fillWidth: false
        // The three one width, the widest one's
        minimumWidth: Math.max(lockPiece.naturalWidth, screenPiece.naturalWidth, sleepPiece.naturalWidth)
        lit: true
        value: seconds
        fallbackText: page.duration(seconds)
        options: choices.map(s => ({ displayName: page.duration(s), value: s }))
        onSelected: v => IdleTimes.set(kind, v)
    }
    // The arrow between two of them: one leads to the next
    component Then: MaterialSymbol {
        text: "chevron_right"
        iconSize: 16
        color: Appearance.colors.colSubtext
    }
    function duration(seconds) { // "5 min", "1 h"
        if (seconds >= 3600 && seconds % 3600 === 0)
            return Translation.tr("%1 h").arg(seconds / 3600);
        return Translation.tr("%1 min").arg(Math.round(seconds / 60));
    }

    ContentSection {
        title: Translation.tr("Lock and login screen")
        icon: "lock"
        spacing: 10
        // A little lock screen as yours looks, beside the look, so a change shows right there
        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            // The wallpaper (blurred as set) and the panel on the right
            ClippingRectangle {
                id: lockPreview
                Layout.preferredWidth: 320
                Layout.preferredHeight: Math.round(width * 9 / 16)
                Layout.alignment: Qt.AlignVCenter
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                StyledImage {
                    id: previewWallpaper
                    anchors.fill: parent
                    source: Config.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 560
                    asynchronous: true
                    visible: !page.lock.blur.enable
                }
                MultiEffect { // The blur, scaled down to the preview's size
                    anchors.fill: parent
                    visible: page.lock.blur.enable
                    source: previewWallpaper
                    blurEnabled: true
                    blurMax: 32
                    blur: Math.min(1, page.lock.blur.radius * (lockPreview.width / 1920) / 8)
                }
                Rectangle { // The lock screen's shade: light at the top, deeper at the foot
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.85) }
                        GradientStop { position: 0.7; color: "transparent" }
                        GradientStop { position: 1.0; color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.55) }
                    }
                }
                Rectangle { // The panel on the right: dark glass, the well with the time, the lit drawer with the field
                    id: previewPanel
                    readonly property real k: lockPreview.width / 1920 // The lock screen's sizes, scaled
                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: Math.round(32 * k) }
                    width: Math.round(480 * k)
                    radius: 40 * k
                    color: Appearance.colors.colWindowGlass
                    border { width: 1; color: Appearance.ink(0.1) }
                    Rectangle { // The well
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Math.round(14 * previewPanel.k) }
                        height: parent.height - previewDrawer.height - Math.round(98 * previewPanel.k)
                        radius: 28 * previewPanel.k
                        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: Math.round(parent.height * 0.12)
                            text: DateTime.timeNoAmPm
                            font.family: Appearance.font.family.expressive
                            font.pixelSize: Math.round(176 * previewPanel.k)
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        Column { // The rows
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Math.round(10 * previewPanel.k) }
                            spacing: 1
                            Repeater {
                                model: page.lock.nextEvent ? 2 : 1
                                Rectangle { width: parent.width; height: Math.round(76 * previewPanel.k); radius: 18 * previewPanel.k; color: Appearance.ink(0.06) }
                            }
                        }
                    }
                    Rectangle { // The drawer
                        id: previewDrawer
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Math.round(14 * previewPanel.k) }
                        height: Math.round(300 * previewPanel.k)
                        radius: 32 * previewPanel.k
                        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.55) }
                        gradient: Gradient {
                            GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) }
                            GradientStop { position: 1; color: Appearance.ink(0.04) }
                        }
                        Rectangle { // You
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: -height / 2
                            width: Math.round(114 * previewPanel.k); height: width; radius: width / 2
                            color: Appearance.colors.colSecondaryContainer
                            border { width: 1; color: Appearance.colors.colPrimary }
                        }
                        Rectangle { // The field
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: Math.round(120 * previewPanel.k)
                            width: parent.width - Math.round(44 * previewPanel.k)
                            height: Math.round(56 * previewPanel.k)
                            radius: height / 2
                            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.3)
                            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.35) }
                            Row { // Dots
                                visible: !page.lock.materialShapeChars
                                anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                                spacing: 2
                                Repeater {
                                    model: 6
                                    Rectangle { width: 3; height: 3; radius: 1.5; color: Appearance.colors.colOnLayer1 }
                                }
                            }
                            Loader { // Or the lock screen's own shapes
                                active: page.lock.materialShapeChars
                                anchors { fill: parent; leftMargin: 3; rightMargin: parent.height }
                                sourceComponent: PasswordChars { length: 6 }
                            }
                            Rectangle { // Unlock
                                anchors { right: parent.right; rightMargin: 1; verticalCenter: parent.verticalCenter }
                                width: parent.height - 2; height: width; radius: width / 2
                                color: Appearance.colors.colPrimary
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
                    description: Translation.tr("Each letter you type is a small shape")
                    option: "lock.materialShapeChars"
                }
                ConfigSwitch {
                    text: Translation.tr("Your next event")
                    description: Translation.tr("Its name shows to anyone at the lock screen")
                    option: "lock.nextEvent"
                }
                ConfigSwitch {
                    text: Translation.tr("Blur the wallpaper")
                    description: Translation.tr("Off, only behind the glass")
                    option: "lock.blur.enable"
                }
                ConfigSpinBox {
                    text: Translation.tr("Blur amount")
                    enabled: page.lock.blur.enable // Greyed out, not hidden: the rows stay beside the preview
                    controlWidth: 200
                    option: "lock.blur.radius"
                    suffix: "px"
                    from: 0
                    to: 200
                    stepSize: 10
                }
            }
        }
        // The login screen, the lock screen's twin: in step, or a button to set it up (once, your password)
        SettingRow {
            id: login
            readonly property string state: LoginScreen.state
            readonly property bool action: state === "missing" || state === "old"
            visible: state !== "none" && state !== "checking"
            text: Translation.tr("Login screen")
            description: action ? Translation.tr("Opens a terminal to install it, which asks for your password once")
                : Translation.tr("Looks the same and follows these settings")
            Rectangle { // In step
                visible: !login.action
                implicitHeight: 32
                implicitWidth: loginRow.implicitWidth + 24
                radius: 16
                color: Appearance.ink(0.07)
                Row {
                    id: loginRow
                    anchors.centerIn: parent
                    spacing: 6
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "check_circle"; fill: 1; iconSize: 16; color: Appearance.colors.colPrimary }
                    StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("In step"); font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
                }
            }
            RippleButtonWithIcon {
                visible: login.action
                materialIcon: login.state === "old" ? "sync" : "login"
                mainText: login.state === "old" ? Translation.tr("Update") : Translation.tr("Set up")
                onClicked: LoginScreen.setUp()
            }
        }
    }
    ContentSection { // hypridle's timeouts (services/IdleTimes.qml), in the order they happen
        visible: IdleTimes.loaded
        title: Translation.tr("When you're away")
        icon: "timer"
        SettingRow {
            text: Translation.tr("Lock, screen off, sleep")
            description: Translation.tr("Idle this long for each. Super+L locks now")
            RowLayout {
                spacing: 4
                IdlePiece { id: lockPiece; kind: "lock"; icon: "lock_clock"; choices: [60, 120, 180, 300, 600, 900, 1800, 3600] }
                Then { visible: lockPiece.visible && (screenPiece.visible || sleepPiece.visible) }
                IdlePiece { id: screenPiece; kind: "screenOff"; icon: "desktop_access_disabled"; choices: [120, 300, 600, 900, 1800, 3600] }
                Then { visible: screenPiece.visible && sleepPiece.visible }
                IdlePiece { id: sleepPiece; kind: "sleep"; icon: "bedtime"; choices: [300, 600, 900, 1800, 3600, 7200] }
            }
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
            text: Translation.tr("Unlocking also unlocks the keyring")
            description: Translation.tr("Where saved passwords and the game launcher's API keys are kept")
            option: "lock.security.unlockKeyring"
        }
        ConfigSwitch {
            text: Translation.tr("Ask for the password to power off")
            description: Translation.tr("For the power buttons on the lock screen")
            option: "lock.security.requirePasswordToPower"
        }
    }

    ContentSection {
        title: Translation.tr("Battery")
        icon: "battery_full"
        visible: Battery.available // Only on machines with one
        spacing: 10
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
