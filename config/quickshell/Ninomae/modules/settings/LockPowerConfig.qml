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
    // A battery threshold, as a chip under the strip
    component Threshold: Rectangle {
        property string icon
        property color iconColour: Appearance.colors.colSubtext
        property string text
        implicitWidth: thresholdRow.implicitWidth + 16
        implicitHeight: 26
        radius: height / 2
        color: Appearance.ink(0.05)
        border { width: 1; color: Appearance.ink(0.08) }
        Row {
            id: thresholdRow
            anchors.centerIn: parent
            spacing: 4
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.icon; iconSize: 14; color: parent.parent.iconColour }
            StyledText { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.text; font.pixelSize: Appearance.font.pixelSize.smallest; color: Appearance.colors.colOnLayer1 }
        }
    }
    // One of hypridle's timeouts as a dropdown
    component IdleRow: ConfigComboBox {
        required property string kind
        required property var choices // Seconds
        readonly property int seconds: IdleTimes[kind]
        visible: seconds > 0
        currentValue: seconds
        fallbackText: page.duration(seconds)
        options: choices.map(s => ({ displayName: page.duration(s), value: s }))
        onSelected: v => IdleTimes.set(kind, v)
    }
    function duration(seconds) { // "5 minutes", "1 hour"
        if (seconds >= 3600 && seconds % 3600 === 0) {
            const h = seconds / 3600;
            return h === 1 ? Translation.tr("1 hour") : Translation.tr("%1 hours").arg(h);
        }
        const m = Math.round(seconds / 60);
        return m === 1 ? Translation.tr("1 minute") : Translation.tr("%1 minutes").arg(m);
    }

    ContentSection {
        title: Translation.tr("Lock and login screen")
        icon: "lock"
        spacing: 10
        // The look beside a little lock screen as yours looks, so a change shows right there; security under
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            // The wallpaper (blurred as set), the status strip top right, the three joined pieces along the foot.
            // Exactly as tall as the settings beside it: its width comes from their height
            SettingsCard {
                Layout.fillWidth: false
                Layout.fillHeight: true
                Layout.preferredWidth: Math.round((lookRows.implicitHeight - verticalPadding * 2 - spacing - caption.implicitHeight) * 16 / 9)
                    + leftPadding + rightPadding
                spacing: 8
                ClippingRectangle {
                    id: lockPreview
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(width * 9 / 16)
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer2
                    readonly property color glass: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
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
                    Rectangle { // The status strip, top right
                        anchors { right: parent.right; top: parent.top; margins: 6 }
                        width: Math.round(lockPreview.width * 0.27); height: 10; radius: 5
                        color: lockPreview.glass
                    }
                    Row { // The three joined pieces along the foot: the time, what's playing, you and the password
                        id: previewDock
                        readonly property real k: lockPreview.width / 1920 // The lock screen's sizes, scaled
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Math.round(32 * k) }
                        spacing: Math.max(1, Math.round(8 * k))
                        Rectangle {
                            width: Math.round(440 * previewDock.k); height: Math.round(150 * previewDock.k)
                            topLeftRadius: 44 * previewDock.k; bottomLeftRadius: topLeftRadius
                            topRightRadius: 14 * previewDock.k; bottomRightRadius: topRightRadius
                            color: lockPreview.glass
                            StyledText {
                                anchors.centerIn: parent
                                text: DateTime.time
                                font.family: Appearance.font.family.expressive
                                font.pixelSize: Math.round(parent.height * 0.5)
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                        }
                        Rectangle {
                            width: Math.round(700 * previewDock.k); height: Math.round(150 * previewDock.k)
                            radius: 14 * previewDock.k
                            color: lockPreview.glass
                        }
                        Rectangle {
                            width: Math.round(640 * previewDock.k); height: Math.round(150 * previewDock.k)
                            topRightRadius: 44 * previewDock.k; bottomRightRadius: topRightRadius
                            topLeftRadius: 14 * previewDock.k; bottomLeftRadius: topLeftRadius
                            color: lockPreview.glass
                            Rectangle { // The lit field
                                anchors { right: parent.right; rightMargin: Math.round(32 * previewDock.k); verticalCenter: parent.verticalCenter }
                                width: Math.round(320 * previewDock.k); height: Math.round(58 * previewDock.k); radius: height / 2
                                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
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
                Item { // The login screen, the lock screen's twin: in step, or a button to set it up (once, your password)
                    id: caption
                    Layout.fillWidth: true
                    implicitHeight: 30 // Its height sets the card's width
                    readonly property string state: LoginScreen.state
                    readonly property bool action: state === "missing" || state === "old"
                    visible: state !== "none" && state !== "checking"
                    Item {
                        anchors.centerIn: parent
                        width: loginRow.implicitWidth + 24
                        height: parent.height
                        LitCapsule {
                            anchors.fill: parent
                            strength: caption.action && loginHover.hovered ? 1.3 : 0.75
                            Behavior on strength { NumberAnimation { duration: 120 } }
                        }
                        Row {
                            id: loginRow
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: caption.action ? (caption.state === "old" ? "sync" : "login") : "check_circle"
                                fill: caption.action ? 0 : 1
                                iconSize: 15
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: caption.state === "ok" ? Translation.tr("Login screen in step")
                                    : caption.state === "old" ? Translation.tr("Update the login screen")
                                    : Translation.tr("Set up the login screen")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer1
                            }
                        }
                        HoverHandler { id: loginHover; enabled: caption.action; cursorShape: Qt.PointingHandCursor }
                        TapHandler { enabled: caption.action; onTapped: LoginScreen.setUp() }
                        StyledToolTip {
                            extraVisibleCondition: loginHover.hovered
                            text: caption.state === "ok" ? Translation.tr("It looks the same and follows these settings")
                                : Translation.tr("Opens a terminal to install it, which asks for your password once")
                        }
                    }
                }
            }
            ContentSubsection { // The look: no name, the preview beside says it. Lined up with its top
                id: lookRows
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 0
                ConfigSwitch {
                    text: Translation.tr("Shapes instead of dots in the password")
                    description: Translation.tr("Each character a small shape as you type. On the login screen too")
                    option: "lock.materialShapeChars"
                }
                ConfigSwitch {
                    text: Translation.tr("Blur the wallpaper")
                    description: Translation.tr("All of it. Off, only behind the glass. On the login screen too")
                    option: "lock.blur.enable"
                }
                ConfigSpinBox {
                    text: Translation.tr("Blur amount")
                    description: Translation.tr("How soft the wallpaper gets")
                    enabled: page.lock.blur.enable // Greyed out, not hidden: the rows stay as tall as the preview
                    option: "lock.blur.radius"
                    suffix: "px"
                    from: 0
                    to: 200
                    stepSize: 10
                }
            }
        }
    }
    SectionPair { // When it locks beside Security
        ContentSection { // hypridle's timeouts (services/IdleTimes.qml)
            visible: IdleTimes.loaded
            title: Translation.tr("When it locks")
            icon: "timer"
            IdleRow {
                kind: "lock"
                icon: "lock_clock"
                text: Translation.tr("Lock after")
                description: Translation.tr("Idle this long, it locks. Super+L locks now")
                choices: [60, 120, 180, 300, 600, 900, 1800, 3600]
            }
            IdleRow {
                kind: "screenOff"
                icon: "desktop_access_disabled"
                text: Translation.tr("Screen off after")
                description: Translation.tr("Then the screen turns off")
                choices: [120, 300, 600, 900, 1800, 3600]
            }
            IdleRow {
                kind: "sleep"
                icon: "bedtime"
                text: Translation.tr("Sleep after")
                description: Translation.tr("Then it sleeps")
                choices: [300, 600, 900, 1800, 3600, 7200]
            }
        }
        ContentSection {
            title: Translation.tr("Security")
            icon: "shield"
            ConfigSwitch {
                text: Translation.tr("Lock at login")
                option: "lock.launchOnStartup"
                tooltip: Translation.tr("For logins that skip the password, like auto-login")
            }
            ConfigSwitch {
                text: Translation.tr("Unlocking also unlocks the keyring")
                option: "lock.security.unlockKeyring"
                tooltip: Translation.tr("Where saved passwords and the game launcher's API keys are kept")
            }
            ConfigSwitch {
                text: Translation.tr("Ask for the password to power off")
                option: "lock.security.requirePasswordToPower"
                tooltip: Translation.tr("For the power buttons on the lock screen")
            }
        }
    }

    ContentSection {
        title: Translation.tr("Battery")
        icon: "battery_full"
        visible: Battery.available // Only on machines with one
        spacing: 10
        // The battery as the sliders' track, filled to its level (with it on the fill), the critical and low zones in
        // red and amber under it, and every threshold as a chip
        SettingsCard {
            spacing: 10
            Item {
                id: batteryStrip
                Layout.fillWidth: true
                implicitHeight: 38
                readonly property real level: Math.max(0, Math.min(1, Battery.percentage))
                readonly property real inset: 3
                readonly property real fillHeight: 24
                readonly property real travel: width - 2 * inset - fillHeight
                function at(percent) { return inset + Math.max(0, Math.min(1, percent / 100)) * (width - 2 * inset); }
                Rectangle { // The track
                    width: parent.width
                    height: 30
                    radius: height / 2
                    color: Appearance.m3colors.darkmode ? Qt.rgba(0, 0, 0, 0.22) : Appearance.ink(0.05)
                    border { width: 1; color: Appearance.ink(0.1) }
                }
                Item { // Filled to the level, with the switch's glow and the sliders' knob
                    id: batteryFill
                    x: batteryStrip.inset
                    y: batteryStrip.inset
                    height: batteryStrip.fillHeight
                    width: batteryStrip.fillHeight + batteryStrip.travel * batteryStrip.level
                    Rectangle {
                        anchors { fill: parent; margins: -3 }
                        radius: height / 2
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Appearance.colors.colPrimary
                        EdgeLight {
                            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
                            strength: 0.6
                        }
                    }
                    Rectangle {
                        width: 18; height: 18; radius: 9
                        anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter }
                        color: Appearance.colors.colOnPrimary
                    }
                }
                Row { // The level: on the fill when there's room (clear of the knob), else just after it
                    readonly property bool onFill: batteryFill.width > implicitWidth + 44
                    y: batteryFill.y
                    height: batteryFill.height
                    x: onFill ? batteryFill.x + batteryFill.width - implicitWidth - 32 : batteryFill.x + batteryFill.width + 10
                    spacing: 2
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Battery.isCharging ? "battery_charging_full" : "battery_full"
                        iconSize: 16
                        fill: 1
                        width: 11 // The glyph's own width: the font pads it, which left a gap before the figure
                        horizontalAlignment: Text.AlignHCenter
                        color: parent.onFill ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        height: parent.height
                        verticalAlignment: Text.AlignVCenter
                        text: Math.round(batteryStrip.level * 100)
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.Bold
                        color: parent.onFill ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                    }
                    StyledText { // The unit a size down, as the value chips write it
                        height: parent.height
                        verticalAlignment: Text.AlignVCenter
                        text: "%"
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: parent.onFill ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                        opacity: 0.8
                    }
                }
                Rectangle { // Up to critical, under the track
                    x: batteryStrip.at(0); y: 34
                    width: Math.max(0, batteryStrip.at(page.battery.critical) - x - 1)
                    height: 4; radius: 2
                    color: Appearance.colors.colError
                }
                Rectangle { // Critical to low
                    x: batteryStrip.at(page.battery.critical) + 1; y: 34
                    width: Math.max(0, batteryStrip.at(page.battery.low) - x)
                    height: 4; radius: 2
                    color: Appearance.colors.colTertiary
                }
            }
            Flow { // The thresholds
                Layout.fillWidth: true
                spacing: 6
                Threshold { visible: page.battery.automaticSuspend; icon: "power_settings_new"; iconColour: Appearance.colors.colError; text: Translation.tr("Shuts down at %1 %").arg(page.battery.suspend) }
                Threshold { icon: "battery_alert"; iconColour: Appearance.colors.colError; text: Translation.tr("Critical %1 %").arg(page.battery.critical) }
                Threshold { icon: "battery_2_bar"; iconColour: Appearance.colors.colTertiary; text: Translation.tr("Low %1 %").arg(page.battery.low) }
                Threshold { icon: "battery_full"; text: page.battery.full > 100 ? Translation.tr("Full: no notification") : Translation.tr("Full %1 %").arg(page.battery.full) }
            }
        }
        ContentSubsection {
            title: Translation.tr("Notifications")
            ConfigSpinBox {
                text: Translation.tr("Low battery warning at")
                description: Translation.tr("A notification when the battery drops to this")
                option: "battery.low"
                suffix: "%"
                from: 1
                to: 50
                stepSize: 1
            }
            ConfigSpinBox {
                text: Translation.tr("Critical battery warning at")
                description: Translation.tr("A louder warning when it's nearly empty")
                option: "battery.critical"
                suffix: "%"
                from: 1
                to: 25
                stepSize: 1
            }
            ConfigSpinBox {
                text: Translation.tr("Fully charged at")
                tooltip: Translation.tr("A notification to unplug when charging reaches this. 101 % turns it off")
                option: "battery.full"
                suffix: "%"
                from: 90
                to: 101
                stepSize: 1
            }
        }
        ContentSubsection {
            title: Translation.tr("When it runs out")
            ConfigSwitch {
                text: Translation.tr("Shut down when the battery is empty")
                option: "battery.automaticSuspend"
                tooltip: Translation.tr("With a notification first, so you can cancel it")
            }
            ConfigSpinBox {
                text: Translation.tr("Shut down at")
                description: Translation.tr("Where an empty battery shuts the laptop down, so it doesn't die mid-sleep")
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
