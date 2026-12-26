pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower

// Power: the power mode (power-profiles-daemon) as one segmented strip (the header says what it does) over the battery, then
// Keep awake and Game mode
ColumnLayout {
    id: page
    spacing: 14
    readonly property var modes: [
        { profile: PowerProfile.PowerSaver, symbol: "eco", name: Translation.tr("Power saver"),
            description: Translation.tr("Quieter and cooler, longer battery") },
        { profile: PowerProfile.Balanced, symbol: "balance", name: Translation.tr("Balanced"),
            description: Translation.tr("Fast when it needs to be") },
        { profile: PowerProfile.Performance, symbol: "bolt", name: Translation.tr("Performance"),
            description: Translation.tr("Full speed for games, louder fans") },
    ].filter(m => m.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
    readonly property var currentMode: modes.find(m => m.profile === PowerProfiles.profile)
    readonly property real seconds: Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty
    readonly property string timeLeft: !Battery.available || Battery.isFullyCharged || seconds <= 60 ? ""
        : Battery.isCharging ? Translation.tr("full in about %1").arg(Battery.formatTime(seconds))
        : Translation.tr("about %1 left").arg(Battery.formatTime(seconds))
    readonly property string subtitle: currentMode?.description ?? "" // The battery's row says the rest

    ContentSection {
        title: Battery.available ? Translation.tr("Mode and battery") : Translation.tr("Power mode")
        SettingsCard { // The modes in one strip
            id: modeCard
            leftPadding: 12
            rightPadding: 12
            verticalPadding: 12
            ConfigSelectionArray {
                Layout.fillWidth: false
                fitWidth: Math.max(0, modeCard.width - 24)
                stretch: true // The modes across the card
                options: page.modes.map(m => ({ displayName: m.name, icon: m.symbol, value: m.profile, tip: m.description }))
                currentValue: PowerProfiles.profile
                onSelected: value => PowerProfiles.profile = value
            }
        }
        SettingRow { // The charge: its state, the time to go, the percentage on a piece like the links'
            visible: Battery.available
            text: Battery.isFullyCharged ? Translation.tr("Full") : Battery.isCharging ? Translation.tr("Charging")
                : Battery.isPluggedIn ? Translation.tr("Plugged in") : Translation.tr("On battery")
            description: page.timeLeft.charAt(0).toUpperCase() + page.timeLeft.slice(1)
            leading: RowSquircle { symbol: Battery.icon; accent: Battery.isPluggedIn }
            ChargePiece {
                percent: Battery.percent
                charging: Battery.isCharging
                plugged: Battery.isPluggedIn
            }
        }
    }
    ContentSection {
        title: Translation.tr("Extras")
        SwitchRow {
            text: Translation.tr("Keep awake")
            description: Translation.tr("The screen stays on, no sleep")
            leading: RowSquircle { symbol: "coffee"; accent: Idle.inhibit }
            on: Idle.inhibit
            onSwitched: on => { if (on !== Idle.inhibit) Idle.toggleInhibit(); }
        }
        SwitchRow {
            text: Translation.tr("Game mode")
            description: Translation.tr("No animations, blur or gaps, for more frames")
            leading: RowSquircle { symbol: "sports_esports"; accent: GameModeService.active }
            on: GameModeService.active
            onSwitched: on => on ? GameModeService.enable() : GameModeService.disable()
        }
    }
    PageLinks {
        links: [{ symbol: "settings_power", label: Translation.tr("Power settings"),
            run: () => Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh"), "power"]) }]
    }
}
