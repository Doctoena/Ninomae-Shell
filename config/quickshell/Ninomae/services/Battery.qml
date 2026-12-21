pragma Singleton
import qs.services
import qs.modules.common
import qs.modules.common.functions
import Quickshell
import Quickshell.Services.UPower
import QtQuick
import Quickshell.Io
import Qt.labs.folderlistmodel
Singleton {
    id: root
    readonly property bool available: UPower.displayDevice.isLaptopBattery
    readonly property var chargeState: UPower.displayDevice.state
    readonly property bool isCharging: chargeState == UPowerDeviceState.Charging
    readonly property bool isFullyCharged: chargeState == UPowerDeviceState.FullyCharged
    // On the charger whether or not it's charging (a charge limit holds it at PendingCharge)
    readonly property bool isPluggedIn: isCharging || isFullyCharged || chargeState == UPowerDeviceState.PendingCharge
    readonly property real percentage: UPower.displayDevice.percentage
    readonly property int percent: Math.round(percentage * 100) // For display: bar, popup, lock screen
    readonly property real energyRate: UPower.displayDevice?.changeRate ?? 0
    readonly property real timeToEmpty: UPower.displayDevice?.timeToEmpty ?? 0 // 0 for a moment after a reload, until UPower answers
    readonly property real timeToFull: UPower.displayDevice?.timeToFull ?? 0

    readonly property bool soundEnabled: Config.options.sounds.battery
    readonly property bool isLow: available && percentage <= Config.options.battery.low / 100
    readonly property bool isLowAndUnplugged: isLow && !isPluggedIn
    readonly property bool isCriticalAndUnplugged: available && !isPluggedIn && percentage <= Config.options.battery.critical / 100
    readonly property bool isFullAndCharging: available && isCharging && percentage >= Config.options.battery.full / 100
    // At the last level the laptop shuts down cleanly. It used to suspend, which kept draining until the battery
    // died in its sleep (a hard power-off, session lost); there's no disk swap to hibernate to. The config keys
    // keep their old names (automaticSuspend, suspend) so existing settings still apply
    readonly property bool allowAutomaticShutdown: Config.options.battery.automaticSuspend
    readonly property bool shouldShutDown: allowAutomaticShutdown && available && !isPluggedIn
        && percentage <= Config.options.battery.suspend / 100

    // The level as a glyph's fill (battery_1_bar … battery_full), for the bar and the lock screen.
    // Charging has its own steps (battery_charging_20 … _full), so the fill still tracks the level
    readonly property string icon: isCharging ? chargingIcon : isLow ? "battery_alert"
        : percentage >= 0.95 ? "battery_full" : `battery_${Math.max(0, Math.min(6, Math.round(percentage * 7)))}_bar`
    readonly property string chargingIcon: {
        if (percentage >= 0.95) return "battery_charging_full";
        const steps = [20, 30, 50, 60, 80, 90]; // The glyphs the font has; take the nearest
        return `battery_charging_${steps.find((s, i) => i === steps.length - 1 || percent < (s + steps[i + 1]) / 2)}`;
    }

    // Health from UPower's battery device (the display device is an aggregate without it); technology and
    // voltage, which UPower doesn't expose, from sysfs. No processes
    readonly property UPowerDevice batteryDevice: UPower.devices.values.find(d => d.isLaptopBattery) ?? null
    readonly property bool healthKnown: batteryDevice?.healthSupported ?? false
    readonly property real healthPercent: healthKnown ? batteryDevice.healthPercentage : 100
    readonly property string sysfsPath: batteryDevice?.nativePath ? `/sys/class/power_supply/${batteryDevice.nativePath}` : ""
    property string technology: ""
    property real voltage: 0
    FileView {
        path: root.sysfsPath ? `${root.sysfsPath}/technology` : ""
        onLoaded: root.technology = text().trim()
        onLoadFailed: () => {}
    }
    FileView { id: voltageFile; path: root.sysfsPath ? `${root.sysfsPath}/voltage_now` : ""; blockAllReads: true; onLoadFailed: () => {} }
    function readVoltage() {
        if (!root.sysfsPath) return;
        voltageFile.reload();
        const microvolts = parseInt(voltageFile.text());
        root.voltage = isNaN(microvolts) ? 0 : microvolts / 1e6;
    }
    Timer {
        interval: 300000 // Voltage drifts slowly; the popup only shows one decimal
        running: root.available
        repeat: true
        triggeredOnStart: true
        onTriggered: root.readVoltage()
    }

    // Charge history from UPower's own log, /var/lib/upower/history-charge-<model>-<design Wh>.dat: one
    // "unix time<TAB>percent<TAB>state" line per change, written out every few minutes. No processes
    readonly property int historySpan: 12 * 3600 // Seconds the popup's graph covers
    property var history: [] // [{ t: unix seconds, v: 0..1 }], oldest first, from the last sample before the span
    // Plugged in or not over the span: the state as it began (null if the log starts inside it) and each change since,
    // [{ t: unix seconds, plugged }], oldest first. The first entry is the log's start when the state is null
    property var historyStartPlugged: null
    property var historyChanges: []
    property real _historySince: 0 // Last plug/unplug in the log, and whether the log ends plugged in
    property bool _historyPlugged: false
    property real _liveSince: 0 // Last plug/unplug seen while running (the log can lag by minutes)
    // When the charger was last plugged in or unplugged (unix seconds), 0 if unknown
    readonly property real pluggedSince: _historyPlugged === isPluggedIn ? _historySince : _liveSince
    FolderListModel {
        id: historyFolder
        folder: root.available ? "file:///var/lib/upower" : "" // No listing without a battery
        // The design capacity in the name isn't exposed, so match by model
        nameFilters: [`history-charge-${(root.batteryDevice?.model ?? "").replace(/ /g, "_")}-*.dat`]
        showDirs: false
    }
    FileView {
        path: root.available && historyFolder.count > 0 ? historyFolder.get(0, "filePath") : ""
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parseHistory(text())
        onLoadFailed: () => {}
    }
    function parseHistory(text) {
        const from = Date.now() / 1000 - root.historySpan;
        const points = [], changes = [];
        let since = 0, plugged = null, startPlugged = null;
        for (const line of text.split("\n")) {
            const [t, v, state] = line.split("\t");
            const time = Number(t);
            if (!time || !state || state === "unknown") continue;
            const nowPlugged = state !== "discharging";
            if (plugged !== null && nowPlugged !== plugged) since = time;
            if (time < from) startPlugged = nowPlugged;
            else if (nowPlugged !== plugged) changes.push({ t: time, plugged: nowPlugged });
            plugged = nowPlugged;
            const point = { t: time, v: Number(v) / 100 };
            if (time < from) points.splice(0, points.length, point); // Only the latest one before the span
            else points.push(point);
        }
        root.history = points;
        root.historyStartPlugged = startPlugged;
        root.historyChanges = changes;
        root._historySince = since;
        root._historyPlugged = plugged ?? false;
    }

    // ── Warnings ──
    // Titles are shared by the notifications and the cleanup that matches them
    readonly property string lowTitle: Translation.tr("Low battery")
    readonly property string criticalTitle: Translation.tr("Critically low battery")
    readonly property string fullTitle: Translation.tr("Battery full")
    readonly property string shutdownTitle: Translation.tr("Battery empty, shutting down")
    // The Settings window loads this service too, for its battery readouts. Only the shell warns, plays the
    // plug sounds and counts down to shutdown, or each would happen twice. open-settings.sh marks Settings
    readonly property bool inSettingsApp: Quickshell.env("NINOMAE_SETTINGS_APP") === "1"
    function formatTime(seconds) { // "1h 5m", "24m"
        const h = Math.floor(seconds / 3600);
        const m = Math.floor((seconds % 3600) / 60);
        return h > 0 ? `${h}h ${m}m` : `${m}m`;
    }
    // "12% left, about 24m." (UPower's estimate can be missing right after unplugging: then just the percentage)
    function leftLine() {
        return timeToEmpty > 60 ? Translation.tr("%1% left, about %2.").arg(percent).arg(formatTime(timeToEmpty))
            : Translation.tr("%1% left.").arg(percent);
    }
    function warn(title, body, critical, sound) {
        if (root.inSettingsApp) return;
        Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", critical ? "critical" : "normal", title, body]);
        if (root.soundEnabled) Audio.playSystemSound(sound);
    }
    onIsLowAndUnpluggedChanged: if (isLowAndUnplugged) warn(lowTitle, leftLine() + " " + Translation.tr("Plug in soon."), true, "dialog-warning")
    onIsCriticalAndUnpluggedChanged: if (isCriticalAndUnplugged) warn(criticalTitle, allowAutomaticShutdown
        ? leftLine() + " " + Translation.tr("Please charge!\nShuts down automatically at %1%").arg(Config.options.battery.suspend)
        : leftLine() + " " + Translation.tr("Please charge!"), true, "suspend-error")
    onIsFullAndChargingChanged: if (isFullAndCharging) warn(fullTitle, Translation.tr("Please unplug the charger"), false, "complete")

    // A minute's warning before shutting down: plugging in or pressing Cancel keeps it on
    onShouldShutDownChanged: {
        if (root.inSettingsApp) return;
        if (shouldShutDown) {
            shutdownCountdown.restart();
            shutdownWarning.running = true;
            if (root.soundEnabled) Audio.playSystemSound("suspend-error");
        } else {
            shutdownCountdown.stop();
            shutdownWarning.running = false;
        }
    }
    Timer {
        id: shutdownCountdown
        interval: 60000
        onTriggered: if (root.shouldShutDown) Session.poweroff(true) // Asks windows to close first, then goes regardless
    }
    Process {
        id: shutdownWarning
        // -A waits for the notification and prints the action's name if it's pressed
        command: ["notify-send", "-a", "Battery", "-u", "critical", "-A", `cancel=${Translation.tr("Cancel")}`,
            root.shutdownTitle, Translation.tr("Shutting down in 1 minute. Plug in or press Cancel to stay on.")]
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() === "cancel") shutdownCountdown.stop()
        }
    }

    // Battery warnings go stale once the charger changes: low/critical/shutdown when it's plugged in, "full,
    // unplug" when it's unplugged. Also on startup, for ones saved from an earlier session
    function clearStaleWarnings() {
        const stale = root.isPluggedIn ? [root.lowTitle, root.criticalTitle, root.shutdownTitle] : [root.fullTitle];
        Notifications.list.filter(n => n.appName === "Battery" && stale.includes(n.summary))
            .forEach(n => Notifications.discardNotification(n.notificationId));
    }
    // At startup the battery, its charger state and the saved notifications each turn up in their own
    // time; tidy up once all three are there (after that, plugging in or out does it)
    readonly property bool readyToTidy: !inSettingsApp && available && chargeState !== UPowerDeviceState.Unknown && Notifications.loaded
    onReadyToTidyChanged: if (readyToTidy) clearStaleWarnings()
    onIsPluggedInChanged: {
        if (!root.available) return;
        root._liveSince = Date.now() / 1000;
        root.readVoltage(); // Jumps on plug/unplug
        if (root.inSettingsApp) return;
        root.clearStaleWarnings();
        if (root.soundEnabled) Audio.playSystemSound(isPluggedIn ? "power-plug" : "power-unplug");
    }
}
