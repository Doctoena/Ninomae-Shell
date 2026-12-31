import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Io

/**
 * A Steam game's launch options, in a panel growing up out of the launcher (LauncherTopPanel). Written into
 * Steam's own settings by scripts/game-launcher/launch_options.py, so Steam's Launch Options box shows the same.
 * On top, an art banner (ArtBanner, the game's logo) with how saving works and close. Under it, three columns of
 * cards, a row each, tinted while on: the tools (GameMode, MangoHud, gamescope), each switching its word in front of
 * %command%; Proton's switches (Wayland, HDR, NTSYNC, a variable each, in the theme's second colour); and Steam's: the
 * Proton version and Updates (once it's installed: the mode lives in the game's appmanifest). Under them,
 * the settings of the tools that are on, a card each that opens its menu (LaunchSetting; MangoHud's layout, as MANGOHUD_CONFIGFILE=…;
 * gamescope's screen, refresh rate and mode; the picture (the whole screen, or 21:9 or 16:9 in the middle of an ultrawide)
 * and whether the mouse is locked to the game; FSR upscaling; any other flags). At the foot, "Starts as": the whole
 * line as Steam will run it, the switches' words in their colour, typed into once clicked, with Undo and Save.
 * With the shell's Millennium plugin in Steam (themes/steam/ninomae-plugin) every change goes straight to
 * Steam as it's made (typing, after a pause), and Undo puts back what it was on opening. Without it Steam
 * rewrites its settings when it quits, so there's a Save, which closes and restarts Steam while it's open.
 * Keys: Enter in a box saves, Esc closes.
 */
