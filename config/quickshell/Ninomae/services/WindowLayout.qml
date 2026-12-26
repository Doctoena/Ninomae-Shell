pragma Singleton
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Hyprland

/**
 * Hyprland's tiling layout preset and how windows look (gaps, border, corners), from Settings → Windows.
 * Applied when the shell starts, when a setting changes, and after Hyprland reloads its config
 * (a reload would otherwise put them back to hypr/hyprland/general.lua's).
 */
Singleton {
    id: root
    // "auto" picks Centred on an ultrawide (21:9 or wider) and Normal on anything narrower, by the
    // focused monitor, re-checked when monitors change or focus moves to another one
    readonly property real ultrawideRatio: 2.1
    readonly property var focusedMonitor: Hyprland.focusedMonitor
    readonly property bool focusedIsUltrawide: (focusedMonitor?.width ?? 0) / Math.max(1, focusedMonitor?.height ?? 1) >= ultrawideRatio
    readonly property string preset: Config.options.windows.layoutPreset === "auto"
        ? (focusedIsUltrawide ? "centred" : "normal") : Config.options.windows.layoutPreset

    readonly property real main: Math.max(30, Math.min(80, Config.options.windows.mainWindow)) / 100 // The main window's part of the screen
    readonly property real column: Config.options.windows.columnWidth === 33 ? 0.333 : Math.max(20, Math.min(100, Config.options.windows.columnWidth)) / 100
    readonly property string newStatus: Config.options.windows.newIsMain ? "master" : "slave" // Where a new window goes
    // Each preset sets every option it relies on, so switching between them never inherits a leftover
    readonly property var presets: ({
        // Main window in the middle (at half, 2560 px on a 5120 px monitor), centred even when it's alone; other
        // windows stack at the sides
        "centred": `hl.config({ general = { layout = "master" }, master = { orientation = "center", mfact = ${root.main}, slave_count_for_center_master = 0, always_keep_position = true, new_status = "${root.newStatus}" } })`,
        // One window fills the screen; two split it; more stack on the right
        "sideBySide": `hl.config({ general = { layout = "master" }, master = { orientation = "left", mfact = ${root.main}, slave_count_for_center_master = 2, always_keep_position = false, new_status = "${root.newStatus}" } })`,
        // Scrolling columns: as many side by side as fit, more scroll in as focus moves
        "columns": `hl.config({ general = { layout = "scrolling" }, scrolling = { column_width = ${root.column}, fullscreen_on_one_column = true, follow_focus = true } })`,
        // Hyprland's regular tiling, for normal-width monitors
        "normal": `hl.config({ general = { layout = "dwindle" } })`
    })

    // The look: snapping keeps the same gaps as tiling. Game mode has its own, so it's put off till that ends
    readonly property var look: Config.options.windows
    readonly property string lookLua: {
        const n = (v, max) => Math.max(0, Math.min(max, Math.round(v ?? 0)));
        const gapsIn = n(look.gapsIn, 40), gapsOut = n(look.gapsOut, 60);
        return `hl.config({ general = { gaps_in = ${gapsIn}, gaps_out = ${gapsOut}, border_size = ${n(look.borderSize, 10)}, `
            + `snap = { window_gap = ${gapsIn}, monitor_gap = ${gapsOut} } }, decoration = { rounding = ${n(look.rounding, 40)}, `
            + `dim_inactive = ${look.dim > 0}, dim_strength = ${Math.max(0, Math.min(60, look.dim ?? 0)) / 100} }, `
            + `animations = { enabled = ${look.animations} }, misc = { focus_on_activate = ${look.attention} } })`;
    }

    function apply() {
        if (!Config.ready) return;
        Quickshell.execDetached(["hyprctl", "eval", root.layoutLua]);
        applyLook();
    }
    function applyLook() {
        if (Config.ready && !GameModeService.active) Quickshell.execDetached(["hyprctl", "eval", root.lookLua]);
    }
    onLookLuaChanged: lookTimer.restart()
    Timer { // A slider sends every step: once they settle a moment
        id: lookTimer
        interval: 40
        onTriggered: root.applyLook()
    }
    function load() { apply(); }

    readonly property string layoutLua: presets[preset] ?? presets.normal
    onLayoutLuaChanged: apply()

    // The main window's (or a column's) size only applies to one opened after: a workspace that has one is told as well. The layout
    // takes that for the focused workspace alone, so the others are told as you get to them
    property var _toResize: []
    readonly property string sizeMessage: preset === "columns" ? `colresize all ${column}`
        : ["centred", "sideBySide"].includes(preset) ? `mfact exact ${main}` : ""
    onSizeMessageChanged: {
        if (!Config.ready) return;
        _toResize = Hyprland.workspaces.values.map(w => w.id);
        resizeTimer.restart();
    }
    Timer { id: resizeTimer; interval: 120; onTriggered: root.resizeMain() }
    function resizeMain() {
        const id = Hyprland.focusedWorkspace?.id;
        if (sizeMessage === "" || !_toResize.includes(id)) return;
        _toResize = _toResize.filter(w => w !== id);
        Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.layout("${root.sizeMessage}")`]);
    }
    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() { if (root._toResize.length > 0) resizeTimer.restart(); }
    }
    Connections {
        target: GameModeService
        function onActiveChanged() { if (!GameModeService.active) lookTimer.restart(); }
    }
    Connections {
        target: Config
        function onReadyChanged() { root.apply(); }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") root.apply();
            else if (["monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2"].includes(event.name))
                Hyprland.refreshMonitors(); // focusedIsUltrawide follows, and preset with it
        }
    }
}
