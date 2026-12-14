pragma ComponentBehavior: Bound
import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * One screen's region selector: its frozen frame (grim), with what's shown over it in SelectorView. What's
 * picked goes to snip.sh (copy, save as, text, search; a marked-up picture), up to RegionSelector (record, colour),
 * or up as a change of what to make or how (actionRequested, kindRequested, shapeRequested), kept there for every
 * screen, with the area used and the colour copied. Given a saved picture (picturePath), it marks that up instead.
 */
PanelWindow {
    id: root
    visible: false
    color: "transparent"
    WlrLayershell.namespace: "quickshell:regionSelector"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }
    property var quick: null
    property var kind: RegionSelection.Kind.Shot
    property var selectionMode: RegionSelection.SelectionMode.RectCorners
    property bool withMic: false
    property string picturePath: "" // A saved picture to mark up (the notification's Edit)
    property var lastArea: null
    property var recentColours: []
    signal areaUsed(rect area)
    signal colourCopied(string hex)
    signal kindRequested(var kind)
    signal selectionModeRequested(var mode)
    signal timerRequested(int seconds)
    signal micToggled()
    signal recordRequested(var screen, rect box)
    signal dismiss()
    property string screenshotDir: Directories.screenshotTemp
    property string imageSearchEngineBaseUrl: Config.options.search.imageSearch.imageSearchEngineBaseUrl
    // Floating windows first: they're on top, so a click picks them over a tiled one under them
    readonly property var windows: [...HyprlandData.windowList].sort((a, b) => (b.floating ? 1 : 0) - (a.floating ? 1 : 0))
    readonly property var layers: HyprlandData.layers
    readonly property real falsePositivePreventionRatio: 0.5
    readonly property HyprlandMonitor hyprlandMonitor: Hyprland.monitorFor(screen)
    readonly property real monitorScale: hyprlandMonitor.scale
    readonly property real monitorOffsetX: hyprlandMonitor.x
    readonly property real monitorOffsetY: hyprlandMonitor.y
    property int activeWorkspaceId: hyprlandMonitor.activeWorkspace?.id ?? 0
    readonly property string screenshotPath: `${root.screenshotDir}/image-${screen.name}`
    readonly property string markupPath: `${root.screenshotDir}/markup-${screen.name}.png`
    property var imageRegions: []
    readonly property list<var> windowRegions: RegionFunctions.filterWindowRegionsByLayers(
        root.windows.filter(w => w.workspace.id === root.activeWorkspaceId),
        root.layerRegions
    ).map(window => {
        return {
            at: [window.at[0] - root.monitorOffsetX, window.at[1] - root.monitorOffsetY],
            size: [window.size[0], window.size[1]],
            class: window.class,
            name: DesktopEntries.heuristicLookup(window.class)?.name ?? window.class,
        }
    })
    // Top-level layers of this monitor (popups, the sidebar…), except the bar and dock
    readonly property list<var> layerRegions: (root.layers[root.hyprlandMonitor.name]?.levels["2"] ?? [])
        .filter(layer => !(layer.namespace.includes(":bar") || layer.namespace.includes(":dock")))
        .map(layer => ({
            at: [layer.x - root.monitorOffsetX, layer.y - root.monitorOffsetY],
            size: [layer.w, layer.h],
            namespace: layer.namespace,
        }))

    // The frame for snip.sh to crop, uncompressed: it's a scratch file in the runtime dir, and grim writes it
    // ~8x faster that way, which is how long the selector takes to show
    property bool frameReady: false
    // The frame's address, new each time: the path is reused, and a cached copy of the last one mustn't show
    property string frameUrl: ""
    property string pictureUrl: ""
    Process {
        running: true
        command: ["sh", "-c", 'mkdir -p -- "$1" && grim -l 0 -o "$2" -- "$3"', "grab", root.screenshotDir, root.screen.name, root.screenshotPath]
        onExited: (exitCode, exitStatus) => {
            if (Config.options.regionSelector.targetRegions.content && root.picturePath === "") imageDetectionProcess.running = true;
            root.frameUrl = `file://${root.screenshotPath}?${Date.now()}`;
            if (root.picturePath !== "") root.pictureUrl = `file://${root.picturePath}?${Date.now()}`;
            root.frameReady = true;
            root.visible = true;
        }
    }
    // Pictures and panels in the frame (scripts/images/find_regions.py). It works in the frame's pixels: the
    // screen's, times its scale
    Process {
        id: imageDetectionProcess
        command: [`${Directories.scriptPath}/images/find-regions-venv.sh`, "--hyprctl",
            "--image", root.screenshotPath,
            "--max-width", `${Math.round(root.screen.width * root.monitorScale * root.falsePositivePreventionRatio)}`,
            "--max-height", `${Math.round(root.screen.height * root.monitorScale * root.falsePositivePreventionRatio)}`]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = root.monitorScale;
                    const found = JSON.parse(text).map(r => ({ at: [r.at[0] / s, r.at[1] / s], size: [r.size[0] / s, r.size[1] / s] }));
                    // Only pictures inside a window or popup: on the bare wallpaper it finds shapes in the art
                    root.imageRegions = RegionFunctions.filterImageRegions(found, root.windowRegions, root.layerRegions);
                } catch (e) {
                    console.warn("[Region Selector] Content detection gave no usable output");
                }
            }
        }
    }
    // The frozen frame of this screen. snip.sh removes it after using it; otherwise (Esc, or this is
    // another monitor than the one snipped) it's removed when the selector closes
    property bool frameHandedOff: false
    Component.onDestruction: {
        if (!root.frameHandedOff) Quickshell.execDetached(["rm", "-f", root.screenshotPath, root.markupPath]);
    }
    // The box in the frame's pixels, kept on the screen
    function geometry(x, y, w, h) {
        const cx = Math.max(0, Math.min(x, root.screen.width - w)), cy = Math.max(0, Math.min(y, root.screen.height - h));
        const cw = Math.min(w, root.screen.width - cx), ch = Math.min(h, root.screen.height - cy);
        const s = root.monitorScale;
        return `${Math.round(cw * s)}x${Math.round(ch * s)}+${Math.round(cx * s)}+${Math.round(cy * s)}`;
    }
    readonly property string keepDir: Config.options.regionSelector.save ? Config.options.regionSelector.saveDir : ""
    function snip(mode, ...args) {
        root.frameHandedOff = true;
        Quickshell.execDetached([`${Directories.scriptPath}/screenshot/snip.sh`, mode, ...args]);
        root.dismiss();
    }
    function act(what, x, y, w, h) {
        if (w <= 0 || h <= 0) return;
        root.areaUsed(Qt.rect(x, y, w, h));
        const g = geometry(x, y, w, h);
        switch (what) {
            case "copy": snip("copy", root.screenshotPath, g, root.keepDir); break;
            case "save": snip("save", root.screenshotPath, g, Config.options.regionSelector.saveDir); break;
            case "saveas": snip("saveas", root.screenshotPath, g, Config.options.regionSelector.saveDir); break;
            case "text": snip("ocr", root.screenshotPath, g); break;
            case "search": snip("search", root.screenshotPath, g, root.imageSearchEngineBaseUrl); break;
            case "record": // The live screen from here on: the frame goes with the selector
                root.recordRequested(root.screen, Qt.rect(Math.max(0, x), Math.max(0, y), Math.min(w, root.screen.width - x), Math.min(h, root.screen.height - y)));
                root.dismiss();
                break;
        }
    }

    Item {
        anchors.fill: parent
        // The frame grim took, shown as it is: what you see is what's cropped. One copy of it, which the loupe,
        // markup and colour picking share
        Image {
            anchors.fill: parent
            source: root.frameUrl
            smooth: true
        }
        SelectorView {
            id: view
            anchors.fill: parent
            focus: root.visible
            source: root.frameUrl
            picture: root.pictureUrl
            pictureName: root.picturePath.split("/").pop()
            lastArea: root.lastArea
            recentColours: root.recentColours
            exportPath: root.markupPath
            pixelRatio: root.monitorScale
            kind: root.kind
            shape: root.selectionMode
            quick: root.quick
            withMic: root.withMic
            windowRegions: root.windowRegions
            layerRegions: root.layerRegions
            imageRegions: root.imageRegions
            onKindRequested: k => root.kindRequested(k)
            onShapeRequested: s => root.selectionModeRequested(s)
            onTimerRequested: s => root.timerRequested(s)
            onMicToggled: root.micToggled()
            onDismiss: root.dismiss()
            onAct: (what, x, y, w, h) => root.act(what, x, y, w, h)
            // The drawing written out: snip.sh copies or saves it (a saved picture: over itself, or beside it), then
            // removes it and the frame
            onExported: how => {
                const picture = root.picturePath;
                if (picture === "") root.areaUsed(Qt.rect(view.boxX, view.boxY, view.boxWidth, view.boxHeight));
                if (picture !== "" && how === "save") root.snip("filesaveto", root.markupPath, root.screenshotPath, picture);
                else if (picture !== "") root.snip(how === "copy" ? "file" : "filesaveas", root.markupPath, root.screenshotPath,
                    how === "copy" ? "" : picture.slice(0, picture.lastIndexOf("/")));
                else root.snip({ copy: "file", save: "filesave", saveas: "filesaveas" }[how], root.markupPath,
                    root.screenshotPath, how === "copy" ? root.keepDir : Config.options.regionSelector.saveDir);
            }
            onColourPicked: hex => {
                root.colourCopied(hex);
                Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy && notify-send -a Screenshot -i color-select-symbolic "Colour copied" "$1"', "colour", hex]);
                root.dismiss();
            }
        }
    }
}
