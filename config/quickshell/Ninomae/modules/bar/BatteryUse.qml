import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
// What's using power, in the battery drawer, plain rows with only what's worth knowing now: the laptop's screen while it could run slower
// (or is, with the way back), an NVIDIA card that's awake, and on battery the busiest app. Made only while the drawer's open
Item {
    id: root
    property color accent: Appearance.colors.colPrimary

    // ── The laptop's own screen: its fastest rate, and the slowest from 60 Hz up ──
    readonly property var screenNow: HyprlandData.monitors.find(m => /^(eDP|LVDS|DSI)/.test(m.name) && !m.disabled) ?? null
    readonly property string screenSize: screenNow ? `${screenNow.width}x${screenNow.height}` : ""
    readonly property var rates: (screenNow?.availableModes ?? []).map(m => m.match(/^(\d+x\d+)@([\d.]+)Hz$/))
        .filter(m => m && m[1] === screenSize && parseFloat(m[2]) > 59).map(m => m[2]).sort((a, b) => parseFloat(a) - parseFloat(b))
    readonly property real rate: screenNow?.refreshRate ?? 0
    readonly property bool canSlow: rates.length > 1 && rate > parseFloat(rates[0]) + 1
    readonly property bool canSpeed: rates.length > 1 && !canSlow && rate < parseFloat(rates[rates.length - 1]) - 1
    readonly property string otherRate: canSlow ? rates[0] : canSpeed ? rates[rates.length - 1] : ""
    function switchRate() {
        if (otherRate === "") return;
        DeviceSettings.saveMonitor(screenNow.description, { mode: `${screenSize}@${otherRate}` });
        rateRefresh.restart();
    }
    Timer { id: rateRefresh; interval: 700; onTriggered: HyprlandData.updateAll() } // Once the new rate is on

    // ── The NVIDIA card of a laptop with two: its power state from sysfs, as asking nvidia-smi would wake it ──
    property bool cardAwake: false
    FileView {
        id: cardState
        blockAllReads: true
        path: ResourceUsage.nvidiaHybrid ? `${ResourceUsage.nvidiaDevicePath}/power/runtime_status` : ""
        onLoadFailed: () => {}
    }
    Timer {
        interval: 3000
        running: ResourceUsage.nvidiaHybrid
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            cardState.reload();
            root.cardAwake = cardState.text().trim() === "active";
        }
    }

    // ── The busiest app, by its share of the whole processor ──
    property var busiest: null
    Process {
        running: !Battery.isPluggedIn
        command: ["python3", "-I", Quickshell.shellPath("scripts/top_apps.py"), "3", "1"]
        stdout: SplitParser {
            onRead: line => {
                try { root.busiest = JSON.parse(line).cpu[0] ?? null; } catch (e) { root.busiest = null; }
            }
        }
    }
    readonly property bool busy: (busiest?.cpu ?? 0) >= 0.02
    Component.onCompleted: HyprlandData.updateAll() // The rate may have been changed elsewhere

    readonly property var rows: {
        const out = [];
        if (otherRate !== "" && (canSpeed || !Battery.isPluggedIn))
            out.push({ symbol: "desktop_windows", name: Translation.tr("Screen at %1 Hz").arg(Math.round(rate)), value: "",
                action: Translation.tr("Use %1 Hz").arg(Math.round(parseFloat(otherRate))) });
        if (cardAwake)
            out.push({ symbol: "memory", name: Translation.tr("NVIDIA graphics"),
                value: GameClips.game !== "" ? Translation.tr("Awake for %1").arg(GameClips.game) : Translation.tr("Awake"), action: "" });
        if (!Battery.isPluggedIn)
            out.push({ symbol: "apps", name: busy ? Translation.tr("%1 is the busiest app").arg(AppSearch.appName([busiest.appId, busiest.name]))
                : busiest ? Translation.tr("No app is busy") : Translation.tr("Busiest app"),
                value: busy ? Translation.tr("%1% CPU").arg(Math.round(busiest.cpu * 100)) : "", action: "" });
        return out;
    }
    visible: rows.length > 0
    height: rows.length * 36
    Repeater {
        model: root.rows.length // By number: a new figure doesn't make the rows again
        Item {
            id: row
            required property int index
            readonly property var entry: root.rows[index] ?? ({ symbol: "", name: "", value: "", action: "" })
            y: index * 36
            width: root.width
            height: 36
            Rectangle {
                visible: row.index > 0
                x: 38 // From the names on
                width: parent.width - 46
                height: 1
                color: Appearance.ink(0.07)
            }
            Rectangle {
                id: disc
                x: 5
                anchors.verticalCenter: parent.verticalCenter
                width: 26
                height: 26
                radius: 13
                color: Appearance.ink(0.07)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: row.entry.symbol
                    iconSize: 16
                    fill: 1
                    color: root.accent
                }
            }
            StyledText {
                anchors { left: disc.right; leftMargin: 8; right: row.entry.action !== "" ? button.left : value.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: row.entry.name
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                id: value
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                width: Math.min(implicitWidth, 150)
                text: row.entry.value
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
            ClockChip {
                id: button
                visible: row.entry.action !== ""
                anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                symbol: root.canSlow ? "eco" : "speed"
                label: row.entry.action
                onClicked: root.switchRate()
            }
        }
    }
}
