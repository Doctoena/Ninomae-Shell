pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

// Display: each screen's brightness and refresh rate, night light (its warmth inside while it's on) and its timer, anti-flashbang
ColumnLayout {
    id: page
    spacing: 14
    readonly property var night: Config.options.light.night
    // How many screens, when there's more than one, and the night light. Their brightness is in the rows
    readonly property string subtitle: [
        Brightness.monitors.length > 1 ? Translation.tr("%1 screens").arg(Brightness.monitors.length) : "",
        Hyprsunset.active ? Translation.tr("Night light on") : Translation.tr("Night light off")
    ].filter(s => s).join(" · ")

    // Screens with more than one rate at their size: { monitor, res, rates (fastest first), rate (now) }
    readonly property var rateScreens: Hyprland.monitors.values.map(monitor => {
        const m = monitor.lastIpcObject ?? {};
        const res = `${m.width}x${m.height}`;
        const rates = [...new Set((m.availableModes ?? []).map(s => s.match(/^(\d+x\d+)@([\d.]+)Hz$/))
            .filter(x => x && x[1] === res).map(x => x[2]))].sort((a, b) => parseFloat(b) - parseFloat(a));
        return { monitor: m, res: res, rates: rates, rate: (m.refreshRate ?? 0).toFixed(2) };
    }).filter(s => s.rates.length > 1 && !s.monitor.disabled)
    Component.onCompleted: Hyprland.refreshMonitors()
    Timer { id: rateRefresh; interval: 600; onTriggered: Hyprland.refreshMonitors() } // Once the new rate is on

    Repeater { // A card for each screen: its brightness, and its refresh rate when there's a choice
        model: Brightness.monitors
        delegate: ContentSection {
            id: screenCard
            required property var modelData
            readonly property var rates: page.rateScreens.find(s => s.monitor.name === modelData.screen?.name) ?? null
            // The laptop's own screen by that name (its model is a part number), an external one by its model
            title: modelData.isDdc ? (modelData.screen?.model || modelData.screen?.name || Translation.tr("Screen"))
                : Translation.tr("Built-in screen")
            LevelRow {
                text: Translation.tr("Brightness")
                symbol: screenCard.modelData.isDdc ? "desktop_windows" : "laptop"
                enabled: screenCard.modelData.ready
                level: screenCard.modelData.brightness
                onMoved: value => screenCard.modelData.setBrightness(value)
            }
            SettingRow { // Fast and smooth, or easy on the battery
                id: rateRow
                visible: screenCard.rates !== null
                readonly property var modes: screenCard.rates ?? { monitor: {}, res: "", rates: [], rate: "0" }
                text: Translation.tr("Refresh rate")
                description: !screenCard.modelData.isDdc && Battery.available
                    ? Translation.tr("Lower lasts longer on battery") : Translation.tr("Higher is smoother")
                leading: RowSquircle { symbol: "speed" }
                ConfigSelectionArray {
                    Layout.fillWidth: false
                    fitWidth: 64 * rateRow.modes.rates.length + 2 * (rateRow.modes.rates.length - 1)
                    // Whole numbers (143.99 → 144 Hz), unless two round alike (59.94 and 60)
                    options: rateRow.modes.rates.map(r => {
                        const n = Math.round(parseFloat(r));
                        const clash = rateRow.modes.rates.filter(o => Math.round(parseFloat(o)) === n).length > 1;
                        return { displayName: clash ? `${parseFloat(r).toFixed(2)} Hz` : `${n} Hz`, value: r };
                    })
                    currentValue: rateRow.modes.rates.find(r => Math.abs(parseFloat(r) - parseFloat(rateRow.modes.rate)) < 0.5)
                        ?? rateRow.modes.rate
                    onSelected: value => {
                        DeviceSettings.saveMonitor(rateRow.modes.monitor.description, { mode: `${rateRow.modes.res}@${value}` });
                        rateRefresh.restart();
                    }
                }
            }
        }
    }
    ContentSection { // Easier on the eyes: Night light and its timer, then Anti-flashbang (each row names itself)
        title: Translation.tr("Comfort")
        FeatureCard { // One card: the switch, and while it's on a tint and its warmth
            id: nightCard
            active: Hyprsunset.active
            switchable: true
            symbol: "nightlight"
            text: Translation.tr("Night light")
            description: nightCard.active ? (page.night.automatic ? Translation.tr("On until %1").arg(page.night.to) : Translation.tr("On"))
                : page.night.automatic ? Translation.tr("Off. Comes on at %1").arg(page.night.from) : Translation.tr("Off")
            onSwitched: on => Hyprsunset.toggle(on)
            RowLayout { // Warmth: the slider between its name and the figure
                visible: nightCard.active
                Layout.fillWidth: true
                Layout.leftMargin: nightCard.indent
                spacing: 12
                StyledText {
                    Layout.preferredWidth: 160 // Its slider starts where the brightness rows' do
                    text: Translation.tr("Warmth")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: nightCard.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                }
                CapsuleSlider { // Right is warmer: the level runs from 6500 K down to 1200 K, in steps of 100
                    Layout.leftMargin: 2
                    level: (6500 - page.night.colorTemperature) / 5300
                    trackGradient: WarmthGradient { id: warmthColours } // Night light's colours, as in Settings
                    knobRing: warmthColours.colourAt(level)
                    unit: "K"
                    figureValue: page.night.colorTemperature
                    figureFrom: 1200
                    figureTo: 6500
                    figureStep: 100
                    onMoved: value => Config.options.light.night.colorTemperature = Math.round((6500 - value * 5300) / 100) * 100
                    onAccepted: figure => Config.options.light.night.colorTemperature = Math.round(figure)
                }
            }
        }
        SwitchRow { // By the clock. Also while night light's off, to have it come on tonight
            text: Translation.tr("Automatic")
            description: Translation.tr("Night light from %1 to %2").arg(page.night.from).arg(page.night.to)
            leading: RowSquircle { symbol: "schedule"; accent: page.night.automatic }
            on: page.night.automatic
            onSwitched: on => Config.set("light.night.automatic", on)
        }
        SwitchRow {
            text: Translation.tr("Anti-flashbang")
            description: Translation.tr("Turns the screen down when something very bright is up, in dark mode")
            leading: RowSquircle { symbol: "flare"; accent: Config.options.light.antiFlashbang.enable }
            on: Config.options.light.antiFlashbang.enable
            onSwitched: on => Config.set("light.antiFlashbang.enable", on)
        }
    }
    PageLinks {
        links: [{ symbol: "monitor", label: Translation.tr("Display settings"),
            run: () => Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh"), "display"]) }]
    }
}
