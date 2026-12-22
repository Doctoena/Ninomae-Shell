pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import qs.services

/**
 * The screen recorder (Super+Shift+R, modules/screenRecorder): gpu-screen-recorder films the screen, one window (through
 * the portal, its picker scripts/clips/share_picker.py choosing it, so it's followed when it moves and nothing over it
 * shows) or a box, with the sound chosen in the window. A count first, on the bar's capsule (modules/bar/RecordingIndicator),
 * then the time and a sound level line there. Saved, a notification (Play, Copy, Trim, Show in folder).
 * IPC: `qs -c Ninomae ipc call recorder open|toggle|stop|pause|screen|dismiss|trim <file>` (screen: the screen in focus at
 * once, without the window. trim: the window open on that recording, trimming it)
 */
Singleton {
    id: root
    // idle, counting (the count before it starts), recording, saved (a moment: the capsule says so, then closes)
    property string state: "idle"
    readonly property bool busy: state === "counting" || state === "recording"
    property bool paused: false
    property int count: 0
    property bool cardOpen: false // The window (what and sound, the recordings)
    property string picking: "" // "area" or "window" while you pick on the screen, else ""

    // What's recorded: "screen", "window" or "area", where, and the sound: "none", "output", "both" (and the mic), "app"
    property string kind: "screen"
    property string monitor: ""
    property string window: "" // Its address
    property rect area: Qt.rect(0, 0, 0, 0) // In the layout's points, across all monitors
    property var lastAreas: ({}) // Monitor name → the box last used there (until the shell restarts)
    property string file: ""
    property var saved: null // { file, seconds, bytes, thumb, kind }

    readonly property var options: Config.options.recorder
    readonly property string folder: Config.expandHome(options.folder || "~/Videos/Recordings")

    // The time: while it runs (not while paused)
    property real startedAt: 0
    property real pausedAt: 0
    property real pausedFor: 0
    property int seconds: 0
    function clock(s) { return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`; }
    function size(bytes) { return bytes >= 1e9 ? `${(bytes / 1e9).toFixed(1)} GB` : `${Math.max(1, Math.round(bytes / 1e6))} MB`; }

    // ── Opening and picking ──
    readonly property string windowTitle: "Screen recorder" // The window rule in window-rules.default.json matches this
    function open() { // Already open: brought forward
        if (busy) return;
        if (cardOpen) Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.focus({ window = "title:^${root.windowTitle}$" })`]);
        root.cardOpen = true;
    }
    function toggle() {
        if (busy) stop();
        else if (cardOpen || picking !== "") { cardOpen = false; picking = ""; }
        else open();
    }
    // From the window: the screen starts at once, the others are picked on the screen first
    function choose() {
        root.cardOpen = false;
        root.monitor = Hyprland.focusedMonitor?.name ?? "";
        if (options.kind === "screen") begin("screen");
        else root.picking = options.kind;
    }
    function pickedArea(monitorName, box) {
        const m = Hyprland.monitors.values.find(mon => mon.name === monitorName);
        const w = Math.max(2, Math.floor(box.width / 2) * 2), h = Math.max(2, Math.floor(box.height / 2) * 2); // Even sizes
        root.lastAreas = Object.assign({}, root.lastAreas, { [monitorName]: Qt.rect(box.x, box.y, box.width, box.height) });
        root.monitor = monitorName;
        root.area = Qt.rect(Math.round((m?.x ?? 0) + box.x), Math.round((m?.y ?? 0) + box.y), w, h);
        root.picking = "";
        begin("area");
    }
    function pickedWindow(address) {
        root.window = address;
        root.picking = "";
        begin("window");
    }
    function recordScreen() { // Without the window, with its sound
        if (busy) return;
        root.cardOpen = false;
        root.picking = "";
        root.monitor = Hyprland.focusedMonitor?.name ?? "";
        begin("screen");
    }
    function cancelPick() { root.picking = ""; }

    // ── Frame rates: the usual ones up to the fastest screen's, and that one if it's not among them (75…) ──
    readonly property int screenRate: Math.round(Math.max(60, ...HyprlandData.monitors.filter(m => !m.disabled).map(m => m.refreshRate ?? 0)))
    readonly property var frameRates: {
        const rates = [24, 30, 60, 90, 120, 144, 165, 240, 360].filter(r => r <= screenRate);
        if (!rates.includes(screenRate)) rates.push(screenRate);
        return rates.map(r => ({ displayName: Translation.tr("%1 fps").arg(r), value: r }));
    }
    function fpsLine(fps) { // What a frame rate is good for, under its name
        return fps <= 30 ? Translation.tr("Smallest files, fine for slides and how-tos")
            : fps <= 60 ? Translation.tr("Smooth for most videos, plays well everywhere")
            : fps < screenRate ? Translation.tr("For fast games. Bigger files, some apps play it at 60")
            : Translation.tr("As smooth as your screen. The biggest files");
    }

    // ── Recording ──
    // The recorder takes from a fifth of a second to two (cold) before its first frame, so it starts during the count:
    // paused at its first frame, and let go as the count ends, so the recording starts right then. It starts a moment
    // after Start all the same: the window or the picker has to be gone from the screen first
    property bool warm: false // Its first frame is written
    property bool countDone: false
    property bool prerolled: false // Paused at its first frame, waiting for the count
    property bool cancelled: false // Stopped during the count: its file goes
    function begin(kind) {
        if (recorder.running) return; // A cancelled one still closing
        root.kind = kind;
        root.saved = null;
        root.count = Math.max(0, options.countdown);
        root.warm = false;
        root.countDone = false;
        root.prerolled = false;
        root.cancelled = false;
        root.state = "counting";
        launchTimer.restart();
        if (root.count > 0) countTimer.restart();
    }
    function cancel() {
        if (state !== "counting") return;
        countTimer.stop();
        launchTimer.stop();
        if (recorder.running) {
            root.cancelled = true;
            recorder.signal(2);
        }
        root.state = "idle";
    }
    function stop() {
        if (state === "counting") cancel();
        else if (state === "recording") recorder.signal(2); // SIGINT: it finishes the file
    }
    function togglePause() {
        if (state !== "recording") return;
        recorder.signal(12); // SIGUSR2 pauses and resumes
        if (paused) pausedFor += Date.now() - pausedAt;
        else pausedAt = Date.now();
        paused = !paused;
    }
    Timer {
        id: countTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.count > 1) { root.count -= 1; return; }
            stop();
            root.count = 0;
            root.countDone = true;
            root.goLive();
        }
    }
    Timer {
        id: launchTimer
        interval: 300
        onTriggered: {
            if (root.count === 0) root.countDone = true;
            root.launch();
        }
    }
    // Both its first frame and the end of the count: recording (let go if it was paused waiting)
    function goLive() {
        if (state !== "counting" || !warm || !countDone) return;
        if (prerolled) recorder.signal(12);
        prerolled = false;
        root.paused = false;
        root.pausedFor = 0;
        root.seconds = 0;
        root.startedAt = Date.now();
        root.state = "recording";
    }

    function launch() {
        const m = Hyprland.monitors.values.find(mon => mon.name === root.monitor) ?? Hyprland.focusedMonitor;
        // H.264 plays everywhere (Discord's player too), but stops at 4096 px wide: wider screens (an ultrawide) in HEVC
        const wide = Math.max(m?.width ?? 0, root.kind === "area" ? root.area.width * (m?.scale ?? 1) : 0) > 4096;
        const sound = options.sound;
        const audio = sound === "none" ? [] : sound === "both" ? ["-a", "default_output|default_input"]
            : sound === "app" && options.app !== "" ? ["-a", `app:${options.app}`] : ["-a", "default_output"];
        root.file = `${root.folder}/Recording ${Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss")}.mp4`;
        recorder.command = [
            // The folder first; exec, so the signals reach the recorder itself. A window: the note for the portal's
            // picker, which answers with it (no dialog)
            "sh", "-c", '[ -n "$REC_WINDOW" ] && printf "%s %s" "$REC_WINDOW" "$(date +%s)" > "$XDG_RUNTIME_DIR/ninomae-clip-window"; '
                + 'mkdir -p -- "$1" && shift && exec gpu-screen-recorder "$@"', "screen-recorder", root.folder,
            ...(root.kind === "window" ? ["-w", "portal", "-restore-portal-session", "no"]
                : root.kind === "area" ? ["-w", "region", "-region", `${root.area.width}x${root.area.height}+${root.area.x}+${root.area.y}`]
                : ["-w", m?.name || "screen"]),
            "-f", String(options.fps), "-c", "mp4", "-k", wide ? "hevc" : "h264", "-ac", "aac", "-q", "very_high",
            "-cursor", options.cursor ? "yes" : "no", ...audio,
            "-write-first-frame-ts", "yes", // "<file>.ts" once the first frame is written: it's started
            "-o", root.file
        ];
        recorder.environment = { REC_WINDOW: root.kind === "window" ? root.window : "" };
        recorder.running = true;
        firstFrame.running = true;
    }
    Process { // Waits for the recorder's first frame (its .ts note), then deletes the note
        id: firstFrame
        command: ["sh", "-c", 'for _ in $(seq 400); do [ -e "$1.ts" ] && { rm -f -- "$1.ts"; exit 0; }; sleep 0.025; done; exit 1',
            "first-frame", root.file]
        onExited: exitCode => {
            if (exitCode !== 0 || !recorder.running || root.state !== "counting") return;
            root.warm = true;
            if (!root.countDone) {
                recorder.signal(12); // Paused until the count ends
                root.prerolled = true;
            } else root.goLive();
        }
    }
    Process {
        id: recorder
        stderr: StdioCollector { id: errors }
        onExited: (exitCode, exitStatus) => {
            firstFrame.running = false;
            root.paused = false;
            Quickshell.execDetached(["rm", "-f", "--", `${root.file}.ts`]);
            if (root.cancelled) { // Stopped during the count: nothing to keep
                root.cancelled = false;
                Quickshell.execDetached(["rm", "-f", "--", root.file]);
                return;
            }
            probe.why = errors.text.trim().split("\n").filter(l => l).slice(-1)[0] || `gpu-screen-recorder stopped (${exitCode})`;
            probe.running = true;
        }
    }
    Process { // What was saved: its length, size and first frame, for the notification
        id: probe
        property string why // Nothing saved: why, for the notification
        command: ["sh", "-c", `
            [ -s "$1" ] || exit 1
            thumb="\${XDG_CACHE_HOME:-$HOME/.cache}/ninomae-recordings/$(basename "$1" .mp4).jpg"
            mkdir -p "$(dirname "$thumb")"
            ffmpeg -v error -y -ss 0.3 -i "$1" -frames:v 1 -vf scale=640:-2 "$thumb" 2>/dev/null
            printf '%s\\n%s\\n%s\\n' "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$1")" "$(stat -c %s "$1")" "$thumb"`,
            "probe", root.file]
        stdout: StdioCollector { id: probeOut }
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.state = "idle";
                Quickshell.execDetached(["notify-send", "-a", "Screen recorder", "-u", "critical", "-i", "dialog-error",
                    Translation.tr("Recording failed"), probe.why]);
                return;
            }
            const [duration, bytes, thumb] = probeOut.text.trim().split("\n");
            root.saved = { file: root.file, seconds: Math.round(parseFloat(duration) || root.seconds), bytes: parseInt(bytes) || 0,
                thumb: thumb ?? "", kind: root.kind };
            root.state = "saved";
        }
    }
    Timer { // The time on the capsule: a tick a second
        interval: 1000
        repeat: true
        running: root.state === "recording" && !root.paused
        onTriggered: root.seconds = Math.max(0, Math.floor((Date.now() - root.startedAt - root.pausedFor) / 1000))
    }

    // ── Saved, and the recordings (the window's list): what's done to one, by its path (the saved one without) ──
    function dismiss() { if (state === "saved") { root.state = "idle"; root.saved = null; } }
    function play(path) {
        const f = path ?? saved?.file;
        if (f) Quickshell.execDetached(["xdg-open", f]);
    }
    function show(path) { // Selected in the file manager where it can, else its folder
        const f = path ?? saved?.file;
        if (!f) return;
        Quickshell.execDetached(["sh", "-c", 'gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 '
            + '--method org.freedesktop.FileManager1.ShowItems "[\'file://$1\']" "" >/dev/null 2>&1 || xdg-open "$(dirname -- "$1")"', "show", f]);
    }
    function openFolder() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p -- "$1" && xdg-open "$1"', "folder", root.folder]);
    }
    function copy(path) { // As a file, like a clip: pasting into a chat sends the video
        const f = path ?? saved?.file;
        if (f) Quickshell.execDetached(["sh", "-c", 'printf "file://%s\\r\\n" "$1" | wl-copy -t text/uri-list', "copy", f]);
    }
    function trash(path) {
        const f = path ?? saved?.file;
        if (!f) return;
        Quickshell.execDetached(["gio", "trash", "--", f]);
        if (f === saved?.file) dismiss();
        refreshSoon.restart();
    }
    // A part of one as a new file beside it ("… (trim).mp4", scripts/clips/export_clip.py)
    property real trimProgress: -1 // 0–1 while one is made
    function trim(path, startS, endS) {
        const f = path ?? saved?.file;
        if (!f || trimmer.running) return;
        trimProgress = 0;
        trimmer.command = ["python3", "-I", Quickshell.shellPath("scripts/clips/export_clip.py"), "trim", f, String(startS), String(endS)];
        trimmer.running = true;
    }
    Process {
        id: trimmer
        stdout: SplitParser {
            onRead: line => {
                const [what, ...rest] = line.split(" ");
                if (what === "progress") root.trimProgress = parseFloat(rest[0]) || 0;
                else if (what === "done") {
                    root.trimProgress = -1;
                    root.refresh();
                } else if (what === "error") {
                    root.trimProgress = -1;
                    Quickshell.execDetached(["notify-send", "-a", "Screen recorder", "-i", "dialog-error", Translation.tr("Couldn't trim it"), rest.join(" ")]);
                }
            }
        }
    }

    // The recordings in the folder, newest first: [{ file, name, modified (ms), seconds, bytes, thumb }]. The clips' lister
    // (scripts/clips/list_clips.py), its details and thumbnails kept in a cache of their own. While the window's open
    property var recordings: []
    readonly property real recordingsBytes: recordings.reduce((sum, r) => sum + r.bytes, 0)
    function refresh() { if (cardOpen) { lister.running = false; lister.running = true; } }
    onCardOpenChanged: { refresh(); if (!cardOpen) trimFile = ""; }
    Timer { id: refreshSoon; interval: 400; onTriggered: root.refresh() } // After the Trash has it
    Process {
        id: lister
        command: ["python3", "-I", Quickshell.shellPath("scripts/clips/list_clips.py"), root.folder,
            `${Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"}/ninomae-recordings/list`]
        stdout: StdioCollector {
            onStreamFinished: root.recordings = text.trim().split("\n").filter(l => l !== "").map(l => {
                const [modified, seconds, , , bytes, thumb, ...path] = l.split("\t");
                const file = path.join("\t");
                return { file: file, name: file.split("/").pop().replace(/\.[^.]+$/, ""), modified: parseFloat(modified) * 1000,
                    seconds: Math.round(parseFloat(seconds) || 0), bytes: parseInt(bytes) || 0, thumb: thumb };
            })
        }
    }

    // ── Hold notifications: no pop-ups while it records (Notifications.held, apart from do not disturb, which it leaves
    // alone: a reload mid-recording used to leave do not disturb on) ──
    Binding {
        target: Notifications
        property: "held"
        value: root.busy && root.options.holdNotifications // From the count: one on screen as it starts would be in it
    }
    onStateChanged: if (state === "saved") { refresh(); notifySaved(); }

    // Saved: a notification with its first frame, Play, Copy (as a file, to paste in a chat), Trim (the window, trimming
    // it) and Show in folder. It waits for
    // a click, so it goes off on its own. Sent once notifications are back on (held while recording)
    function notifySaved() {
        const what = { window: Translation.tr("Window"), area: Translation.tr("Area") }[saved?.kind] ?? Translation.tr("Screen");
        Quickshell.execDetached(["setsid", "-f", "bash", "-c", `
            action=$(notify-send -a "Screen recorder" -i "$4" --action=play="$5" --action=copy="$8" --action=trim="$6" --action=show="$7" "$1" "$2" 2>/dev/null)
            case "$action" in
                play) xdg-open "$3" ;;
                copy) printf "file://%s\r\n" "$3" | wl-copy -t text/uri-list ;;
                trim) qs -c Ninomae ipc call recorder trim "$3" ;;
                show) gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 \
                        --method org.freedesktop.FileManager1.ShowItems "['file://$3']" "" >/dev/null 2>&1 || xdg-open "$(dirname -- "$3")" ;;
            esac`, "recording-notify",
            Translation.tr("Recording saved"), [what, clock(saved?.seconds ?? 0), size(saved?.bytes ?? 0)].join(" · "),
            saved?.file ?? "", saved?.thumb || "video-x-generic", Translation.tr("Play"), Translation.tr("Trim"), Translation.tr("Show in folder"), Translation.tr("Copy")]);
    }
    // The window open on one, trimming it (the notification's Trim)
    property string trimFile: ""
    function openTrim(path) {
        trimFile = path;
        if (cardOpen) refresh(); else open();
    }

    // ── The window's live levels: what plays, and your mic, on their sound rows (the last few moments each) ──
    property list<real> outLevels: [0, 0, 0, 0, 0]
    property list<real> micLevels: [0, 0, 0, 0, 0]
    property real outPeak: 0
    property real micPeak: 0
    function db(peak) { return peak > 0 ? Math.max(0, Math.min(1, (20 * Math.log10(peak) + 50) / 50)) : 0; } // -50 dB … 0
    PwNodePeakMonitor {
        enabled: root.cardOpen
        node: Audio.sink
        onPeakChanged: root.outPeak = Math.max(root.outPeak, peak)
    }
    PwNodePeakMonitor {
        enabled: root.cardOpen && !(Audio.source?.audio?.muted ?? true)
        node: Audio.source
        onPeakChanged: root.micPeak = Math.max(root.micPeak, peak)
    }
    Timer {
        interval: 100
        repeat: true
        running: root.cardOpen
        onTriggered: {
            root.outLevels = [...root.outLevels.slice(1), root.db(root.outPeak)];
            root.micLevels = [...root.micLevels.slice(1), root.db(root.micPeak)];
            root.outPeak = 0;
            root.micPeak = 0;
        }
    }

    // ── The sound level line: the loudest of the last moments, ten times a second (not at the peaks' own rate: each
    // change redraws the bar) ──
    property list<real> levels: [0, 0, 0, 0, 0, 0, 0, 0]
    // The sound recorded: what plays (one app's is part of it), and with "both" your mic too, so you see it hears you
    readonly property bool levelShown: state === "recording" && !paused && options.sound !== "none"
    property real loudest: 0
    PwNodePeakMonitor {
        enabled: root.levelShown
        node: Audio.sink
        onPeakChanged: root.loudest = Math.max(root.loudest, peak)
    }
    PwNodePeakMonitor {
        enabled: root.levelShown && root.options.sound === "both"
        node: Audio.source
        onPeakChanged: root.loudest = Math.max(root.loudest, peak)
    }
    Timer {
        interval: 100
        repeat: true
        running: root.levelShown
        onTriggered: {
            root.levels = [...root.levels.slice(1), root.db(root.loudest)];
            root.loudest = 0;
        }
        onRunningChanged: if (!running) root.levels = [0, 0, 0, 0, 0, 0, 0, 0]
    }

    // The apps playing sound now, for "One app": the names gpu-screen-recorder knows them by
    property list<string> apps: []
    function listApps() { if (!appLister.running) appLister.running = true; }
    Process {
        id: appLister
        command: ["gpu-screen-recorder", "--list-application-audio"]
        stdout: StdioCollector {
            onStreamFinished: root.apps = text.trim().split("\n").filter((a, i, all) => a !== "" && all.indexOf(a) === i)
        }
    }
}
