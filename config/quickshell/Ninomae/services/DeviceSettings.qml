pragma Singleton
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.UPower

/**
 * Settings → Display and Settings → Input, applied to Hyprland with `hyprctl eval`. Like WindowLayout:
 * when the shell starts, when a setting changes, and after Hyprland reloads its config (which puts back
 * hypr/hyprland/monitors.lua and general.lua). Display settings are also applied to a monitor when it's
 * plugged in. Re-applying values Hyprland already has changes nothing on screen.
 */
Singleton {
    id: root

    // Lua literals: strings quoted (JSON's escaping is valid Lua for these), tables from objects
    function toLua(value) {
        if (typeof value === "string") return JSON.stringify(value);
        if (typeof value === "object") return `{ ${Object.entries(value).map(([k, v]) => `${k} = ${root.toLua(v)}`).join(", ")} }`;
        return String(value);
    }

    // ── Input ──
    readonly property string inputLua: {
        const i = Config.options.input;
        // Caps Lock's key: left alone unless it's changed here, so kb_options set in a custom file stay
        const caps = ({ escape: "caps:escape", ctrl: "ctrl:nocaps" })[i.keyboard.capsLock];
        return `hl.config(${root.toLua({ input: Object.assign(caps ? { kb_options: caps } : {}, {
            follow_mouse: i.pointer.focus ? 1 : 2, // 2: a click moves the keyboard, scrolling still goes where it points
            repeat_rate: i.keyboard.repeatRate,
            repeat_delay: i.keyboard.repeatDelay,
            numlock_by_default: i.keyboard.numlockByDefault,
            sensitivity: i.mouse.sensitivity,
            accel_profile: i.mouse.accelProfile,
            natural_scroll: i.mouse.naturalScroll,
            scroll_factor: i.mouse.scrollFactor,
            left_handed: i.mouse.leftHanded,
            touchpad: {
                tap_to_click: i.touchpad.tapToClick,
                natural_scroll: i.touchpad.naturalScroll,
                disable_while_typing: i.touchpad.disableWhileTyping,
                scroll_factor: i.touchpad.scrollFactor,
                clickfinger_behavior: i.touchpad.clickfinger,
                tap_and_drag: i.touchpad.tapAndDrag,
            },
        }), cursor: {
            hide_on_key_press: i.pointer.hideWhileTyping,
            inactive_timeout: i.pointer.hideWhenStill ? 5 : 0,
        } })})`;
    }
    function applyInput() {
        if (Config.ready) Quickshell.execDetached(["hyprctl", "eval", root.inputLua]);
    }
    // A settings change arrives as a whole config file reload, so many values change at once: apply once
    onInputLuaChanged: inputDebounce.restart()
    readonly property string capsLock: Config.options.input.keyboard.capsLock
    property string capsWas: ""
    onCapsLockChanged: { // Back to Caps Lock: a reload puts back what the config files say
        if (Config.ready && root.capsWas !== "" && root.capsLock === "caps") Quickshell.execDetached(["hyprctl", "reload"]);
        root.capsWas = Config.ready ? root.capsLock : "";
    }
    // The pointer's size: at login env.lua has it, so only when it's changed
    readonly property int pointerSize: Config.options.input.pointer.size
    property int pointerSizeWas: 0
    onPointerSizeChanged: {
        if (Config.ready && root.pointerSizeWas > 0)
            Quickshell.execDetached(["python3", "-I", Quickshell.shellPath("scripts/colors/recolor_cursor.py"), "--size"]);
        if (Config.ready) root.pointerSizeWas = root.pointerSize;
    }
    Timer { id: inputDebounce; interval: 150; onTriggered: root.applyInput() }

    // ── Display ──
    // displays.json (Directories.displaysPath): { "<monitor description>": { mode, scale, transform, vrr,
    // position, disabled, mirror: "<other description>" } }, only the fields changed in Settings. The rest stays as
    // hypr/hyprland/monitors.lua sets it (one rule for every screen, so this works on any machine)
    property var savedMonitors: ({})
    FileView {
        id: displaysFile
        path: Qt.resolvedUrl(Directories.displaysPath)
        watchChanges: true
        printErrors: false // None until something is changed in Settings
        onFileChanged: displaysFile.reload()
        onLoaded: {
            try { root.savedMonitors = JSON.parse(displaysFile.text()) ?? {}; } catch (e) { root.savedMonitors = {}; }
            displayDebounce.restart();
        }
        onLoadFailed: root.savedMonitors = {} // No file yet: nothing changed in Settings
    }
    Timer { id: displayDebounce; interval: 150; onTriggered: root.applyDisplay() }
    // Saves some of a screen's fields (the control centre's refresh rate) as Settings → Display does: the file
    // changing applies them
    function saveMonitor(description, fields) {
        const all = JSON.parse(JSON.stringify(root.savedMonitors));
        all[description] = Object.assign({}, all[description] ?? {}, fields);
        root.savedMonitors = all;
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" > "$2.tmp" && mv -f "$2.tmp" "$2"',
            "save-displays", JSON.stringify(all, null, 2), Directories.displaysPath]);
    }
    function applyDisplay() {
        if (Object.keys(root.savedMonitors).length > 0) monitorsProc.running = true;
    }
    // Every field is sent (hl.monitor resets the ones left out): saved ones, the rest as they are now.
    // "all" includes screens that are off, so one turned off in Settings can be turned back on
    Process {
        id: monitorsProc
        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector {
            onStreamFinished: {
                let monitors;
                try { monitors = JSON.parse(text); } catch (e) { return; }
                const calls = monitors.filter(m => root.savedMonitors[m.description]).map(m => {
                    const saved = root.savedMonitors[m.description];
                    if (saved.disabled) return `hl.monitor(${root.toLua({ output: m.name, disabled: true })})`;
                    // A screen that's off has no mode or place of its own yet: monitors.lua's defaults
                    const off = m.disabled;
                    const spec = {
                        output: m.name,
                        mode: saved.mode ?? (off ? "highres" : `${m.width}x${m.height}@${m.refreshRate.toFixed(2)}`),
                        position: saved.position ?? (off ? "auto" : `${m.x}x${m.y}`),
                        scale: saved.scale ?? (off ? 1 : m.scale),
                        transform: saved.transform ?? (off ? 0 : m.transform),
                        vrr: saved.vrr ?? (m.vrr ? 1 : 0),
                    };
                    // Mirror: saved by the other screen's description, as port names differ between machines
                    const source = saved.mirror ? monitors.find(o => o.description === saved.mirror) : undefined;
                    if (source) spec.mirror = source.name;
                    return `hl.monitor(${root.toLua(spec)})`;
                });
                if (calls.length === 0) return;
                Quickshell.execDetached(["hyprctl", "eval", calls.join("\n")]);
            }
        }
    }

    // HDR for fullscreen games that ask for it: Hyprland turns the screen to HDR while one is up
    readonly property string hdrLua: `hl.config({ render = { cm_auto_hdr = ${Config.options.display.hdrInGames ? 1 : 0} } })`
    function applyHdr() {
        if (Config.ready) Quickshell.execDetached(["hyprctl", "eval", root.hdrLua]);
    }
    onHdrLuaChanged: applyHdr()

    // ── Power ──
    // Performance while a game runs: power-profiles-daemon holds it for as long as this process lives, then goes back
    // to the mode that's set. `cat` ends with the shell, so a crash can't leave it on
    Process {
        running: Config.ready && Config.options.power.performanceInGames && GameClips.game !== "" && PowerProfiles.hasPerformanceProfile
        command: ["powerprofilesctl", "launch", "--profile", "performance", "--reason", "A game is running", "cat"]
        stdinEnabled: true
    }

    // ── For Settings, a program of its own ──
    // The brightness of the screens that can set it (by port name, 0–1) and the night light, as they are in the shell.
    // An external screen has to answer over DDC. One that doesn't is left out, whatever the graphics card
    readonly property string live: JSON.stringify({
        brightness: Object.assign({}, ...Brightness.monitors
            .filter(m => m.ready && isFinite(m.brightness) && (m.isDdc || /^(eDP|LVDS|DSI)/.test(m.screen?.name ?? "")))
            .map(m => ({ [m.screen.name]: m.brightness }))),
        night: { active: Hyprsunset.active, due: Hyprsunset.automatic && Hyprsunset.shouldBeOn },
    })
    onLiveChanged: displayIpc.changed(live)
    IpcHandler {
        id: displayIpc
        target: "display"
        signal changed(state: string)
        function state(): string { return root.live; }
        function setBrightness(screen: string, level: real): void {
            Brightness.monitors.find(m => m.screen?.name === screen)?.setBrightness(level);
        }
        function setNightLight(on: bool): void { Hyprsunset.toggle(on); }
        function previewWarmth(kelvin: int, last: bool): void { Hyprsunset.preview(Math.max(1200, Math.min(6500, kelvin)), last); }
    }

    function load() {
        if (Config.ready) { root.capsWas = root.capsLock; root.pointerSizeWas = root.pointerSize; }
        root.applyInput();
        root.applyHdr();
        root.applyDisplay();
    }
    Connections {
        target: Config
        function onReadyChanged() { root.load(); }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") root.load();
            else if (event.name === "monitoradded" || event.name === "monitoraddedv2") root.applyDisplay();
        }
    }
}
