import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.UPower

/**
 * The search's Shell segment (V5a): the shell's own controls, working right in the rows, in two cards (sound and
 * connections, then power and screen). The chosen row is solid accent, as the search's chosen result. No controls
 * on the right: an on/off one's symbol lights up when it's on, a level or the power mode is named under its name.
 * Clicking a row (or Enter) flips it, mutes, opens Settings or goes to the next power mode; scrolling over a level
 * or the power mode moves it, as do Left/Right. Up/Down choose. Typing filters them by name.
 */
ColumnLayout {
    id: root
    property string query: ""
    property var screen: null
    signal closeRequested()
    spacing: 8

    readonly property var brightnessMonitor: Brightness.getMonitorForScreen(root.screen)
    readonly property bool hasPerformance: PowerProfiles.hasPerformanceProfile
    readonly property var powerProfiles: hasPerformance ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
        : [PowerProfile.PowerSaver, PowerProfile.Balanced]
    function deviceName(node) { // As the control centre's Sound page names them
        const name = node?.description || node?.nickname || node?.name || "";
        if (/^Built-in Audio/i.test(name))
            return /hdmi|displayport/i.test(name) ? "HDMI" : Translation.tr("Speakers");
        return name.replace(/\s+((Analog|Digital)\s+)?(Stereo|Mono)\b.*$/i, "")
            .replace(/(\s+(Wireless|Gaming|USB|Receiver|Dongle|Adapter|Audio))+\s*$/i, "");
    }
    function batteryLine() {
        if (!Battery.available) return Translation.tr("Plugged in");
        const t = Battery.isPluggedIn ? Battery.timeToFull : Battery.timeToEmpty;
        const h = Math.floor(t / 3600), m = Math.round((t % 3600) / 60);
        const left = t > 0 ? (h > 0 ? Translation.tr("%1 h %2 min").arg(h).arg(m) : Translation.tr("%1 min").arg(m)) : "";
        return `${Translation.tr("Battery")} ${Battery.percent} %` + (left === "" ? "" : ` · ${Battery.isPluggedIn ? Translation.tr("full in %1").arg(left) : Translation.tr("%1 left").arg(left)}`);
    }

    // Every control: its card, name, words it's found by, and what it is
    readonly property var controls: [
        { key: "volume", group: 0, name: Translation.tr("Volume"), words: "volume sound audio speakers mute", kind: "slider" },
        { key: "wifi", group: 0, name: Translation.tr("Wi-Fi"), words: "wi-fi wifi internet network wireless", kind: "switch" },
        { key: "bluetooth", group: 0, name: Translation.tr("Bluetooth"), words: "bluetooth headphones", kind: "switch", hidden: !BluetoothStatus.available },
        { key: "dnd", group: 0, name: Translation.tr("Do not disturb"), words: "do not disturb notifications silent quiet", kind: "switch" },
        { key: "power", group: 1, name: Translation.tr("Power mode"), words: "power mode profile battery performance saver", kind: "choice" },
        { key: "brightness", group: 1, name: Translation.tr("Brightness"), words: "brightness screen display backlight", kind: "slider", hidden: !root.brightnessMonitor },
        { key: "night", group: 1, name: Translation.tr("Night light"), words: "night light warm blue light hyprsunset", kind: "switch" },
        { key: "settings", group: 1, name: Translation.tr("Ninomae Settings"), words: "settings preferences ninomae", kind: "open" },
    ]
    readonly property string q: query.trim().toLowerCase()
    readonly property var shown: controls.filter(c => !c.hidden && (q === "" || c.name.toLowerCase().includes(q) || c.words.includes(q)))
    readonly property int count: shown.length
    property int currentIndex: 0
    onShownChanged: currentIndex = 0
    readonly property var current: shown[currentIndex] ?? null

    // ---- What each control shows and does ----
    function symbol(key) {
        switch (key) {
        case "volume": return Audio.sink?.audio?.muted ? "volume_off" : "volume_up";
        case "wifi": return Network.wifiEnabled ? "wifi" : "wifi_off";
        case "bluetooth": return BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled";
        case "dnd": return Notifications.silent ? "notifications_paused" : "notifications";
        case "power": return PowerProfiles.profile === PowerProfile.PowerSaver ? "eco" : PowerProfiles.profile === PowerProfile.Performance ? "bolt" : "balance";
        case "brightness": return "light_mode";
        case "night": return "nightlight";
        default: return "settings";
        }
    }
    function subtitle(key) {
        switch (key) {
        case "volume": return Audio.sink?.audio?.muted ? Translation.tr("Muted") : `${root.deviceName(Audio.sink)} · ${root.percent("volume")}`;
        case "wifi": return !Network.wifiEnabled ? Translation.tr("Off") : Network.networkName || Translation.tr("Not connected");
        case "bluetooth": {
            const d = BluetoothStatus.firstActiveDevice;
            if (!BluetoothStatus.enabled) return Translation.tr("Off");
            if (!d) return Translation.tr("On");
            return d.name + (d.batteryAvailable ? ` · ${Math.round(d.battery * 100)} %` : "");
        }
        case "dnd": return Notifications.silent ? Translation.tr("On: pop-ups held back") : Translation.tr("Off");
        case "power": return `${root.profileName(PowerProfiles.profile)} · ${root.batteryLine()}`;
        case "brightness": return `${root.screen?.name ?? ""} · ${root.percent("brightness")}`;
        case "night": return `${Config.options.light.night.colorTemperature} K`;
        default: return Translation.tr("Everything else");
        }
    }
    function percent(key) { return `${Math.round(root.level(key) * 100)} %`; }
    function profileName(profile) {
        return profile === PowerProfile.PowerSaver ? Translation.tr("Saver")
            : profile === PowerProfile.Performance ? Translation.tr("Fast") : Translation.tr("Balanced");
    }
    function isOn(key) {
        switch (key) {
        case "wifi": return Network.wifiEnabled;
        case "bluetooth": return BluetoothStatus.enabled;
        case "dnd": return Notifications.silent;
        case "night": return Hyprsunset.active;
        default: return false;
        }
    }
    function level(key) {
        if (key === "volume") return Audio.sink?.audio?.volume ?? 0;
        if (key === "brightness") return root.brightnessMonitor?.brightness ?? 0;
        return 0;
    }
    function setLevel(key, v) {
        v = Math.max(0, Math.min(1, v));
        if (key === "volume" && Audio.sink?.audio) Audio.sink.audio.volume = v;
        else if (key === "brightness") root.brightnessMonitor?.setBrightness(Math.max(0.01, v));
    }
    function flip(key) {
        switch (key) {
        case "volume": if (Audio.sink?.audio) Audio.sink.audio.muted = !Audio.sink.audio.muted; break;
        case "wifi": Network.toggleWifi(); break;
        case "bluetooth": if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled; break;
        case "dnd": Notifications.silent = !Notifications.silent; break;
        case "night": Hyprsunset.toggle(); break;
        case "settings":
            root.closeRequested();
            Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh")]);
            break;
        }
    }
    function stepChoice(dir, wrap = false) { // The arrows stop at the ends, a click goes round
        const n = root.powerProfiles.length;
        const i = root.powerProfiles.indexOf(PowerProfiles.profile) + dir;
        PowerProfiles.profile = root.powerProfiles[wrap ? (i + n) % n : Math.max(0, Math.min(n - 1, i))];
    }
    function press(control) { // A click on the row, or Enter: switches, mutes, opens, or the next power mode
        if (control.kind === "choice") root.stepChoice(1, true);
        else root.flip(control.key);
    }
    // ---- The keys, from the search field ----
    function move(dy) {
        if (root.count === 0) return;
        root.currentIndex = Math.max(0, Math.min(root.count - 1, root.currentIndex + dy));
    }
    function horizontal(dx) { // Whether it was used
        const c = root.current;
        if (!c) return false;
        if (c.kind === "slider") { root.setLevel(c.key, root.level(c.key) + dx * 0.05); return true; }
        if (c.kind === "choice") { root.stepChoice(dx); return true; }
        return false;
    }
    function activate() {
        if (root.current) root.press(root.current);
    }

    Repeater {
        model: [0, 1]
        Rectangle { // A card (the control centre's L2): the rows flat on it, hairlines between
            id: card
            required property int modelData
            readonly property var rows: root.shown.filter(c => c.group === card.modelData)
            visible: rows.length > 0
            Layout.fillWidth: true
            implicitHeight: cardColumn.implicitHeight + 8
            radius: 18
            color: Appearance.ink(0.035)
            border { width: 1; color: Appearance.ink(0.08) }
            ColumnLayout {
                id: cardColumn
                x: 4; y: 4
                width: parent.width - 8
                spacing: 0
                Repeater {
                    model: card.rows
                    ControlRow {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        control: modelData
                        hairline: index > 0 && !chosen && root.shown.indexOf(card.rows[index - 1]) !== root.currentIndex
                    }
                }
            }
        }
    }

    component ControlRow: Item {
        id: row
        property var control
        property bool hairline: false
        readonly property bool chosen: root.current?.key === control.key // By key: the model hands the row a copy
        // Being chosen eases in as the search's results do (in slower, out quickly); the colours follow it
        property real reveal: chosen ? 1 : 0
        Behavior on reveal {
            NumberAnimation {
                duration: row.chosen ? 300 : 90
                easing.type: Easing.BezierSpline
                easing.bezierCurve: row.chosen ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel
            }
        }
        // An on/off one being on, eased the same way
        property real lit: control.kind === "switch" && root.isOn(control.key) ? 1 : 0
        Behavior on lit { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        function blend(plain, onChosen) { return ColorUtils.mix(onChosen, plain, row.reveal); }
        readonly property color ink: blend(Appearance.colors.colOnLayer3, Appearance.colors.colOnPrimary)
        implicitHeight: 56
        Rectangle { // The line between it and the row above
            visible: row.hairline
            x: 56; width: parent.width - 64; height: 1
            color: Appearance.ink(0.07)
        }
        Rectangle { // Chosen: solid accent, its soft glow
            visible: row.reveal > 0
            opacity: row.reveal
            scale: 0.96 + 0.04 * row.reveal
            anchors { fill: parent; margins: 3 }
            radius: 20
            color: Appearance.colors.colPrimary
            Rectangle { z: -1; anchors { fill: parent; margins: -3 } radius: 23; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) }
        }
        MouseArea { // Pointing chooses it, clicking it presses it
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.currentIndex = root.shown.findIndex(c => c.key === row.control.key)
            onClicked: root.press(row.control)
        }
        WheelHandler { // Scrolling moves a level or the power mode
            enabled: row.control.kind === "slider" || row.control.kind === "choice"
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const dir = event.angleDelta.y > 0 ? 1 : event.angleDelta.y < 0 ? -1 : 0;
                if (row.control.kind === "slider") root.setLevel(row.control.key, root.level(row.control.key) + dir * 0.05);
                else if (dir !== 0) root.stepChoice(dir);
            }
        }
        Rectangle { // Its symbol on a squircle, lit when it's a switch that's on (no switch on the right)
            x: 11; anchors.verticalCenter: parent.verticalCenter
            width: 36; height: 36; radius: 11
            color: ColorUtils.mix(row.blend(Appearance.colors.colPrimary, Appearance.colors.colOnPrimary),
                row.blend(ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.9), ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.86)), row.lit)
            Rectangle { // Its glow, lit (not on the solid row)
                z: -1
                visible: opacity > 0
                opacity: row.lit * (1 - row.reveal)
                anchors { fill: parent; margins: -3 }
                radius: 14
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.symbol(row.control.key)
                iconSize: 19
                fill: 1
                color: ColorUtils.mix(row.blend(Appearance.colors.colOnPrimary, Appearance.colors.colPrimary),
                    row.blend(Appearance.colors.colPrimary, Appearance.colors.colOnPrimary), row.lit)
            }
        }
        ColumnLayout {
            x: 58; width: parent.width - x - 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                text: row.control.name
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: row.chosen ? Font.DemiBold : Font.Normal
                color: row.ink
            }
            StyledText {
                Layout.fillWidth: true
                text: root.subtitle(row.control.key)
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: row.blend(Appearance.colors.colSubtext, ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.25))
            }
        }
    }
}
