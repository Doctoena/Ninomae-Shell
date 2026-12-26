pragma Singleton
pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Gameplay clips: while a game runs, gpu-screen-recorder keeps the last N seconds in RAM (encoded on
 * the GPU, a few % of it), and the clip key (` by default, set in Settings → Captures; bound below) saves them to
 * ~/Videos/Clips/<game>/. Nothing runs outside games. scripts/clips/game_watch.py says which game is
 * running (however it was started: Steam, Lutris, or one added in the launcher) and its window, which is all that's
 * recorded (through the screen-sharing portal, its picker scripts/clips/share_picker.py choosing it), or the screen
 * where it is for a game with the crosshair on, so the crosshair's in its clips; scripts/clips/on_save.sh names the
 * file and notifies.
 */
Singleton {
    id: root
    function load() {} // Referenced from shell.qml so the singleton starts with the shell

    readonly property var options: Config.options.gameLauncher
    readonly property bool enabled: Config.ready && (options?.clipsEnabled ?? false) && available
    readonly property int seconds: options?.clipSeconds ?? 60
    readonly property bool withMic: options?.clipMic ?? true
    readonly property string clipsDir: Config.expandHome(options?.clipsFolder || "~/Videos/Clips")

    readonly property string keyCombo: options?.clipKey || "grave"
    readonly property string keyLabel: options?.clipKeyLabel || "`"

    property bool available: false // gpu-screen-recorder installed
    property string game: ""       // Name of the running game, "" when none
    property string gameId: ""     // Its launcher id (steam_<appid>, lutris_…, a custom one), "" when none or unknown
    property real gameStarted: 0   // When it was first seen running (ms), for the in-game overlay's play time
    // Whether the focused window is the game's own (the watcher's "focus" lines; for the crosshair).
    // focusKnown stays false if the watcher can't read Hyprland's events
    property bool gameFocused: false
    property bool focusKnown: false
    // For the "Clip saved" notification's picture (on_save.sh picks): its Steam app id (Steam's square icon)
    // and its cover art, else the film icon
    property string gameAppId: ""
    property string gameWindow: "" // Its biggest window's address: the clips record just that window (the portal)
    property var gameRect: [] // And where it is: [x, y, width, height]
    // With the crosshair on for the game, the clips record the screen where its window is, so the shell's crosshair
    // (and whatever else is over the game) is in them. Otherwise just the window
    readonly property bool recordScreen: gameRect.length === 4 && (Config.options.crosshair?.games ?? []).includes(gameId)
    readonly property string portalWindow: recordScreen ? "" : gameWindow // The window the portal records, if one
    readonly property string capture: recordScreen ? `region ${gameRect.join(" ")}` : gameWindow
    property string gameArt: ""
    readonly property bool recording: recorder.running

    Process {
        running: true
        command: ["sh", "-c", "command -v gpu-screen-recorder"]
        onExited: exitCode => root.available = exitCode === 0
    }

    // ── Which game is running ──
    Process {
        // For the clips, backing up to Immich, the crosshair while any game has it on (services/Crosshair.qml), and the in-game
        // overlay, which only opens over a game
        running: root.enabled || (Config.options.crosshair?.games?.length ?? 0) > 0 || Config.options.notifications.quietInGames || Config.options.power.performanceInGames
            || root.backsUp
            || (Config.ready && (Config.options.gameLauncher.overlayEnabled ?? true))
        // With the launcher's hand-added games, so their clips record too
        command: ["python3", "-I", Quickshell.shellPath("scripts/clips/game_watch.py"), `${GameLauncherService.cacheDir}/custom_games.json`]
        stdout: SplitParser {
            onRead: line => {
                const [kind, ...rest] = line.trim().split(" ");
                const key = rest.join(" ");
                if (kind === "focus") { root.gameFocused = key === "1"; root.focusKnown = true; return; }
                if (kind === "window") {
                    root.gameWindow = rest[0] ?? "";
                    root.gameRect = rest.length === 5 ? rest.slice(1).map(Number) : [];
                    return;
                }
                // Art first: a new game restarts the recorder on the name change, and it should start with both
                if (kind === "steam") {
                    const g = GameLauncherService.gamesById[`steam_${key}`];
                    root.gameAppId = key;
                    root.gameArt = g?.boxArt ?? "";
                    root.game = g?.name || `Steam game ${key}`;
                    root.gameId = `steam_${key}`;
                } else if (kind === "custom") {
                    const g = GameLauncherService.customGames.find(x => x.id === key);
                    const lib = GameLauncherService.gamesById[key];
                    root.gameAppId = "";
                    root.gameArt = GameLauncherService.customArt[key]?.boxArt ?? lib?.icon ?? "";
                    root.game = g?.name || "Game";
                    root.gameId = key;
                } else if (kind === "lutris") {
                    const g = GameLauncherService.games.find(x => x.name === key);
                    root.gameAppId = "";
                    root.gameArt = g?.boxArt ?? "";
                    root.game = key || "Game";
                    root.gameId = g?.id ?? "";
                } else {
                    root.game = "";
                    root.gameId = "";
                }
            }
        }
        onRunningChanged: if (!running) { root.game = ""; root.gameId = ""; root.gameWindow = ""; root.gameRect = []; root.gameFocused = false; root.focusKnown = false; }
    }

    // ── The replay buffer ──
    // Settings are read when it starts, so a change applies from the next game
    // Another game straight after one (the watcher saw no gap): a fresh recorder, so its clips get the new
    // name and folder, and the last game's moments aren't saved as this one's
    property bool _restarting: false
    onGameChanged: {
        Qt.callLater(root.noteSession); // Once its id is in too
        if (root.game === "") root.gameStarted = 0;
        else if (root.gameStarted === 0) root.gameStarted = Date.now();
        if (recorder.running) { _restarting = true; Qt.callLater(() => root._restarting = false); }
    }
    // Another game straight after one: its own play time (a rename below keeps the id, and the time)
    onGameIdChanged: {
        Qt.callLater(root.noteSession);
        if (root.gameId !== "") root.gameStarted = Date.now();
    }
    // Another window to record (the game's own after its launcher's): the recorder starts again on it. Its window
    // going away ends the portal's stream, and the recorder with it
    onCaptureChanged: if (root.game !== "") { _restarting = true; Qt.callLater(() => root._restarting = false); }
    property string _recordedWindow: "" // The window the recorder started on ("" for the monitor)
    // A Steam game seen before the launcher had read its games (the shell starting mid-game) got a
    // stand-in name: the real one once they're in, so its clips go in the right folder
    Connections {
        target: GameLauncherService
        function onGamesChanged() {
            if (root.gameAppId === "" || root.game !== `Steam game ${root.gameAppId}`) return;
            const g = GameLauncherService.gamesById[`steam_${root.gameAppId}`];
            if (!g?.name) return;
            root.gameArt = g.boxArt ?? "";
            root.game = g.name;
        }
    }
    // Bitrate for the size recorded: the game's window, else the screen
    readonly property int bitrateKbps: FrameRates.clipKbps(gameRect[2] ?? Hyprland.focusedMonitor?.width ?? 1920,
        gameRect[3] ?? Hyprland.focusedMonitor?.height ?? 1080)
    Process {
        id: recorder
        running: root.enabled && root.game !== "" && !root._restarting
        command: [
            // The folder first; exec, so the save signal reaches the recorder itself. With the game's window, a note
            // for the portal's picker (scripts/clips/share_picker.py) to pick it: only that window is recorded, not
            // what's over it, and it's followed when it moves. Without one, the monitor in focus
            "sh", "-c", '[ -n "$CLIP_WINDOW" ] && printf "%s %s" "$CLIP_WINDOW" "$(date +%s)" > "$XDG_RUNTIME_DIR/ninomae-clip-window"; '
                + 'mkdir -p -- "$1" && shift && exec gpu-screen-recorder "$@"', "clip-recorder", root.clipsDir,
            ...(root.recordScreen ? ["-w", "region", "-region", `${root.gameRect[2]}x${root.gameRect[3]}+${root.gameRect[0]}+${root.gameRect[1]}`]
                : root.portalWindow !== "" ? ["-w", "portal", "-restore-portal-session", "no"]
                : ["-w", Hyprland.focusedMonitor?.name || "screen"]),
            "-f", "60",
            // HEVC: sharper than h264 at the same size, and records ultrawides at full width (h264
            // stops at 4096 px). Discord's in-chat player may not play it
            "-c", "mp4", "-k", "hevc", "-ac", "aac",
            "-bm", "cbr", "-q", String(root.bitrateKbps),
            "-a", root.withMic ? "default_output|default_input" : "default_output", // One mixed track
            "-r", String(root.seconds),
            "-o", root.clipsDir,
            "-sc", Quickshell.shellPath("scripts/clips/on_save.sh"),
        ]
        environment: ({ CLIP_WINDOW: root.portalWindow, CLIP_GAME: root.game, CLIPS_DIR: root.clipsDir, CLIP_SECONDS: String(root.seconds),
                        CLIP_APPID: root.gameAppId, CLIP_ART: root.gameArt, CLIP_HINT: root.hintFile })
        stderr: StdioCollector { id: recorderErrors }
        onStarted: root._recordedWindow = root.portalWindow
        onExited: (exitCode, exitStatus) => {
            // Stopped on purpose, the game having quit, leaves no game; still one means it failed
            if (exitCode === 0 || !root.enabled || root.game === "") return;
            failCheck.exitCode = exitCode;
            failCheck.restart();
        }
    }
    Timer { // A window recorded going away ends its stream too (the game's own replacing its launcher's, or the game
        // closing): the watcher says so within a second or two. Only a recorder that stopped with its window still
        // the game's, and the game still on, failed
        id: failCheck
        property int exitCode: 0
        interval: 2500
        onTriggered: {
            if (recorder.running || !root.enabled || root.game === "") return;
            if (root._recordedWindow !== "" && root._recordedWindow !== root.gameWindow) return;
            console.warn("[GameClips] gpu-screen-recorder exited", exitCode, ":", recorderErrors.text.trim().split("\n").slice(-3).join(" | "));
            Quickshell.execDetached(["notify-send", "-a", "Clips", "-i", "dialog-warning",
                "Clip recorder stopped", `It couldn't keep recording ${root.game}, so clips won't save until the next game.`]);
        }
    }

    // ── Back up to Immich when a game's quit (Settings → Captures) ──
    // What was taken since it started: its new screenshots and clips, into its album
    readonly property bool backsUp: Config.ready && (options?.immichAuto ?? false) && (options?.immichEnabled ?? false)
    PersistentProperties { // Kept over a reload of the shell mid-game
        id: played
        reloadableId: "gamePlayed"
        property var session: null // { key, id, name, appId, since (s) }
    }
    function noteSession() {
        const key = root.game === "" ? "" : root.gameId || root.game;
        const last = played.session;
        if (last && last.key !== key) {
            if (root.backsUp) backupJob.createObject(root, { session: last });
            played.session = null;
        }
        if (key !== "") played.session = { key: key, id: root.gameId, name: root.game, appId: root.gameAppId,
            since: played.session?.since ?? Math.floor(Date.now() / 1000) };
    }
    Component { // One for each game quit, so one straight after another doesn't drop the first's
        id: backupJob
        Scope {
            id: job
            required property var session
            readonly property var entry: GameLauncherService.gamesById[session.id]
            Component.onCompleted: KeyringStorage.fetchKeyringData() // The address and key may be new: Settings is its own process
            Timer { running: true; interval: 8000; onTriggered: finder.running = true } // A clip saved as it closed gets there first
            Process {
                id: finder
                command: ["bash", "-c", `python3 -I "$1" "\${@:4}" | awk -F '\\t' -v since="$2" 'NR > 1 && $1 >= since { print $4 }'
                    find "$3" -maxdepth 1 -type f -name '*.mp4' -newermt "@$2" 2>/dev/null; :`, "new-captures",
                    Quickshell.shellPath("scripts/game-launcher/find_screenshots.py"), String(job.session.since), root.folderFor(job.session.name),
                    job.session.appId, job.entry?.gameDir ?? "", job.entry?.flatpakId ?? "", job.session.name]
                stdout: StdioCollector {
                    onStreamFinished: {
                        GameLauncherService.uploadToImmich(text.split("\n").filter(f => f !== ""), job.entry?.name || job.session.name, true);
                        job.destroy();
                    }
                }
            }
        }
    }

    // ── Trim (the Clips page asks; scripts/clips/export_clip.py makes it) ──
    // Here rather than in the page, so closing the launcher doesn't stop one halfway
    property string exportKind: "" // "trim" while one is being made
    property real exportProgress: 0
    property bool pageOpen: false // A Clips page is showing (it says how it went; otherwise a notification does)
    signal exportFinished(string kind, bool ok, string message, string path, real bytes)
    function exportClip(kind, path, start, end) {
        if (exporter.running) return;
        root.exportKind = kind;
        root.exportProgress = 0;
        exporter._result = null;
        exporter.command = ["python3", "-I", Quickshell.shellPath("scripts/clips/export_clip.py"), kind, path,
                            start.toFixed(3), end.toFixed(3)];
        exporter.running = true;
    }
    Process {
        id: exporter
        property var _result: null
        stdout: SplitParser {
            onRead: line => {
                const [word, ...rest] = line.split(" ");
                if (word === "progress") root.exportProgress = parseFloat(rest[0]) || 0;
                else if (word === "done") exporter._result = { ok: true, message: "", bytes: parseInt(rest[0]), path: rest.slice(1).join(" ") };
                else if (word === "error") exporter._result = { ok: false, message: rest.join(" "), bytes: 0, path: "" };
            }
        }
        onExited: (exitCode, exitStatus) => {
            const kind = root.exportKind, r = exporter._result ?? { ok: false, message: Translation.tr("It stopped before finishing"), bytes: 0, path: "" };
            root.exportKind = "";
            root.exportFinished(kind, r.ok, r.message, r.path, r.bytes);
            if (root.pageOpen) return;
            Quickshell.execDetached(["notify-send", "-a", "Clips", "-i", r.ok ? "video-x-generic" : "dialog-warning",
                r.ok ? "Trim saved" : "Couldn't save the trim", r.ok ? "Saved as a new clip" : r.message]);
        }
    }

    // The folder a game's clips go in: its name made safe as a folder name, the same way
    // scripts/clips/on_save.sh does it (no control characters or slashes, no dots or spaces at the ends)
    function folderFor(name) { return `${root.clipsDir}/${safeName(name)}`; }
    // A game's name as a folder name: its clips' here, its screenshots' (find_screenshots.py shell_folder)
    function safeName(name) {
        return (name ?? "").replace(/[\x00-\x1f]/g, "").replace(/\//g, "-").replace(/^[. ]*/, "").replace(/[. ]*$/, "") || "Game";
    }
    // A second press within a few seconds is ignored: it would save the same moments again as another
    // clip (twice in a second on 10-27, ~96 MB of the same footage)
    readonly property int saveCooldown: 5000 // ms
    property real _lastSave: 0
    function save() {
        if (!recorder.running) return;
        const now = Date.now();
        if (now - _lastSave < saveCooldown) return;
        _lastSave = now;
        // Saved from the in-game overlay (or just after closing it): the clip's last seconds show the overlay,
        // so its thumbnail is taken from before it opened. on_save.sh puts this hint on the clip, list_clips.py reads it.
        // Written, then SIGUSR1 (save the replay; on_save.sh moves it and notifies), so it's there first
        const overlayRecent = GlobalStates.gameOverlayOpen || now - _overlayClosed < 2500;
        const before = overlayRecent && _overlayOpened > 0 ? (now - _overlayOpened) / 1000 + 0.5 : 0;
        const pid = recorder.processId;
        if (!pid) { recorder.signal(10); return; }
        Quickshell.execDetached(["sh", "-c", (before > 0 ? 'printf "%s %s" "$2" "$3" > "$1"' : 'rm -f -- "$1"') + '; kill -USR1 "$4"',
                                 "clip-save", root.hintFile, String(Math.floor(now / 1000)), before.toFixed(2), String(pid)]);
    }
    // When the in-game overlay last opened and closed (ms), for the hint above
    property real _overlayOpened: 0
    property real _overlayClosed: 0
    readonly property string hintFile: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/ninomae-clip-thumb-hint`
    Connections {
        target: GlobalStates
        function onGameOverlayOpenChanged() {
            if (GlobalStates.gameOverlayOpen) root._overlayOpened = Date.now();
            else root._overlayClosed = Date.now();
        }
    }

    // ── The save key ──
    // Bound by hypr/hyprland/keybinds.lua from a file written here (a Lua chunk returning the key, "" with
    // clips off); when it changes, Hyprland reloads its config, which builds every bind afresh. Never bound
    // or unbound at runtime with hyprctl eval: removing a bind that way crashed Hyprland (0.56.2)
    readonly property string keyFile: `${Directories.state}/user/clip_key.lua`.replace(/^file:\/\//, "")
    readonly property string _keyLua: `return ${JSON.stringify(Config.ready && (options?.clipsEnabled ?? false) ? root.keyCombo : "")}\n`
    function applyKey() {
        if (!Config.ready) return;
        // Only when it differs (the shell starting writes nothing new, so Hyprland isn't reloaded for nothing)
        Quickshell.execDetached(["sh", "-c", '[ "$(cat -- "$1" 2>/dev/null)" = "$(printf "%s" "$2" | head -c -1)" ] && exit 0; '
            + 'mkdir -p -- "$(dirname -- "$1")" && printf "%s" "$2" > "$1" && hyprctl reload >/dev/null', "clip-key", root.keyFile, root._keyLua]);
    }
    on_KeyLuaChanged: keyDebounce.restart()
    Timer { id: keyDebounce; interval: 300; onTriggered: root.applyKey() }
    Component.onCompleted: keyDebounce.restart()

    GlobalShortcut {
        name: "clipSave"
        description: "Saves the last seconds of gameplay while a game runs"
        onPressed: root.save()
    }
    // F12 (config/hypr/hyprland/keybinds.lua, passed on to the game too): a screenshot of the running game, Steam's
    // too (the shell's Steam plugin turns Steam's own key off). Saved with the game's screenshots
    // (game_screenshot.sh), so it's on its page's Captures
    GlobalShortcut {
        name: "gameScreenshot"
        description: "Takes a screenshot of the running game"
        onPressed: {
            if (root.game === "") return;
            const g = GameLauncherService.gamesById[root.gameId];
            Quickshell.execDetached([Quickshell.shellPath("scripts/game-launcher/game_screenshot.sh"),
                Hyprland.focusedMonitor?.name ?? "", root.game, root.gameAppId, g?.gameDir ?? "", g?.flatpakId ?? ""]);
        }
    }
    IpcHandler {
        target: "clips"
        function save(): void { root.save(); }
        function status(): string { return root.recording ? `recording ${root.game} (${root.seconds}s)` : root.enabled ? "waiting for a game" : "off"; }
    }
}