LauncherTopPanel {
    id: root
    required property var game
    panelWidth: 1160
    // As tall as what's in it (the banner, the cards, the tools' settings), up to gamescope's settings without scrolling
    panelHeight: loaded ? Math.min(640, bodyClip.y + bodyColumn.implicitHeight + bodyClip.anchors.bottomMargin) : 300
    readonly property string appid: game?.id?.startsWith("steam_") ? game.id.substring(6) : ""
    readonly property string helper: Quickshell.shellPath("scripts/game-launcher/launch_options.py")

    // What the helper reported, the edited copy, and what it was on opening (Undo)
    property var info: null
    property string options: ""
    property string proton: ""
    property int autoUpdate: -1 // -1: no manifest (not installed)
    property var openedWith: null
    property string status: "" // "", "loading", "saving", "saved", "error:<text>"
    readonly property bool loaded: info !== null
    readonly property bool live: info?.live ?? false // Saving goes straight to Steam, so it's done as you go
    readonly property bool steamRunning: info?.steamRunning ?? false
    readonly property bool restartNeeded: steamRunning && !live
    readonly property bool unreachable: info?.unreachable ?? false // The plugin should answer but doesn't
    function differs(a) {
        return !!a && (options.trim() !== (a.options ?? "").trim() || proton !== (a.proton ?? "") || autoUpdate !== (a.autoUpdate ?? -1));
    }
    readonly property bool changed: loaded && differs({ options: info.launchOptions, proton: info.proton, autoUpdate: info.autoUpdate })
    readonly property bool canUndo: loaded && differs(openedWith)
    readonly property bool busy: status === "saving"
    readonly property bool hasProton: (info?.protonVersions?.length ?? 0) > 0
    readonly property var protonOptions: [{ displayName: Translation.tr("Steam default"), value: "" },
        ...(info?.protonVersions ?? []).map(v => ({ displayName: v.label, value: v.name }))]
    readonly property var updateOptions: [
        { displayName: Translation.tr("Keep updated"), value: 0 },
        { displayName: Translation.tr("Only when I launch it"), value: 1 },
        { displayName: Translation.tr("High priority"), value: 2 }
    ]

    // ── The options string ↔ the tools ──
    // Words before %command% wrap the game; gamescope takes everything up to its "--"
    function parse(s) {
        s = (s ?? "").trim();
        const i = s.indexOf("%command%");
        if (i < 0) return { pre: [], gamescope: null, game: s };
        const tokens = s.substring(0, i).trim().split(/\s+/).filter(t => t);
        const pre = [];
        let gamescope = null;
        for (let k = 0; k < tokens.length; k++) {
            if (tokens[k] === "gamescope") {
                const end = tokens.indexOf("--", k);
                const stop = end < 0 ? tokens.length : end;
                gamescope = tokens.slice(k + 1, stop).join(" ");
                k = stop;
            } else pre.push(tokens[k]);
        }
        return { pre: pre, gamescope: gamescope, game: s.substring(i + 9).trim() };
    }
    function build(p) {
        const wrap = [...p.pre];
        if (p.gamescope !== null) wrap.push(`gamescope ${p.gamescope} --`.replace(/\s+/g, " "));
        return wrap.length ? `${wrap.join(" ")} %command% ${p.game}`.trim() : p.game;
    }
    readonly property var parsed: parse(options)
    // The line in words, for "Starts as": what's before %command% word by word (Proton's variables in their
    // colour), gamescope as one word, then the game's own arguments as they are
    readonly property var commandWords: {
        const out = [];
        for (const t of parsed.pre) {
            const mango = root.mangohudLayout(t);
            out.push({ text: mango ? Translation.tr("MangoHud layout") : t, proton: t.startsWith("PROTON_") && t.includes("=") });
        }
        if (parsed.gamescope !== null) out.push({ text: "gamescope", proton: false });
        return out;
    }
    // Proton's switches: a variable each, in front of the rest (HDR needs Wayland, so it brings it)
    readonly property var envs: ({ wayland: "PROTON_ENABLE_WAYLAND=1", hdr: "PROTON_ENABLE_HDR=1", ntsync: "PROTON_USE_NTSYNC=1" })
    readonly property var toolsOn: ({ gamemode: parsed.pre.includes("gamemoderun"), mangohud: parsed.pre.includes("mangohud"),
                                      gamescope: parsed.gamescope !== null, wayland: parsed.pre.includes(envs.wayland),
                                      hdr: parsed.pre.includes(envs.hdr), ntsync: parsed.pre.includes(envs.ntsync) })
    function toggle(tool) {
        const p = parse(options);
        if (tool === "gamescope") {
            // Back on: the options it had (this opening), else ones for this screen
            if (p.gamescope !== null) _gamescopeArgs = p.gamescope;
            p.gamescope = p.gamescope === null ? (_gamescopeArgs || (info?.defaultGamescopeArgs ?? "")) : null;
        } else if (envs[tool]) {
            const on = !p.pre.includes(envs[tool]);
            const words = on && tool === "hdr" ? [envs.wayland, envs.hdr] : [envs[tool]];
            const drop = !on && tool === "wayland" ? [envs.wayland, envs.hdr] : on ? [] : [envs[tool]];
            p.pre = p.pre.filter(t => !drop.includes(t));
            if (on) p.pre = words.filter(w => !p.pre.includes(w)).concat(p.pre);
        } else {
            const word = tool === "gamemode" ? "gamemoderun" : "mangohud";
            // Off: its word, and MangoHud's layout with it
            if (p.pre.includes(word)) p.pre = p.pre.filter(t => t !== word && !(word === "mangohud" && presetOf(t) !== ""));
            else {
                // Env vars stay first, then gamemoderun, then mangohud
                const envEnd = p.pre.filter(t => t.includes("=")).length;
                const at = word === "mangohud" ? Math.max(envEnd, p.pre.indexOf("gamemoderun") + 1) : envEnd;
                p.pre.splice(at, 0, word);
            }
        }
        options = build(p);
    }
    // MangoHud's layout: one of its presets (README: preset=), "" for its own config, "custom" for other settings.
    // Each has a config file (mangohud_counter.py makes them, with the frame-rate log the in-game overlay reads): MangoHud
    // follows a file while the game runs, so its counter can go while the overlay's pin shows the frame rate. In the
    // variable (MANGOHUD_CONFIG, as these were written before) it can't, but it still counts as the preset
    function mangohudLayout(token) { return token.startsWith("MANGOHUD_CONFIG=") || token.startsWith("MANGOHUD_CONFIGFILE="); }
    readonly property string mangohudLog: "output_folder=~/.cache/quickshell/mangohud,autostart_log=1,log_interval=250"
    function presetOf(token) {
        const file = /^MANGOHUD_CONFIGFILE=~\/\.config\/MangoHud\/ninomae-layout-(\d)\.conf$/.exec(token);
        if (file) return file[1];
        const m = /^MANGOHUD_CONFIG=preset=(\d)(,.*)?$/.exec(token);
        return m && (!m[2] || m[2] === "," + mangohudLog) ? m[1] : "";
    }
    readonly property string mangohudPreset: {
        const v = parsed.pre.find(t => mangohudLayout(t));
        if (!v) return "";
        return presetOf(v) || "custom";
    }
    function setMangohudPreset(preset) {
        const p = parse(options);
        p.pre = p.pre.filter(t => !mangohudLayout(t));
        if (preset !== "") p.pre.unshift(`MANGOHUD_CONFIGFILE=~/.config/MangoHud/ninomae-layout-${preset}.conf`); // Env vars first
        options = build(p);
    }

    // ── gamescope's flags ↔ its controls: output size and refresh, mode, FSR (the game drawn smaller, scaled
    //    up), and the rest kept as they were ──
    property string _gamescopeArgs: ""
    readonly property var scope: parseGamescope(parsed.gamescope)
    function parseGamescope(args) {
        const t = (args ?? "").trim().split(/\s+/).filter(x => x);
        const g = { W: 0, H: 0, w: 0, h: 0, r: 0, mode: "", filter: "", scaler: "", grab: false, rest: [] };
        const num = i => parseInt(t[i + 1]) || 0;
        for (let i = 0; i < t.length; i++) {
            const a = t[i];
            if (a === "-W" || a === "--output-width") g.W = num(i++);
            else if (a === "-H" || a === "--output-height") g.H = num(i++);
            else if (a === "-w" || a === "--nested-width") g.w = num(i++);
            else if (a === "-h" || a === "--nested-height") g.h = num(i++);
            else if (a === "-r" || a === "--nested-refresh") g.r = num(i++);
            else if (a === "-f" || a === "--fullscreen") g.mode = "fullscreen";
            else if (a === "-b" || a === "--borderless") g.mode = "borderless";
            else if (a === "-F" || a === "--filter") g.filter = t[++i] ?? "";
            else if (a === "-S" || a === "--scaler") g.scaler = t[++i] ?? "";
            else if (a === "--force-grab-cursor") g.grab = true;
            else g.rest.push(a);
        }
        return g;
    }
    function setScope(change) {
        const g = Object.assign({}, scope, change); // scope is parsed already (rest is only read)
        // The picture keeps its shape and FSR level as the output changes (a new picture brings its own size)
        if (change.W && change.w === undefined && (gameAspect || fsrLevel)) Object.assign(g, pictureSize(g.W, g.H, gameAspect, fsrLevel));
        const out = [];
        if (g.mode === "fullscreen") out.push("-f"); else if (g.mode === "borderless") out.push("-b");
        if (g.W && g.H) out.push("-W", g.W, "-H", g.H);
        if (g.w && g.h) out.push("-w", g.w, "-h", g.h);
        if (g.r) out.push("-r", g.r);
        if (g.filter) out.push("-F", g.filter);
        if (g.scaler) out.push("-S", g.scaler);
        if (g.grab) out.push("--force-grab-cursor");
        const p = parse(options);
        p.gamescope = out.concat(g.rest).join(" ");
        options = build(p);
    }
    // FSR's levels: the share of the output the game is drawn at
    readonly property var fsrLevels: [
        { value: "", displayName: Translation.tr("Off") }, { value: "0.77", displayName: Translation.tr("Ultra") },
        { value: "0.67", displayName: Translation.tr("Quality") }, { value: "0.59", displayName: Translation.tr("Balanced") },
        { value: "0.5", displayName: Translation.tr("Performance") }
    ]
    // Its share of the output's height, which holds whatever the picture's shape
    readonly property string fsrLevel: {
        if (scope.filter !== "fsr" || !scope.h || !scope.H) return "";
        const k = scope.h / scope.H;
        return fsrLevels.slice(1).reduce((best, l) => Math.abs(l.value - k) < Math.abs(best.value - k) ? l : best).value;
    }
    // ── The game's picture: the whole output, or 21:9 or 16:9 in the middle of a wider one, as a monitor of that
    //    shape would show it (3440 or 2560 × 1440 on a 5120 × 1440 ultrawide), black at the sides. gamescope stays
    //    fullscreen and fits the game's smaller picture into it (-S fit keeps its shape); FSR draws it smaller still.
    //    21:9 is 43:18, the 3440 × 1440 games list ──
    readonly property var shapes: ({ "21:9": 43 / 18, "16:9": 16 / 9 })
    readonly property int outW: scope.W || (info?.monitors?.[0]?.width ?? 0)
    readonly property int outH: scope.H || (info?.monitors?.[0]?.height ?? 0)
    // The shapes narrower than the output, widest first
    readonly property var narrowShapes: outH > 0 ? Object.keys(shapes).filter(k => outW / outH > shapes[k] + 0.05) : []
    readonly property bool canNarrow: narrowShapes.length > 0
    readonly property string gameAspect: scope.w && scope.h
        ? narrowShapes.find(k => Math.abs(scope.w / scope.h - shapes[k]) < 0.02) ?? "" : ""
    // The game's size (-w/-h) for an output, a shape and an FSR level; 0 × 0 is the output's own
    function pictureSize(W, H, aspect, level) {
        if (aspect === "" && level === "") return { w: 0, h: 0 };
        const k = level === "" ? 1 : Number(level);
        return { w: Math.round((shapes[aspect] ? H * shapes[aspect] : W) * k), h: Math.round(H * k) };
    }
    function setPicture(aspect, level) {
        const change = Object.assign({ filter: level === "" ? "" : "fsr" }, pictureSize(outW, outH, aspect, level));
        if (change.w) { change.W = outW; change.H = outH; } // A picture needs the output's size written out
        if (shapes[aspect]) {
            change.scaler = "fit";
            if (scope.mode === "") change.mode = "fullscreen"; // The black sides need the whole screen
        } else if (scope.scaler === "fit") change.scaler = "";
        setScope(change);
    }
    // A game keeps the resolution it saved, and draws that squeezed into a narrower picture
    readonly property var aspectOptions: [{ value: "", displayName: Translation.tr("Whole screen") }].concat(narrowShapes.map(k => ({ value: k, displayName: k })))
    readonly property string aspectTip: gameAspect === "" ? Translation.tr("The game's shape on a wide screen, black at the sides")
        : Translation.tr("%1 × %2 in the middle. Set the game's own resolution to it too, or it draws squeezed").arg(Math.round(outH * shapes[gameAspect])).arg(outH)
    // gamescope flips the mouse between the desktop's pointer and the game's own movement as the game hides and shows
    // its cursor: inside Hyprland that made aiming catch. Locked, it's the game's
    readonly property var mouseOptions: [
        { value: "grab", displayName: Translation.tr("Locked") },
        { value: "", displayName: Translation.tr("Free") }
    ]
    // The screens' sizes, and the one in use if it's another
    readonly property var sizeOptions: {
        const seen = new Set(), out = [];
        for (const m of info?.monitors ?? []) {
            const v = `${m.width}x${m.height}`;
            if (!seen.has(v)) { seen.add(v); out.push({ displayName: `${m.width} × ${m.height}`, value: v }); }
        }
        if (scope.W && !seen.has(`${scope.W}x${scope.H}`)) out.push({ displayName: `${scope.W} × ${scope.H}`, value: `${scope.W}x${scope.H}` });
        return out;
    }
    // The fastest screen's rate and the usual ones under it, and the one in use if it's another
    readonly property var refreshOptions: {
        const top = Math.max(60, ...(info?.monitors ?? []).map(m => m.refresh));
        const rates = [top, ...[240, 165, 144, 120, 90, 60, 30].filter(r => r < top)];
        if (scope.r && !rates.includes(scope.r)) rates.push(scope.r);
        return rates.sort((a, b) => b - a).map(r => ({ displayName: `${r} Hz`, value: r }));
    }
    readonly property var modeOptions: [
        { displayName: Translation.tr("Fullscreen"), value: "fullscreen" },
        { displayName: Translation.tr("Borderless"), value: "borderless" },
        { displayName: Translation.tr("Window"), value: "" }
    ]

    // ── Steam's settings, read and written by the helper ──
    // Read as soon as it's made (made ahead while the page's ⋯ menu is out, it usually has them by the click), and
    // again for another game. It slides out once it has them, at its full size: shown with the reading state
    // only when Steam is slow to answer
    onAppidChanged: { openedWith = null; if (appid) load(); } // Undo goes back to what this game had
    Component.onCompleted: if (appid) load()
    ready: loaded || status.startsWith("error:") || _waited
    property bool _waited: false
    Timer { running: root.wanted && !root.loaded; interval: 400; onTriggered: root._waited = true }
    function load() {
        if (getProc.running && getProc.command[3] === appid) return; // Already asking
        if (info?.appid !== appid) info = null; // Don't show the last game's options while this one loads
        status = "loading";
        getProc.command = ["python3", "-I", helper, "get", appid];
        getProc.running = true;
    }
    function revert() {
        options = info?.launchOptions ?? "";
        proton = info?.proton ?? "";
        autoUpdate = info?.autoUpdate ?? -1;
    }
    function undo() {
        if (!openedWith) return;
        options = openedWith.options; proton = openedWith.proton; autoUpdate = openedWith.autoUpdate;
        if (live) saveNow();
    }
    function saveNow() { autoSave.stop(); save(); } // Not waiting for typing to pause
    property var _sending: null // What's being saved, live: Steam has it once it's done
    function save() {
        if (!changed || busy) return;
        status = "saving";
        _sending = { launchOptions: options, proton: proton, autoUpdate: autoUpdate };
        const cmd = ["python3", "-I", helper, "set", appid, JSON.stringify(_sending)];
        if (restartNeeded) cmd.push("--restart");
        setProc.command = cmd;
        setProc.running = true;
    }
    // Live: each change goes to Steam on its own, typing once it pauses
    onOptionsChanged: queueSave()
    onProtonChanged: queueSave()
    onAutoUpdateChanged: queueSave()
    function queueSave() { if (live && changed) autoSave.restart(); }
    Timer { id: autoSave; interval: 600; onTriggered: root.save() }
    Process {
        id: getProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                    root.revert();
                    if (!root.openedWith) root.openedWith = { options: root.options, proton: root.proton, autoUpdate: root.autoUpdate };
                    root.status = "";
                } catch (e) { root.status = "error:" + Translation.tr("Couldn't read Steam's settings"); }
            }
        }
    }
    Process {
        id: setProc
        stdout: StdioCollector {
            onStreamFinished: {
                let r = null; try { r = JSON.parse(text); } catch (e) {}
                if (!r?.ok) {
                    root.status = "error:" + (r?.error === "steam-wont-close" ? Translation.tr("Steam didn't close. Try again")
                                                : Translation.tr("Couldn't save. See the shell log"));
                    return;
                }
                root.status = "saved";
                savedReset.restart();
                // Live: Steam has what was sent. Not read back, which would undo typing since; anything newer goes next
                if (root.live) {
                    root.info = Object.assign({}, root.info, root._sending);
                    root.queueSave();
                } else root.load();
            }
        }
    }
    Timer { id: savedReset; interval: 2500; onTriggered: if (root.status === "saved") root.status = "" }

    function handleKey(key) {
        if (key === Qt.Key_Escape) { closeRequested(); return true; }
        if ((key === Qt.Key_Return || key === Qt.Key_Enter) && changed) { saveNow(); return true; }
        return key === Qt.Key_Left || key === Qt.Key_Right; // Don't leave the page from under the panel
    }

    SheetEmptyState { // Reading, or couldn't
        anchors.centerIn: parent
        visible: !root.loaded
        icon: root.status.startsWith("error:") ? "error" : "hourglass_empty"
        text: root.status.startsWith("error:") ? root.status.substring(6) : Translation.tr("Reading Steam's settings…")
    }

    // ── Banner: the game, how saving works (and how it's going), close. ──
    ArtBanner {
        id: banner
        visible: root.loaded
        game: root.game
        showLogo: true
        coverIcon: "tune"
        anchors { top: parent.top; topMargin: 12; left: parent.left; right: parent.right; leftMargin: 20; rightMargin: 20 }
        height: 84
        topLeftRadius: Appearance.rounding.normal; topRightRadius: Appearance.rounding.normal
        bottomLeftRadius: Appearance.rounding.normal; bottomRightRadius: Appearance.rounding.normal
        Column {
            anchors { left: banner.coverItem.right; leftMargin: 18; right: closeButton.left; rightMargin: 18; top: parent.top; topMargin: 16 }
            spacing: 3
            StyledText {
                text: Translation.tr("Launch options")
                font.pixelSize: Appearance.font.pixelSize.larger; font.weight: Font.DemiBold
                color: Appearance.colors.colOnArt
            }
            Row {
                spacing: 6
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.status.startsWith("error:") ? "error" : root.busy ? "progress_activity"
                        : root.status === "saved" ? "check_circle" : root.live ? "bolt" : root.changed ? "edit"
                        : root.unreachable ? "extension_off" : "info"
                    iconSize: 16; fill: 1
                    color: stateText.color
                    RotationAnimation on rotation { running: root.busy; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                }
                StyledText {
                    id: stateText
                    anchors.verticalCenter: parent.verticalCenter
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: root.status.startsWith("error:") ? Appearance.colors.colError
                        : root.status === "saved" ? Appearance.colors.colArtAccent
                        : root.unreachable && !root.changed && !root.busy ? Appearance.colors.colError
                        : ColorUtils.transparentize(Appearance.colors.colOnArt, 0.25)
                    text: root.status.startsWith("error:") ? root.status.substring(6)
                        : root.busy ? (root.restartNeeded ? Translation.tr("Restarting Steam…") : Translation.tr("Saving…"))
                        : root.status === "saved" ? Translation.tr("Saved to Steam")
                        : root.live ? Translation.tr("Changes go straight to Steam")
                        : root.changed ? (root.restartNeeded ? Translation.tr("Not saved yet · Steam restarts to apply it") : Translation.tr("Not saved yet"))
                        : root.unreachable ? Translation.tr("Steam's plugin isn't answering, so saving restarts Steam")
                        : root.steamRunning ? Translation.tr("Saving restarts Steam") : Translation.tr("Saved into Steam's settings")
                }
            }
        }
        SheetIconButton {
            id: closeButton
            anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 14 }
            grouped: false
            width: 30
            buttonRadius: width / 2
            iconName: "close"
            tip: Translation.tr("Close")
            onClicked: root.closeRequested()
        }
    }

    readonly property var mangohudPresets: [
        { value: "", displayName: Translation.tr("Default") },
        { value: "1", displayName: Translation.tr("FPS only") },
        { value: "2", displayName: Translation.tr("Horizontal") },
        { value: "3", displayName: Translation.tr("Extended") },
        { value: "4", displayName: Translation.tr("Detailed") }
    ]
    // ── Under the banner: Tools, Proton and Steam, each a column of cards; the settings of the tools that are on, a
    //    card each, under them, then the line. Scrolls if it's taller than the room ──
    // Rounded at the foot: cut off square, a card scrolled under its corners stuck out past them
    ClippingRectangle {
        id: bodyClip
        visible: root.loaded
        anchors { top: banner.bottom; topMargin: 8; left: parent.left; right: parent.right; leftMargin: 20; rightMargin: 20; bottom: parent.bottom; bottomMargin: 16 }
        color: "transparent"
        topLeftRadius: 0; topRightRadius: 0
        bottomLeftRadius: Appearance.rounding.normal; bottomRightRadius: Appearance.rounding.normal
        Flickable {
            id: body
            anchors.fill: parent
            contentHeight: bodyColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            ColumnLayout {
                id: bodyColumn
                width: body.width
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
                    Section {
                        iconName: "build"; title: Translation.tr("Tools")
                        ToolRow {
                            tool: "gamemode"; iconName: "speed"; title: "GameMode"; pkg: "gamemode"
                            description: Translation.tr("Tunes the CPU and GPU while it runs")
                        }
                        ToolRow {
                            tool: "mangohud"; iconName: "monitoring"; title: "MangoHud"; pkg: "mangohud"
                            description: Translation.tr("FPS, frame times and temperatures")
                        }
                        ToolRow {
                            tool: "gamescope"; iconName: "fit_screen"; title: "gamescope"; pkg: "gamescope"
                            description: Translation.tr("A set size and refresh rate, and upscaling")
                        }
                    }
                    Section {
                        iconName: "wine_bar"; title: Translation.tr("Proton")
                        colour: Appearance.colors.colTertiary // Proton's: its words are variables, apart from the tools'
                        ToolRow { tool: "wayland"; iconName: "web_asset"; title: Translation.tr("Wayland"); description: Translation.tr("Not through Xwayland"); colour: Appearance.colors.colTertiary }
                        ToolRow { // Not hdr_on: that's a wide "HDR" wordmark, a smudge at this size
                            tool: "hdr"; iconName: "contrast"; title: "HDR"; colour: Appearance.colors.colTertiary
                            description: root.toolsOn.wayland ? Translation.tr("In games that have it") : Translation.tr("Turns Wayland on with it")
                        }
                        ToolRow {
                            tool: "ntsync"; iconName: "sync"; title: "NTSYNC"; colour: Appearance.colors.colTertiary
                            description: Translation.tr("Faster game threads, through the kernel")
                            missing: Translation.tr("Needs the kernel's ntsync module")
                        }
                    }
                    Section { // Which Proton, and when Steam updates it (once it's installed: the mode lives in its appmanifest)
                        visible: root.hasProton || root.autoUpdate >= 0
                        iconName: "cloud"; title: "Steam"
                        MenuRow {
                            visible: root.hasProton
                            iconName: "science"; label: Translation.tr("Version")
                            options: root.protonOptions
                            value: root.proton
                            // A tool Steam has mapped that isn't installed any more: named, so it isn't shown as the default
                            fallbackText: root.proton
                            onSelected: v => root.proton = v
                        }
                        MenuRow {
                            visible: root.autoUpdate >= 0
                            iconName: "update"; label: Translation.tr("Updates")
                            options: root.updateOptions
                            value: root.autoUpdate
                            onSelected: v => root.autoUpdate = v
                        }
                        GlassRow { // The rest of Steam's settings for it (cloud, overlay, betas): its own Properties window
                            Layout.fillWidth: true
                            implicitHeight: 44
                            buttonRadius: 14
                            colBackground: Appearance.ink(0.05)
                            colBackgroundHover: Appearance.ink(0.09)
                            onClicked: Qt.openUrlExternally(`steam://gameproperties/${root.appid}`)
                            contentItem: RowLayout {
                                anchors { fill: parent; leftMargin: 8; rightMargin: 15 }
                                spacing: 10
                                Rectangle {
                                    implicitWidth: 28; implicitHeight: 28; radius: 14
                                    color: Appearance.ink(0.07)
                                    MaterialSymbol { anchors.centerIn: parent; text: "tune"; iconSize: 16; fill: 1; color: Appearance.colors.colOnLayer3 }
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: Translation.tr("Properties in Steam")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: Appearance.colors.colOnLayer3
                                }
                                MaterialSymbol { text: "arrow_outward"; iconSize: 16; color: Appearance.colors.colSubtextGlass }
                            }
                            HoverHandler { id: propertiesHover }
                            StyledToolTip { text: Translation.tr("Cloud saves, the overlay, betas and the rest"); extraVisibleCondition: propertiesHover.hovered }
                        }
                    }
                }
                GridLayout { // The settings of the tools that are on, a card each
                    id: settingsGrid
                    // Three across, in line with the columns, four for more than six (the last then fills what's left)
                    readonly property int count: (root.toolsOn.mangohud ? 1 : 0) + (root.toolsOn.gamescope ? (root.canNarrow ? 7 : 6) : 0)
                    visible: count > 0
                    Layout.fillWidth: true
                    columns: count > 6 ? 4 : 3
                    columnSpacing: columns === 3 ? 14 : 6; rowSpacing: 6
                    LaunchSetting {
                        visible: root.toolsOn.mangohud
                        label: Translation.tr("MangoHud layout")
                        options: root.mangohudPresets
                        value: root.mangohudPreset
                        fallbackText: Translation.tr("Your own")
                        onSelected: v => root.setMangohudPreset(v)
                    }
                    LaunchSetting {
                        visible: root.toolsOn.gamescope
                        label: Translation.tr("Screen")
                        options: root.sizeOptions
                        value: root.scope.W ? `${root.scope.W}x${root.scope.H}` : ""
                        fallbackText: Translation.tr("Not set")
                        onSelected: v => { const [W, H] = v.split("x").map(Number); root.setScope({ W: W, H: H }); }
                    }
                    LaunchSetting {
                        visible: root.toolsOn.gamescope
                        label: Translation.tr("Refresh")
                        options: root.refreshOptions
                        value: root.scope.r
                        fallbackText: Translation.tr("Not set")
                        onSelected: v => root.setScope({ r: v })
                    }
                    LaunchSetting {
                        visible: root.toolsOn.gamescope
                        label: Translation.tr("Mode")
                        options: root.modeOptions
                        value: root.scope.mode
                        onSelected: v => root.setScope({ mode: v })
                    }
                    LaunchSetting { // The picture's shape, only on a screen wider than 16:9
                        visible: root.toolsOn.gamescope && root.canNarrow
                        label: Translation.tr("Picture")
                        tip: root.aspectTip
                        options: root.aspectOptions
                        value: root.gameAspect
                        onSelected: v => root.setPicture(v, root.fsrLevel)
                    }
                    LaunchSetting {
                        visible: root.toolsOn.gamescope
                        label: Translation.tr("FSR")
                        options: root.fsrLevels
                        value: root.fsrLevel
                        onSelected: v => root.setPicture(root.gameAspect, v)
                    }
                    LaunchSetting {
                        visible: root.toolsOn.gamescope
                        label: Translation.tr("Mouse")
                        tip: root.scope.grab ? Translation.tr("Always the game's, so aiming doesn't catch")
                            : Translation.tr("gamescope switches it as the game hides and shows its cursor")
                        options: root.mouseOptions
                        value: root.scope.grab ? "grab" : ""
                        onSelected: v => root.setScope({ grab: v === "grab" })
                    }
                    LaunchSetting { // Any other flags, as typed
                        visible: root.toolsOn.gamescope
                        Layout.columnSpan: settingsGrid.count === 7 ? 2 : 1
                        Layout.preferredWidth: Layout.columnSpan
                        label: Translation.tr("Other flags")
                        active: flagsBox.typing
                        onClicked: flagsBox.focusField()
                        MaterialSymbol { // Where the menus have their arrow
                            anchors { right: parent.right; rightMargin: 15; bottom: parent.bottom; bottomMargin: 8 }
                            text: "edit"; iconSize: 16
                            color: Appearance.colors.colPrimary
                        }
                        OptionBox {
                            id: flagsBox
                            x: 2; y: 23
                            width: parent.width - 38
                            implicitHeight: 28
                            followWhileTyping: false
                            text: root.scope.rest.join(" ")
                            placeholder: Translation.tr("None")
                            onEdited: t => root.setScope({ rest: t.trim().split(/\s+/).filter(x => x) })
                        }
                    }
                }
                Rectangle { // "Starts as": what Steam runs, as you change it, the switches' words in their colour; clicked, typed into
                    id: commandWell
                    property bool editing: false
                    Layout.fillWidth: true
                    implicitHeight: 52
                    radius: height / 2
                    color: Appearance.ink(0.05)
                    RowLayout {
                        anchors { fill: parent; margins: 7; leftMargin: 14 }
                        spacing: 8
                        MaterialSymbol { text: "terminal"; iconSize: 16; color: Appearance.colors.colPrimary }
                        StyledText {
                            text: Translation.tr("Starts as")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Rectangle { // A soft piece when pointed at, its rim in the accent while it's typed into
                                anchors.fill: parent
                                radius: height / 2
                                color: commandWell.editing ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.9) : Appearance.ink(lineHover.hovered ? 0.05 : 0)
                                border { width: commandWell.editing ? 1 : 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) }
                            }
                            HoverHandler { id: lineHover; cursorShape: commandWell.editing ? Qt.IBeamCursor : Qt.PointingHandCursor }
                            TapHandler {
                                enabled: !commandWell.editing
                                onTapped: { commandWell.editing = true; commandBox.focusField(); }
                            }
                            Item { // The words
                                visible: !commandWell.editing
                                anchors { fill: parent; leftMargin: 12; rightMargin: editHint.width + 22 } // As the box's text, so it stays put
                                clip: true
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 10
                                    Repeater {
                                        model: root.commandWords
                                        StyledText {
                                            required property var modelData
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.text
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: ColorUtils.mix(modelData.proton ? Appearance.colors.colTertiary : Appearance.colors.colPrimary, Appearance.colors.colInk, 0.75)
                                        }
                                    }
                                    StyledText { // %command% (the game) and its own arguments, or what's typed without one
                                        anchors.verticalCenter: parent.verticalCenter
                                        readonly property bool wraps: root.options.includes("%command%")
                                        text: root.options.trim() === "" ? Translation.tr("The game, as it is")
                                            : [wraps ? "%command%" : "", root.parsed.game].filter(t => t).join(" ")
                                        font.family: root.options.trim() === "" ? Appearance.font.family.main : Appearance.font.family.monospace
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                            }
                            StyledText {
                                id: editHint
                                visible: !commandWell.editing
                                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                text: Translation.tr("Edit")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: lineHover.hovered ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                            }
                            OptionBox { // Typed into: the line as text
                                id: commandBox
                                visible: commandWell.editing
                                anchors.fill: parent
                                text: root.options
                                placeholder: "gamemoderun %command% -novid"
                                tip: Translation.tr("What Steam runs. %command% is the game: words before it run it, words after it go to the game")
                                onEdited: t => root.options = t
                                onFocusLost: commandWell.editing = false
                            }
                        }
                        FooterButton {
                            visible: root.live ? root.canUndo : root.changed && !root.busy
                            symbol: "undo"; label: root.live ? Translation.tr("Undo") : Translation.tr("Revert")
                            onClicked: root.live ? root.undo() : root.revert()
                        }
                        FooterButton {
                            visible: !root.live
                            dim: !primary
                            primary: root.changed && !root.busy // Lit once there's something to save (save() ignores it otherwise)
                            symbol: root.restartNeeded ? "restart_alt" : "save"
                            label: root.restartNeeded ? Translation.tr("Save & restart Steam") : Translation.tr("Save")
                            onClicked: root.save()
                        }
                    }
                }
            }
        }
    }

    // A column under the banner: its name in its colour, then its rows, a card each
    component Section: Item {
        id: section
        property string iconName
        property string title
        property color colour: Appearance.colors.colPrimary
        default property alias rows: sectionRows.data
        Layout.fillWidth: true
        Layout.preferredWidth: 1 // Even widths
        Layout.fillHeight: true // As tall as the tallest
        implicitHeight: sectionRows.implicitHeight + 34
        Row {
            x: 14; y: 8
            spacing: 8
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: section.iconName; iconSize: 16; fill: 1; color: section.colour }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: section.title
                font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold
                color: section.colour
            }
        }
        ColumnLayout {
            id: sectionRows
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 34 }
            spacing: 6
        }
    }

    // A capsule after "Starts as": neutral, or accent (primary: Save, once there's something to save).
    // Not disabled for nothing to save, which would drop its background and leave the line's end bare
    component FooterButton: RippleButton {
        id: fb
        property string symbol
        property string label
        property bool primary: false
        Layout.fillHeight: true
        implicitWidth: fbRow.implicitWidth + 28
        buttonRadius: height / 2
        property bool dim: false // Nothing to do yet: its words in the subtext
        colBackground: primary ? Appearance.colors.colPrimary : Appearance.ink(0.07)
        colBackgroundHover: primary ? Appearance.colors.colPrimaryHover : dim ? colBackground
            : Appearance.ink(0.13)
        colRipple: primary ? Appearance.colors.colPrimaryActive : dim ? "transparent" : Appearance.colors.colLayer3Active
        pointingHandCursor: !dim
        readonly property color fg: primary ? Appearance.colors.colOnPrimary : dim ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer3
        contentItem: Item { // The button sizes this; the words sit in its middle
            Row {
                id: fbRow
                anchors.centerIn: parent; spacing: 6
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: fb.symbol; iconSize: 17; color: fb.fg }
                StyledText { anchors.verticalCenter: parent.verticalCenter; text: fb.label; color: fb.fg; font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: Font.DemiBold }
            }
        }
    }

    // A tool or Proton switch, a card in its column: its word in front of %command%, switched by a click anywhere on
    // it. Its symbol in a disc, its name, its switch. On: the card tinted and the disc solid in its colour (the accent,
    // Proton's the second colour). The description (or, missing, how to get it) in its tooltip
    component ToolRow: GlassRow {
        id: tile
        property color colour: Appearance.colors.colPrimary
        property string tool
        property string iconName
        property string title
        property string description
        property string pkg: "" // A program to install (the tools); Proton's switches need none
        property string missing: pkg ? Translation.tr("Not installed: sudo dnf install %1").arg(pkg) : ""
        readonly property bool isOn: root.toolsOn[tool]
        readonly property bool available: pkg ? (root.info?.tools?.[tool] ?? false) : tool === "ntsync" ? (root.info?.ntsync ?? false) : true
        usable: available || isOn // Can always be switched off
        Layout.fillWidth: true
        implicitHeight: 44
        buttonRadius: 14
        colBackground: isOn ? ColorUtils.transparentize(colour, 0.82) : Appearance.ink(0.05)
        colBackgroundHover: !usable ? colBackground : isOn ? ColorUtils.transparentize(colour, 0.76) : Appearance.ink(0.09)
        onClicked: if (usable) root.toggle(tool)
        contentItem: RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
            spacing: 10
            Rectangle {
                implicitWidth: 28; implicitHeight: 28; radius: 14
                opacity: tile.usable ? 1 : Appearance.fadeOff
                color: tile.isOn ? tile.colour : Appearance.ink(0.07)
                Behavior on color { ColorAnimation { duration: 150 } }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: tile.iconName; iconSize: 16; fill: 1
                    color: tile.isOn ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                }
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: tile.title
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: tile.isOn ? Font.DemiBold : Font.Normal
                color: !tile.usable ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer3
            }
            StyledText { // That it can't be had
                visible: !tile.available
                text: Translation.tr("Not installed")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            StyledSwitch {
                checked: tile.isOn
                enabled: tile.usable
                activeColor: tile.colour
                scale: 0.85
                onClicked: root.toggle(tile.tool)
            }
        }
        HoverHandler { id: tileHover }
        StyledToolTip { text: tile.available ? tile.description : tile.missing; extraVisibleCondition: tileHover.hovered }
    }

    // A choice, a card in its column: its symbol in a disc, its name, the menu on the right
    component MenuRow: Rectangle {
        id: menuRow
        property string iconName
        property string label
        property alias options: rowMenu.options
        property alias value: rowMenu.value
        property alias fallbackText: rowMenu.fallbackText
        signal selected(var v)
        Layout.fillWidth: true
        implicitHeight: 44
        radius: 14
        color: Appearance.ink(menuHover.hovered ? 0.09 : 0.05)
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        HoverHandler { id: menuHover; cursorShape: Qt.PointingHandCursor }
        MenuCardArea { menu: rowMenu }
        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
            spacing: 10
            Rectangle {
                implicitWidth: 28; implicitHeight: 28; radius: 14
                color: Appearance.ink(0.07)
                MaterialSymbol { anchors.centerIn: parent; text: menuRow.iconName; iconSize: 16; fill: 1; color: Appearance.colors.colOnLayer3 }
            }
            StyledText { text: menuRow.label; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer3 }
            StyledComboBox {
                id: rowMenu
                Layout.fillWidth: true
                implicitHeight: 32
                minimumWidth: 0
                piece: true; bare: true; endAligned: true
                onSelected: v => menuRow.selected(v)
            }
        }
    }

    // A line of options typed into, in monospace, with a tip on hover if it has one. What it's on lights up for it
    // (`typing`). Enter saves, Esc closes. followWhileTyping: false for a box whose text comes back rewritten (gamescope's other flags, split
    // into words: a trailing space would go)
    component OptionBox: Item {
        id: box
        property string text
        property string placeholder
        property string tip: ""
        property bool followWhileTyping: true
        readonly property bool typing: field.activeFocus
        signal edited(string text)
        signal focusLost()
        function focusField() { field.forceActiveFocus(); field.selectAll(); }
        HoverHandler { id: boxHover }
        ToolbarTextField {
            id: field
            anchors.fill: parent
            topPadding: 0; bottomPadding: 0 // Centred, whatever the box's height
            leftPadding: 12 // In line with the menus' values
            colBackground: "transparent"
            font.family: Appearance.font.family.monospace
            font.pixelSize: Appearance.font.pixelSize.small
            placeholderText: box.placeholder
            onTextEdited: box.edited(text)
            onActiveFocusChanged: if (!activeFocus) box.focusLost()
            Binding on text { value: box.text; when: box.followWhileTyping || !field.activeFocus }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.saveNow(); event.accepted = true; }
                else if (event.key === Qt.Key_Escape) { root.closeRequested(); event.accepted = true; }
            }
        }
        StyledToolTip { text: box.tip; extraVisibleCondition: box.tip !== "" && boxHover.hovered && !field.activeFocus }
    }
}
