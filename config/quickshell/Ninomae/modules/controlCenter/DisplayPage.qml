pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

// Display: each screen's brightness, night light (one card: its warmth and timer inside while it's on), anti-flashbang
ColumnLayout {
    id: page
    spacing: 14
    readonly property var night: Config.options.light.night
    // Where it stands: one screen's brightness (or how many screens), and the night light
    readonly property string subtitle: [
        Brightness.monitors.length === 1 ? Translation.tr("%1 % bright").arg(Math.round(Brightness.monitors[0].brightness * 100))
            : Translation.tr("%1 screens").arg(Brightness.monitors.length),
        Hyprsunset.active ? Translation.tr("night light on") : Translation.tr("night light off")
    ].join(" · ")

    ContentSection {
        title: Translation.tr("Brightness")
        Repeater {
            model: Brightness.monitors
            delegate: LevelRow {
                id: screenRow
                required property var modelData
                // The laptop's own screen by that name (its model is a part number), an external one by its model
                text: modelData.isDdc ? (modelData.screen?.model || modelData.screen?.name || Translation.tr("Screen"))
                    : Translation.tr("Built-in screen")
                description: modelData.isDdc ? Translation.tr("%1 · external screen").arg(modelData.screen?.name ?? "")
                    : [modelData.screen?.model, modelData.screen?.name].filter(s => s).join(" · ")
                symbol: modelData.isDdc ? "desktop_windows" : "laptop"
                enabled: modelData.ready
                level: modelData.brightness
                onMoved: value => screenRow.modelData.setBrightness(value)
            }
        }
    }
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

    ContentSection { // Fast and smooth, or easy on the battery
        visible: page.rateScreens.length > 0
        title: Translation.tr("Refresh rate")
        Repeater {
            model: page.rateScreens
            delegate: SettingRow {
                id: rateRow
                required property var modelData
                readonly property bool builtIn: modelData.monitor.name?.startsWith("eDP") ?? false
                text: builtIn ? Translation.tr("Built-in screen") : (modelData.monitor.model || modelData.monitor.name)
                description: rateRow.builtIn && Battery.available
                    ? Translation.tr("Lower lasts longer on battery") : Translation.tr("Higher is smoother")
                leading: RowSquircle { symbol: "speed" }
                ConfigSelectionArray {
                    Layout.fillWidth: false
                    fitWidth: 64 * rateRow.modelData.rates.length + 2 * (rateRow.modelData.rates.length - 1)
                    // Whole numbers (143.99 → 144 Hz), unless two round alike (59.94 and 60)
                    options: rateRow.modelData.rates.map(r => {
                        const n = Math.round(parseFloat(r));
                        const clash = rateRow.modelData.rates.filter(o => Math.round(parseFloat(o)) === n).length > 1;
                        return { displayName: clash ? `${parseFloat(r).toFixed(2)} Hz` : `${n} Hz`, value: r };
                    })
                    currentValue: rateRow.modelData.rates.find(r => Math.abs(parseFloat(r) - parseFloat(rateRow.modelData.rate)) < 0.5)
                        ?? rateRow.modelData.rate
                    onSelected: value => {
                        DeviceSettings.saveMonitor(rateRow.modelData.monitor.description, { mode: `${rateRow.modelData.res}@${value}` });
                        rateRefresh.restart();
                    }
                }
            }
        }
    }
    ContentSection { // Easier on the eyes: Night light, then Anti-flashbang (each row names itself)
        title: Translation.tr("Comfort")
        FeatureCard { // One card: the switch, and while it's on, a tint and its warmth and timer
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
            RowLayout { // Automatic: on and off by the clock
                visible: nightCard.active
                Layout.fillWidth: true
                Layout.leftMargin: nightCard.indent
                spacing: 12
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Automatic, %1 to %2").arg(page.night.from).arg(page.night.to)
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: nightCard.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                }
                StyledSwitch {
                    sizeScale: 0.6
                    checked: page.night.automatic
                    onClicked: Config.set("light.night.automatic", checked)
                }
            }
        }
        SwitchRow {
            text: Translation.tr("Anti-flashbang")
            description: Translation.tr("Dims a window that's far brighter than the rest. Experimental")
            leading: RowSquircle { symbol: "flare" }
            on: Config.options.light.antiFlashbang.enable
            onSwitched: on => Config.set("light.antiFlashbang.enable", on)
        }
    }
    PageLinks {
        links: [{ symbol: "monitor", label: Translation.tr("Display settings"),
            run: () => Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh"), "display"]) }]
    }
}
