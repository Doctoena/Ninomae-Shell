pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower

// Power: the power mode (power-profiles-daemon) as one segmented strip, what it does under it, then the battery,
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
    readonly property string subtitle: [currentMode?.name, Battery.available ? `${Battery.percent} %` : "", timeLeft].filter(s => s).join(" · ")

    ContentSection {
        title: Translation.tr("Power mode")
        SettingsCard { // The modes in one strip, what the chosen one does under it
            id: modeCard
            leftPadding: 12
            rightPadding: 12
            verticalPadding: 12
            spacing: 10
            ConfigSelectionArray {
                Layout.fillWidth: false
                fitWidth: Math.max(0, modeCard.width - 24)
                stretch: true // The modes across the card
                options: page.modes.map(m => ({ displayName: m.name, icon: m.symbol, value: m.profile, tip: m.description }))
                currentValue: PowerProfiles.profile
                onSelected: value => PowerProfiles.profile = value
            }
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                text: page.currentMode?.description ?? ""
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
        }
    }
    ContentSection {
        title: Battery.available ? Translation.tr("Battery and staying on") : Translation.tr("Staying on")
        SettingRow { // The charge: its state, the time to go, the percentage on a piece like the links'
            visible: Battery.available
            text: Battery.isFullyCharged ? Translation.tr("Full") : Battery.isCharging ? Translation.tr("Charging")
                : Battery.isPluggedIn ? Translation.tr("Plugged in") : Translation.tr("On battery")
            description: page.timeLeft.charAt(0).toUpperCase() + page.timeLeft.slice(1)
            leading: RowSquircle { symbol: Battery.icon; accent: Battery.isPluggedIn }
            Item {
                implicitWidth: chargeRow.implicitWidth + 24
                implicitHeight: 32
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Appearance.ink(0.07)
                }
                Row {
                    id: chargeRow
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialSymbol {
                        visible: Battery.isCharging
                        anchors.verticalCenter: parent.verticalCenter
                        text: "bolt"
                        iconSize: 16
                        fill: 1
                        color: Appearance.colors.colPrimary
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: `${Battery.percent} %`
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer1
                    }
                }
            }
        }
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
