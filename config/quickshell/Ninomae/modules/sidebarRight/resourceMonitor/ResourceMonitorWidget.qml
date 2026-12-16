import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
// Your machine in a well (F3a): RAM, CPU and GPU flat on it, hairlines between, each its icon on a disc, the name and
// figure on one line over the last minute as a soft line (M1a, L1c). An asleep GPU folds to its moon disc after the
// CPU. Clicking one selects it (the bar's lit capsule) and grows the well to hold its panel (K2a4): the model over one
// joined card of the last two minutes and the facts with the temperature, and (CPU and RAM) the apps using the most of
// it, each with End. An asleep GPU's panel is one line saying so. Clicking it again (or the panel) closes it
Item {
    id: root
    property string selected: "" // "", "ram", "cpu" or "gpu"
    default property alias ends: endSlot.data // At the strip's end after a fine line (the sidebar's power)
    readonly property bool hasEnds: endSlot.children.length > 0
    readonly property bool open: selected !== ""
    implicitHeight: tileRow.implicitHeight + (open ? detail.implicitHeight : 0)
    clip: true
    Behavior on implicitHeight {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }

    // Keep ResourceUsage polling only while the sidebar is open
    readonly property bool _watching: GlobalStates.sidebarRightOpen
    on_WatchingChanged: {
        ResourceUsage.watchers += _watching ? 1 : -1;
        if (_watching) foldTimer.stop(); else foldTimer.restart();
    }
    Timer { // Fold the panel once the sidebar has closed (not while its drawer is still sliding away)
        id: foldTimer
        interval: 500
        onTriggered: root.selected = ""
    }
    Component.onCompleted: if (_watching) ResourceUsage.watchers++
    Component.onDestruction: if (_watching) ResourceUsage.watchers--

    function formatKB(kb) {
        return (kb / (1024 * 1024)).toFixed(1) + " GB";
    }
    function usedOfTotal(used, total) { // "3.1 / 16 GB"
        return used.toFixed(1) + " / " + (total >= 10 ? total.toFixed(0) : total.toFixed(1)) + " GB";
    }
    function percent(fraction) {
        return Math.round(fraction * 100) + "%";
    }
    function average(list) {
        return list.length ? list.reduce((a, b) => a + b, 0) / list.length : 0;
    }
    function peak(list) {
        return list.length ? Math.max(...list) : 0;
    }

    // ── Usage history, sampled while the sidebar is open (the service only polls then anyway) ──
    readonly property int historyLength: 40 // 40 × 3 s = 2 min at the default interval
    readonly property int sampleInterval: Config.options?.resources?.updateInterval ?? 3000
    property var ramHistory: []
    property var cpuHistory: []
    property var gpuHistory: []
    function pushSample(list, value) {
        const next = list.concat([Math.min(1, Math.max(0, value))]);
        return next.length > historyLength ? next.slice(next.length - historyLength) : next;
    }
    Timer {
        running: root._watching
        repeat: true // Not on start: CPU usage is a delta between polls, so right after opening it's stale
        interval: root.sampleInterval
        onTriggered: {
            root.ramHistory = root.pushSample(root.ramHistory, ResourceUsage.memoryUsedPercentage);
            root.cpuHistory = root.pushSample(root.cpuHistory, ResourceUsage.cpuUsage);
            if (ResourceUsage.gpuDetected) root.gpuHistory = root.pushSample(root.gpuHistory, ResourceUsage.gpuUsage);
        }
    }

    // ── The apps using the most CPU or RAM: scripts/top_apps.py, while the sidebar is open (a scan takes
    // ~5 ms), so the list is already there when a tile is clicked ──
    readonly property int topAppRows: 4
    property var topApps: ({ cpu: [], mem: [] })
    // Only apps really using some: with fewer big ones open, the last rows were whatever was left (a 1 MB helper,
    // a keyring at 0 %)
    readonly property var shownApps: shownKey === "ram" ? topApps.mem.filter(a => a.mem >= 50 * 1048576)
        : shownKey === "cpu" ? topApps.cpu.filter(a => a.cpu >= 0.005) : []
    Process {
        running: root._watching
        command: ["python3", "-I", Quickshell.shellPath("scripts/top_apps.py"), String(root.sampleInterval / 1000), String(root.topAppRows)]
        stdout: SplitParser {
            onRead: line => {
                try { root.topApps = JSON.parse(line); } catch (e) { return; }
                // Forget End presses for apps that have gone
                const listed = new Set([...root.topApps.cpu, ...root.topApps.mem].map(a => a.pid));
                const gone = Object.keys(root._ending).filter(pid => !listed.has(Number(pid)));
                if (gone.length === 0) return;
                const ending = Object.assign({}, root._ending);
                for (const pid of gone) delete ending[pid];
                root._ending = ending;
            }
        }
        onRunningChanged: if (!running) root.topApps = { cpu: [], mem: [] }
    }
    // End asks the app to quit (SIGTERM, as closing it would). Still running 3 s later, the button offers
    // Force quit (SIGKILL)
    property var _ending: ({}) // pid → when End was pressed
    function canForce(pid) {
        return root._ending[pid] !== undefined && Date.now() - root._ending[pid] >= 3000;
    }
    function endApp(pid) {
        const force = root.canForce(pid);
        Quickshell.execDetached(["kill", force ? "-KILL" : "-TERM", String(pid)]);
        if (!force) root._ending = Object.assign({}, root._ending, { [pid]: Date.now() });
    }
    function formatBytes(bytes) {
        return bytes >= 1e9 ? (bytes / 1073741824).toFixed(1) + " GB" : Math.round(bytes / 1048576) + " MB";
    }

    // Warning thresholds, shared by the tiles and the panel
    readonly property bool ramWarning: ResourceUsage.memoryUsedPercentage * 100 >= Config.options.bar.resources.memoryWarningThreshold
    readonly property bool cpuWarning: ResourceUsage.cpuUsage * 100 >= Config.options.bar.resources.cpuWarningThreshold
    readonly property bool gpuWarning: ResourceUsage.gpuUsage >= 0.9

    // What the panel shows, built for the shown component only (so the others' polls don't rebuild it)
    readonly property var shown: {
        switch (shownKey) {
        case "ram": return {
            subtitle: formatKB(ResourceUsage.memoryTotal) + " " + Translation.tr("installed"),
            temp: ResourceUsage.ramTemp, hot: 70,
            usage: ResourceUsage.memoryUsedPercentage,
            warning: ramWarning,
            stats: [
                { label: Translation.tr("Used"), icon: "donut_large", value: formatKB(ResourceUsage.memoryUsed) },
                { label: Translation.tr("Available"), icon: "check_circle", value: formatKB(ResourceUsage.memoryFree) },
                { label: Translation.tr("Swap"), icon: "swap_horiz", value: ResourceUsage.swapTotal > 0
                    ? usedOfTotal(ResourceUsage.swapUsed / 1048576, ResourceUsage.swapTotal / 1048576)
                    : Translation.tr("Off") }
            ]
        };
        case "gpu": return {
            subtitle: ResourceUsage.gpuName || (ResourceUsage.gpuType === "amd" ? "AMD" : ResourceUsage.gpuType === "nvidia" ? "NVIDIA" : "GPU"),
            temp: ResourceUsage.gpuTemp, hot: 85,
            usage: ResourceUsage.gpuUsage,
            warning: gpuWarning,
            asleep: ResourceUsage.gpuAsleep,
            stats: [
                { label: Translation.tr("VRAM"), icon: "memory_alt", value: ResourceUsage.gpuAsleep ? Translation.tr("Off")
                    : ResourceUsage.vramTotal > 0
                    ? usedOfTotal(ResourceUsage.vramUsed, ResourceUsage.vramTotal) : "—" },
                { label: Translation.tr("Average"), icon: "show_chart", value: percent(average(gpuHistory)) },
                { label: Translation.tr("Peak"), icon: "arrow_upward", value: percent(peak(gpuHistory)) }
            ]
        };
        default: return {
            subtitle: ResourceUsage.cpuName || "CPU",
            temp: ResourceUsage.cpuTemp, hot: 85,
            usage: ResourceUsage.cpuUsage,
            warning: cpuWarning,
            stats: [
                { label: Translation.tr("Average"), icon: "show_chart", value: percent(average(cpuHistory)) },
                { label: Translation.tr("Peak"), icon: "arrow_upward", value: percent(peak(cpuHistory)) },
                { label: Translation.tr("Load"), icon: "speed", value: ResourceUsage.cpuUsage > 0.8 ? Translation.tr("High")
                    : ResourceUsage.cpuUsage > 0.4 ? Translation.tr("Medium") : Translation.tr("Low") }
            ]
        };
        }
    }
    // Apart from the rest, so the graph only redraws when a sample lands
    readonly property var shownHistory: shownKey === "ram" ? ramHistory : shownKey === "gpu" ? gpuHistory : cpuHistory
    // Keeps showing the last selection while the panel folds away, instead of going blank mid-animation
    property string shownKey: selected || "cpu"
    // Switching tiles while open slides the old content out and the new in, from the clicked tile's side
    property int switchDirection: 1
    readonly property var tileOrder: ["ram", "cpu", "gpu"]
    onSelectedChanged: {
        if (selected === "") return;
        if (!detail.visible || shownKey === selected) { // Opening: the panel's own fade covers it
            switchAnim.stop();
            detailColumn.opacity = 1;
            slide.x = 0;
            shownKey = selected;
            return;
        }
        switchDirection = tileOrder.indexOf(selected) > tileOrder.indexOf(shownKey) ? 1 : -1;
        switchAnim.restart();
    }
    SequentialAnimation {
        id: switchAnim
        ParallelAnimation {
            NumberAnimation { target: detailColumn; property: "opacity"; to: 0; duration: 90; easing.type: Easing.InCubic }
            NumberAnimation { target: slide; property: "x"; to: -18 * root.switchDirection; duration: 90; easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                root.shownKey = root.selected;
                slide.x = 18 * root.switchDirection;
            }
        }
        ParallelAnimation {
            NumberAnimation { target: detailColumn; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: slide; property: "x"; to: 0; duration: 260; easing.type: Easing.OutCubic }
        }
    }

    // ── One well: the rings, and the open one's panel under them (the well grows to hold it) ──
    GlassWell {
        anchors.fill: parent
    }
    Item {
        id: tileRow
        anchors { left: parent.left; right: parent.right; top: parent.top }
        implicitHeight: 58
        RowLayout {
            anchors { fill: parent; margins: 6 }
            spacing: 8 // A hairline in the middle of each gap (RingTile)
            RingTile {
                id: ramTile
                key: "ram"; label: "RAM"; icon: "memory"
                usage: ResourceUsage.memoryUsedPercentage; warning: root.ramWarning
                history: root.ramHistory
                detail: root.usedOfTotal(ResourceUsage.memoryUsed / 1048576, ResourceUsage.memoryTotal / 1048576)
            }
            RingTile {
                id: cpuTile
                before: ramTile
                key: "cpu"; label: "CPU"; icon: "developer_board"
                usage: ResourceUsage.cpuUsage; warning: root.cpuWarning
                history: root.cpuHistory
                detail: root.temperature(ResourceUsage.cpuTemp)
            }
            RingTile {
                before: cpuTile
                key: "gpu"; label: "GPU"; icon: "stadia_controller"
                usage: ResourceUsage.gpuUsage; warning: root.gpuWarning
                history: root.gpuHistory
                asleep: ResourceUsage.gpuAsleep
                detail: asleep ? Translation.tr("Asleep") : root.temperature(ResourceUsage.gpuTemp)
                visible: ResourceUsage.gpuDetected
            }
            Rectangle { // Before what's at the end: as the hairlines between the tiles
                visible: root.hasEnds
                implicitWidth: 1
                implicitHeight: 26
                color: Appearance.ink(0.09)
            }
            RowLayout {
                id: endSlot
                visible: root.hasEnds
                Layout.rightMargin: 8 // Its disc as far in from the round end as the first tile's from the other
                spacing: 6
            }
        }
    }
    function temperature(c) { return c > 0 ? Math.round(c) + " °C" : ""; }

    // ── The selected one's panel, in the same well under the rings: the graph in a box tinted its colour, the figure
    //    big on it with the model under; average, peak, load and the temperature in one strip; the apps using the most ──
    Item {
        id: detail
        anchors { left: tileRow.left; right: tileRow.right; top: tileRow.bottom }
        implicitHeight: detailColumn.implicitHeight + 18
        clip: true // The switch slide stays inside
        opacity: root.open ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        readonly property color accent: root.shown.warning ? Appearance.colors.colError : Appearance.colors.colPrimary
        MouseArea { // Clicking the panel folds it away too
            anchors.fill: parent
            onClicked: root.selected = ""
        }
        ColumnLayout {
            id: detailColumn
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 4; leftMargin: 6; rightMargin: 6 }
            transform: Translate { id: slide }
            spacing: 10

            // Asleep, the GPU says so in one line (no graph, no zeros)
            Rectangle {
                visible: !!root.shown.asleep
                Layout.fillWidth: true
                implicitHeight: 48
                radius: height / 2
                color: Appearance.ink(0.04)
                border { width: 1; color: Appearance.ink(0.1) }
                RowLayout {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 14 }
                    spacing: 10
                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: 16
                        color: Appearance.ink(0.06)
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "bedtime"
                            iconSize: 16
                            fill: 1
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: -1
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: Translation.tr("%1 · asleep").arg(root.shown.subtitle)
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer3
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: Translation.tr("Saving battery. Wakes when a game or app needs it.")
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                }
            }

            // Awake (K2a4): the model and "last 2 min" as section names, as "Using the most", over one joined card: the
            // last two minutes as a soft line with the average dashed, a hairline, then the facts with small icons
            // (the temperature lit: the one thing the strip doesn't show)
            ColumnLayout {
                visible: !root.shown.asleep
                Layout.fillWidth: true
                spacing: 6
                RowLayout {
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    spacing: 8
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.shown.subtitle
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colSubtextGlass
                    }
                    StyledText {
                        text: Translation.tr("last 2 min")
                        font.pixelSize: Appearance.font.pixelSize.smallest - 1
                        color: Appearance.colors.colSubtext
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 56 + 1 + 42
                    radius: 22
                    color: Appearance.ink(0.04)
                    border { width: 1; color: Appearance.ink(0.1) }
                    SoftLine {
                        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14; rightMargin: 14; topMargin: 10 }
                        height: 38
                        // Two minutes (40 samples at 3 s), ending on the figure now, so it's never empty
                        samples: root.shownHistory.slice(-39).concat([Math.min(1, Math.max(0, root.shown.usage))])
                        colour: detail.accent
                        // CPU and GPU from 0, so a spike reads as one. RAM barely moves: from 0 it was a solid band, so it
                        // gets the tiles' 30-point window and its changes show
                        fromFloor: root.shownKey !== "ram"
                        showAverage: true
                        averageColour: ColorUtils.transparentize(Appearance.colors.colSubtextGlass, 0.55)
                    }
                    Rectangle { // Between the graph and the facts
                        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 56 }
                        height: 1
                        color: Appearance.ink(0.08)
                    }
                    RowLayout {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 42
                        spacing: 0
                        Repeater {
                            model: 3
                            StatCell {
                                required property int index
                                readonly property var stat: root.shown.stats[index] ?? { label: "", value: "", icon: "" }
                                first: index === 0
                                value: stat.value
                                label: stat.label
                                icon: stat.icon ?? ""
                            }
                        }
                        StatCell {
                            readonly property bool hot: root.shown.temp >= root.shown.hot
                            visible: root.shown.temp > 0
                            value: Math.round(root.shown.temp) + " °C"
                            label: Translation.tr("Temp")
                            icon: "thermostat"
                            valueColor: hot ? Appearance.colors.colError : Appearance.colors.colPrimary
                        }
                    }
                }
            }

            // The apps using the most of it (CPU and RAM), heaviest first: each a glass capsule
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.shownApps.length > 0
                spacing: 6
                StyledText {
                    Layout.leftMargin: 8
                    Layout.bottomMargin: 2
                    text: Translation.tr("Using the most")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colSubtextGlass
                }
                // A fixed count of rows, not the list itself: a new list every few seconds would rebuild them
                // (a hovered button flickering, a click landing mid-rebuild lost); this way only their text changes
                Repeater {
                    model: root.topAppRows
                    Rectangle {
                        id: appRow
                        required property int index
                        readonly property var modelData: root.shownApps[index] ?? { name: "", appId: "", pid: 0, cpu: 0, mem: 0 }
                        readonly property string key: modelData.appId || modelData.name
                        // Re-read with each update (every few seconds), so Force quit turns up on its own
                        readonly property bool forceable: { root.topApps; return root.canForce(modelData.pid); }
                        visible: index < root.shownApps.length
                        Layout.fillWidth: true
                        implicitHeight: 44
                        radius: height / 2
                        color: Appearance.ink(rowHover.hovered ? 0.07 : 0.04)
                        border { width: 1; color: Appearance.ink(0.1) }
                        HoverHandler { id: rowHover }
                        Rectangle { // Its icon on a round piece
                            id: appIcon
                            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                            width: 32; height: 32; radius: 16
                            color: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.92)
                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: 18
                                source: Quickshell.iconPath(AppSearch.guessIcon(appRow.key), "application-x-executable")
                            }
                        }
                        StyledText {
                            anchors { left: appIcon.right; leftMargin: 10; right: appUse.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: DesktopEntries.heuristicLookup(appRow.key)?.name ?? appRow.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer3
                        }
                        StyledText {
                            id: appUse
                            anchors { right: endButton.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            text: root.shownKey === "ram" ? root.formatBytes(appRow.modelData.mem)
                                : appRow.modelData.cpu < 0.01 ? "<1%" : root.percent(appRow.modelData.cpu)
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.family: Appearance.font.family.numbers
                            color: Appearance.colors.colSubtextGlass
                        }
                        // End: a quiet glass piece, red-tinted while its row is pointed at (solid red for Force quit)
                        DialogButton {
                            id: endButton
                            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            implicitHeight: 30
                            padding: 12
                            buttonRadius: 15
                            buttonText: appRow.forceable ? Translation.tr("Force quit") : Translation.tr("End")
                            colBackground: appRow.forceable ? Appearance.colors.colErrorContainer
                                : rowHover.hovered ? ColorUtils.transparentize(Appearance.colors.colError, 0.82)
                                : ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.92)
                            colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colError, 0.72)
                            colRipple: ColorUtils.transparentize(Appearance.colors.colError, 0.6)
                            colText: appRow.forceable ? Appearance.colors.colOnErrorContainer
                                : rowHover.hovered ? Appearance.colors.colError : Appearance.colors.colOnLayer3
                            onClicked: root.endApp(appRow.modelData.pid)
                        }
                    }
                }
            }
        }
    }

    // A fact in the panel's strip: the figure over its name, a hairline before it unless it's the first
    component StatCell: Item {
        id: cell
        property string value
        property string label
        property bool first: false
        property color valueColor: Appearance.colors.colOnLayer3
        property string icon: "" // A small one before the figure (K2a4)
        Layout.fillWidth: true
        Layout.preferredWidth: 1 // Equal widths whatever the text length
        Layout.fillHeight: true
        Rectangle {
            visible: !cell.first
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            width: 1
            height: parent.height - 18
            color: Appearance.ink(0.1)
        }
        Column {
            anchors.centerIn: parent
            spacing: -1
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 3
                MaterialSymbol {
                    visible: cell.icon !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: cell.icon
                    iconSize: 12
                    color: Appearance.colors.colSubtextGlass
                }
                StyledText {
                    text: cell.value
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    font.family: Appearance.font.family.numbers
                    font.variableAxes: ({}) // Not Roboto Flex's tuning
                    color: cell.valueColor
                }
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: cell.label
                font.pixelSize: Appearance.font.pixelSize.smallest - 1
                color: Appearance.colors.colSubtextGlass
            }
        }
    }

    // A component flat on the well (F3a): its icon on a round disc (red at a warning), the name and the figure beside it
    // over its level, a hairline before it. A button: a soft card when pointed at, lit while its panel is open
    component RingTile: Item {
        id: tile
        required property string key
        required property string label
        required property string icon
        required property real usage
        required property bool warning
        property string detail: "" // Used of total, the temperature: in the tooltip (the panel shows them too)
        property bool asleep: false // Powered-down GPU: no reading. Folds to its moon disc (Asleep on hover)
        property var history: [] // Its samples (0–1), the oldest first
        // The line: the last minute (20 samples at 3 s), ending on the figure shown now
        readonly property var series: history.slice(-19).concat([Math.min(1, Math.max(0, usage))])
        property Item before: null // The tile before it: the hairline between them, unless either is lit or pointed at
        readonly property bool selected: root.selected === key
        readonly property bool raised: selected || tileMouse.containsMouse
        readonly property color accent: warning ? Appearance.colors.colError : Appearance.colors.colPrimary
        Layout.fillWidth: !asleep
        Layout.preferredWidth: asleep ? height : 1 // Asleep: a circle round its disc, RAM and CPU take the room
        Layout.fillHeight: true
        LitCapsule { // Selected: lit
            anchors.fill: parent
            colour: tile.accent
            opacity: tile.selected ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
        Rectangle { // Flat on the well: a soft card when pointed at
            anchors.fill: parent
            radius: height / 2
            color: tileMouse.containsMouse && !tile.selected ? Appearance.ink(0.06) : "transparent"
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        }
        Rectangle { // The hairline before it, in the middle of the gap
            visible: tile.before !== null && !tile.asleep && !tile.raised && !tile.before.raised // Asleep: trails the CPU
            x: -4.5
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 26
            color: Appearance.ink(0.09)
        }
        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.selected = tile.selected ? "" : tile.key
        }
        StyledToolTip {
            extraVisibleCondition: tile.detail !== "" && tileMouse.containsMouse
            text: tile.detail
        }
        RowLayout { // The disc concentric with the round end, the name and figure over the level beside it
            anchors { fill: parent; leftMargin: (parent.height - 30) / 2; rightMargin: tile.asleep ? (parent.height - 30) / 2 : 12 }
            opacity: tile.asleep && !tile.selected ? 0.6 : 1 // Asleep: a shade quieter, not missing
            spacing: 8
            Rectangle { // Its icon on a round disc, as the toggles': solid accent while its panel is open
                implicitWidth: 30
                implicitHeight: 30
                radius: 15
                color: tile.asleep ? Appearance.ink(0.06) : tile.selected ? tile.accent : ColorUtils.transparentize(tile.accent, 0.84)
                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: tile.asleep ? "bedtime" : tile.icon
                    iconSize: 16
                    fill: 1
                    color: tile.asleep ? Appearance.colors.colSubtextGlass : tile.selected ? Appearance.colors.colOnPrimary : tile.accent
                }
            }
            ColumnLayout {
                visible: !tile.asleep
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                Layout.bottomMargin: 2 // The line clear of the edge, as far from it as the disc
                spacing: 3
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    StyledText {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignBaseline // The name and the figure on one line, not centred on each other
                        text: tile.label
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                    StyledText {
                        visible: !tile.asleep
                        Layout.alignment: Qt.AlignBaseline
                        text: root.percent(tile.usage)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
                        font.family: Appearance.font.family.numbers
                        font.variableAxes: ({}) // Not Roboto Flex's tuning
                        color: tile.warning || tile.selected ? tile.accent : Appearance.colors.colOnLayer3
                    }
                }
                SoftLine { // The last minute (M1a, L1a): steady stays flat, red at a warning
                    Layout.fillWidth: true
                    implicitHeight: 15
                    samples: tile.series
                    colour: tile.accent
                }
            }
        }
    }
}
