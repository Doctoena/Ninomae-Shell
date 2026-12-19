pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * The screenshot tool (Super+Shift+A, Super+Shift+S searches): a frozen frame on every screen to pick on
 * (SelectionWindow), a dock at its foot to choose how to pick it (Area, Window, Screen). How is kept here, so a
 * change on one screen shows on all of them. The timer closes it, counts down in a disc, then opens it again on a
 * fresh frame. The last area used on each screen is kept here too (until the shell restarts).
 * editFile marks up a saved picture (the screenshot notification's Edit), on the focused screen.
 * IPC: `qs -c Ninomae ipc call region screenshot|edit|search|ocr|close`, `… editFile <path>`
 */
Scope {
    id: root
    property var quick: null  // Opened to do one thing on letting go (RegionSelection.SnipAction), else null
    property var selectionMode: RegionSelection.SelectionMode.RectCorners
    property string editPath: "" // A saved picture being marked up
    property string editScreen: ""
    property var lastAreas: ({}) // Screen name → the box last used there

    function editFile(path) {
        dismiss();
        root.editScreen = Hyprland.focusedMonitor?.name ?? "";
        root.editPath = path;
        open();
    }
    function open(quick, mode) {
        root.quick = quick ?? null;
        root.selectionMode = mode ?? RegionSelection.SelectionMode.RectCorners;
        GlobalStates.regionSelectorOpen = true;
    }
    function dismiss() {
        GlobalStates.regionSelectorOpen = false;
        root.editPath = "";
    }
    function search() {
        open(RegionSelection.SnipAction.Search, Config.options.search.imageSearch.useCircleSelection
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
                color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.04)
                border { width: 1; color: Appearance.ink(0.1) }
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
                selectionMode: root.selectionMode
                picturePath: root.editPath
                lastArea: root.lastAreas[regionSelectorLoader.modelData.name] ?? null
                onAreaUsed: area => root.lastAreas = Object.assign({}, root.lastAreas, { [regionSelectorLoader.modelData.name]: area })
                onSelectionModeRequested: m => root.selectionMode = m
                onTimerRequested: s => root.startTimer(s)
                onDismiss: root.dismiss()
            }
        }
    }

    IpcHandler {
        target: "region"
        function screenshot(): void { root.open(); }
        function edit(): void { root.open(RegionSelection.SnipAction.Edit); }
        function search(): void { root.search(); }
        function ocr(): void { root.open(RegionSelection.SnipAction.CharRecognition); }
        function close(): void { root.dismiss(); }
        function editFile(path: string): void { root.editFile(path); }
    }
    GlobalShortcut {
        name: "regionScreenshot"
        description: "Takes a screenshot of the selected region"
        onPressed: root.open()
    }
    GlobalShortcut {
        name: "regionSearch"
        description: "Searches the selected region"
        onPressed: root.search()
    }
    GlobalShortcut {
        name: "regionOcr"
        description: "Recognizes text in the selected region"
        onPressed: root.open(RegionSelection.SnipAction.CharRecognition)
    }
}
