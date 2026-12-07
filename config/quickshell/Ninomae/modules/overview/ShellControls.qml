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
 * connections, then power and screen). The chosen row is solid accent, as the search's chosen result. Typing
 * filters them by name. The keys come from the search field: Up/Down choose, Left/Right move a slider or a choice,
 * Enter flips a switch (mutes the volume, opens Settings).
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
        case "volume": return Audio.sink?.audio?.muted ? Translation.tr("Muted") : root.deviceName(Audio.sink);
        case "wifi": return !Network.wifiEnabled ? Translation.tr("Off") : Network.networkName || Translation.tr("Not connected");
        case "bluetooth": {
            const d = BluetoothStatus.firstActiveDevice;
            if (!BluetoothStatus.enabled) return Translation.tr("Off");
            if (!d) return Translation.tr("On");
            return d.name + (d.batteryAvailable ? ` · ${Math.round(d.battery * 100)} %` : "");
        }
        case "dnd": return Notifications.silent ? Translation.tr("On: pop-ups held back") : Translation.tr("Off");
        case "power": return root.batteryLine();
        case "brightness": return root.screen?.name ?? "";
        case "night": return `${Config.options.light.night.colorTemperature} K`;
        default: return Translation.tr("Everything else");
        }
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
    function stepChoice(dir) {
        const i = root.powerProfiles.indexOf(PowerProfiles.profile);
        PowerProfiles.profile = root.powerProfiles[Math.max(0, Math.min(root.powerProfiles.length - 1, i + dir))];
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
        const c = root.current;
        if (c && c.kind !== "choice") root.flip(c.key);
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
        readonly property bool chosen: root.current === control
        readonly property color ink: chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
        implicitHeight: 56
        Rectangle { // The line between it and the row above
            visible: row.hairline
            x: 56; width: parent.width - 64; height: 1
            color: Appearance.ink(0.07)
        }
        Rectangle { // Chosen: solid accent, its soft glow
            visible: row.chosen
            anchors { fill: parent; margins: 3 }
            radius: 20
            color: Appearance.colors.colPrimary
            Rectangle { z: -1; anchors { fill: parent; margins: -3 } radius: 23; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) }
        }
        MouseArea { // Pointing chooses it, clicking its name flips or opens it
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.currentIndex = root.shown.indexOf(row.control)
            onClicked: if (row.control.kind !== "slider" && row.control.kind !== "choice") root.flip(row.control.key)
        }
        Rectangle { // Its symbol on a squircle
            x: 11; anchors.verticalCenter: parent.verticalCenter
            width: 36; height: 36; radius: 11
            color: row.chosen ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.86) : ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.9)
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.symbol(row.control.key)
                iconSize: 19
                fill: 1
                color: row.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
            }
        }
        ColumnLayout {
            x: 58; width: parent.width - x - controlSlot.width - 24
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
                color: row.chosen ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.25) : Appearance.colors.colSubtext
            }
        }
        Item { // The control on the right
            id: controlSlot
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            width: childrenRect.width
            height: 28
            RowLayout {
                visible: row.control.kind === "slider"
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                LevelSlider {
                    implicitWidth: 170
                    value: root.level(row.control.key)
                    onSolid: row.chosen
                    onMoved: v => root.setLevel(row.control.key, v)
                }
                StyledText {
                    Layout.preferredWidth: 38
                    horizontalAlignment: Text.AlignRight
                    text: `${Math.round(root.level(row.control.key) * 100)} %`
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    color: row.ink
                }
            }
            SmallSwitch {
                visible: row.control.kind === "switch"
                anchors.verticalCenter: parent.verticalCenter
                on: root.isOn(row.control.key)
                onSolid: row.chosen
                onToggled: root.flip(row.control.key)
            }
            Rectangle { // Power mode: its choices, one lit
                visible: row.control.kind === "choice"
                anchors.verticalCenter: parent.verticalCenter
                width: choiceRow.implicitWidth + 6
                height: 28
                radius: 14
                color: row.chosen ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.88) : Appearance.ink(0.05)
                border { width: row.chosen ? 0 : 1; color: Appearance.ink(0.1) }
                Row {
                    id: choiceRow
                    x: 3; y: 3
                    Repeater {
                        model: root.powerProfiles
                        Rectangle {
                            required property var modelData
                            readonly property bool lit: PowerProfiles.profile === modelData
                            width: choiceText.implicitWidth + 20
                            height: 22
                            radius: 11
                            color: lit ? (row.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary) : "transparent"
                            StyledText {
                                id: choiceText
                                anchors.centerIn: parent
                                text: modelData === PowerProfile.PowerSaver ? Translation.tr("Saver")
                                    : modelData === PowerProfile.Performance ? Translation.tr("Fast") : Translation.tr("Balanced")
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: parent.lit ? Font.DemiBold : Font.Normal
                                color: parent.lit ? (row.chosen ? Appearance.colors.colPrimary : Appearance.colors.colOnPrimary) : row.ink
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: PowerProfiles.profile = parent.modelData
                            }
                        }
                    }
                }
            }
            StyledText { // Settings
                visible: row.control.kind === "open"
                anchors.verticalCenter: parent.verticalCenter
                text: Translation.tr("Open") + "  ›"
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: row.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
            }
        }
    }

    // A capsule slider (the control centre's): filled from the round end, a knob; on the solid row in its ink
    component LevelSlider: Item {
        id: slider
        property real value: 0
        property bool onSolid: false
        signal moved(real value)
        implicitHeight: 22
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: slider.onSolid ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.86) : Appearance.ink(0.08)
        }
        Rectangle {
            width: Math.max(height, parent.width * Math.min(1, slider.value))
            height: parent.height
            radius: height / 2
            color: slider.onSolid ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.55) : Appearance.colors.colPrimary
        }
        Rectangle {
            x: Math.max(2, Math.min(parent.width - width - 2, parent.width * Math.min(1, slider.value) - width - 2))
            y: 2
            width: 18; height: 18; radius: 9
            color: slider.onSolid ? "white" : Appearance.colors.colOnPrimary
        }
        MouseArea {
            anchors { fill: parent; topMargin: -8; bottomMargin: -8 }
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            function set(mouse) { slider.moved(Math.max(0, Math.min(1, mouse.x / width))); }
            onPressed: mouse => set(mouse)
            onPositionChanged: mouse => { if (pressed) set(mouse); }
        }
    }
    // W4a's lit switch
    component SmallSwitch: Rectangle {
        id: sw
        property bool on: false
        property bool onSolid: false
        signal toggled()
        implicitWidth: 40
        implicitHeight: 22
        radius: height / 2
        color: on ? (onSolid ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary)
            : (onSolid ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.82) : Appearance.ink(0.1))
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        Rectangle { // The glow, on
            visible: sw.on && !sw.onSolid
            z: -1
            anchors { fill: parent; margins: -3 }
            radius: height / 2
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
        }
        Rectangle {
            width: 16; height: 16; radius: 8
            anchors.verticalCenter: parent.verticalCenter
            x: sw.on ? parent.width - width - 3 : 3
            Behavior on x { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
            color: sw.on ? (sw.onSolid ? Appearance.colors.colPrimary : Appearance.colors.colOnPrimary)
                : (sw.onSolid ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext)
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.toggled()
        }
    }
}
