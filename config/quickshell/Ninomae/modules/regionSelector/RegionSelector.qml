pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * The screenshot tool (Super+Shift+A, Super+Shift+S searches): a frozen frame on every screen to pick on
 * (SelectionWindow), a rail out of the left edge to choose what to make (Screenshot, Record, Colour) and how to pick it.
 * What to make, how, and the mic are kept here, so a change on one screen shows on all of them. The timer closes it,
 * counts down in a pill, then opens it again on a fresh frame. Recording runs in RegionRecorder; Super+Shift+A while
 * it runs stops it.
 * The last area used on each screen and the last colours picked are kept here too (until the shell restarts).
 * editFile marks up a saved picture (the screenshot notification's Edit), on the focused screen.
 * IPC: `qs -c Ninomae ipc call region screenshot|record|colour|edit|search|ocr|close|stop`, `… editFile <path>`
 */
Scope {
    id: root
    property var quick: null  // Opened to do one thing on letting go (RegionSelection.SnipAction), else null
    property var kind: RegionSelection.Kind.Shot
    property var selectionMode: RegionSelection.SelectionMode.RectCorners
    property bool withMic: false
    property string editPath: "" // A saved picture being marked up
    property string editScreen: ""
    property var lastAreas: ({}) // Screen name → the box last used there
    property var recentColours: [] // Newest first, at most 5

    function editFile(path) {
        dismiss();
        root.editScreen = Hyprland.focusedMonitor?.name ?? "";
        root.editPath = path;
        open(RegionSelection.Kind.Shot);
    }
    function open(kind, quick, mode) {
        root.kind = kind ?? RegionSelection.Kind.Shot;
        root.quick = quick ?? null;
        root.selectionMode = mode ?? RegionSelection.SelectionMode.RectCorners;
        GlobalStates.regionSelectorOpen = true;
    }
    function dismiss() {
        GlobalStates.regionSelectorOpen = false;
        root.editPath = "";
    }
    function screenshot() {
        if (recorder.recording) recorder.stop();
        else open(RegionSelection.Kind.Shot);
    }
    function search() {
        open(RegionSelection.Kind.Shot, RegionSelection.SnipAction.Search, Config.options.search.imageSearch.useCircleSelection
            ? RegionSelection.SelectionMode.Circle : RegionSelection.SelectionMode.RectCorners);
    }

    // The timer: closed, a pill counting down, then open again with what was picked, on a fresh frame
    property int countdown: 0
    function startTimer(seconds) {
        dismiss();
        countdown = seconds;
        tick.restart();
    }
    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown--;
            if (root.countdown > 0) return;
            stop();
            reopen.restart(); // The pill gone from the screen before it's grabbed
        }
    }
    Timer {
        id: reopen
        interval: 250
        onTriggered: GlobalStates.regionSelectorOpen = true
    }
    Loader {
        active: root.countdown > 0
        sourceComponent: PanelWindow {
            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
            color: "transparent"
            WlrLayershell.namespace: "quickshell:regionCountdown"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            anchors.top: true
            margins.top: 60
            implicitWidth: 120
            implicitHeight: 120
            mask: Region {}
            Rectangle {
                anchors.fill: parent
                radius: 60
                color: Appearance.colors.colGlassUnblurred
                border { width: 1; color: Appearance.colors.colGlassFieldRim }
                StyledText {
                    anchors.centerIn: parent
                    text: root.countdown
                    font.family: Appearance.font.family.numbers
                    font.pixelSize: 54
                    font.weight: Font.Bold
                    color: Appearance.colors.colPrimary
                }
            }
        }
    }

    RegionRecorder { id: recorder }

    // Layers and monitors aren't kept live (services/HyprlandData.qml): fetch them for this selection
    Connections {
        target: GlobalStates
        function onRegionSelectorOpenChanged() {
            if (GlobalStates.regionSelectorOpen) HyprlandData.updateAll();
        }
    }
    Variants {
        model: Quickshell.screens
        delegate: Loader {
            id: regionSelectorLoader
            required property var modelData
            // Marking up a saved picture: only on the focused screen
            active: GlobalStates.regionSelectorOpen && (root.editPath === "" || modelData.name === root.editScreen)
            sourceComponent: SelectionWindow {
                screen: regionSelectorLoader.modelData
                quick: root.quick
                kind: root.kind
                selectionMode: root.selectionMode
                withMic: root.withMic
                picturePath: root.editPath
                lastArea: root.lastAreas[regionSelectorLoader.modelData.name] ?? null
                recentColours: root.recentColours
                onAreaUsed: area => root.lastAreas = Object.assign({}, root.lastAreas, { [regionSelectorLoader.modelData.name]: area })
                onColourCopied: hex => root.recentColours = [hex].concat(root.recentColours.filter(c => c !== hex)).slice(0, 5)
                onKindRequested: k => {
                    root.kind = k;
                    if (k === RegionSelection.Kind.Record && root.selectionMode === RegionSelection.SelectionMode.Circle)
                        root.selectionMode = RegionSelection.SelectionMode.RectCorners;
                }
                onSelectionModeRequested: m => root.selectionMode = m
                onTimerRequested: s => root.startTimer(s)
                onMicToggled: root.withMic = !root.withMic
                onRecordRequested: (screen, box) => recorder.start(screen, box, root.withMic)
                onDismiss: root.dismiss()
            }
        }
    }

    IpcHandler {
        target: "region"
        function screenshot(): void { root.screenshot(); }
        function record(): void { root.open(RegionSelection.Kind.Record); }
        function colour(): void { root.open(RegionSelection.Kind.Colour); }
        function edit(): void { root.open(RegionSelection.Kind.Shot, RegionSelection.SnipAction.Edit); }
        function search(): void { root.search(); }
        function ocr(): void { root.open(RegionSelection.Kind.Shot, RegionSelection.SnipAction.CharRecognition); }
        function close(): void { root.dismiss(); }
        function stop(): void { recorder.stop(); }
        function editFile(path: string): void { root.editFile(path); }
    }
    GlobalShortcut {
        name: "regionScreenshot"
        description: "Takes a screenshot of the selected region (stops a recording)"
        onPressed: root.screenshot()
    }
    GlobalShortcut {
        name: "regionSearch"
        description: "Searches the selected region"
        onPressed: root.search()
    }
    GlobalShortcut {
        name: "regionOcr"
        description: "Recognizes text in the selected region"
        onPressed: root.open(RegionSelection.Kind.Shot, RegionSelection.SnipAction.CharRecognition)
    }
}
