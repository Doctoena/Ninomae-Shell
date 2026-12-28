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
 * then the time and a sound level line there. Saved, a notification (Play, Copy, Edit, Show in folder).
 * Made with the window by services/ScreenRecorder.qml (the shortcut and IPC) when it's wanted, and gone once `inUse` is
 * over: nothing of it is loaded in between.
 */
Scope {
    id: root
    // Something to stay loaded for: the window, a pick, a recording (and its file being finished) or a copy being saved
    readonly property bool inUse: cardOpen || picking !== "" || state !== "idle" || running || launcher.running
        || probe.running || exporter.running || adopter.running
    // idle, counting (the count before it starts), recording, saved (a moment: the capsule says so, then closes)
    property string state: "idle"
    readonly property bool busy: state === "counting" || state === "recording"
    property bool paused: false
    property int count: 0
    property bool cardOpen: false // The window (what and sound, the recordings)
    property string picking: "" // "area" or "window" while you pick on the screen, else ""

    // What's recorded: "screen", "window" or "area", where, and the sound (options.sound: "none", "output", "app", "allbut" that app; options.mic: your mic too)
    property string kind: "screen"
    property string monitor: ""
    property string window: "" // Its address
    property rect area: Qt.rect(0, 0, 0, 0) // In the layout's points, across all monitors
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
    // A path as a link, for the clipboard and the file manager: spaces, # and quotes escaped
    function uri(path) { return "file://" + path.split("/").map(p => encodeURIComponent(p).replace(/'/g, "%27")).join("/"); }
    function size(bytes) { return bytes >= 1e9 ? `${(bytes / 1e9).toFixed(1)} GB` : `${Math.max(1, Math.round(bytes / 1e6))} MB`; }

    // "Today 21:09", "Yesterday", "Dec 13", as the clock writes them
    function when(ms) {
        const d = new Date(ms), now = new Date();
        const days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000);
        return days === 0 ? Translation.tr("Today %1").arg(Qt.locale().toString(d, DateTime.timeFormat)) : days === 1 ? Translation.tr("Yesterday")
            : Qt.formatDate(d, (DateTime.monthFirst ? "MMM d" : "d MMM") + (days < 300 ? "" : " yyyy"));
    }
    // One named by the recorder ("Recording 2026-12-21 21-38-20"): just "Recording" (its time is on the line below), or `auto`
    function shownName(name, auto) { return name.replace(/^Recording \d{4}-\d\d-\d\d \d\d-\d\d-\d\d/, auto ?? Translation.tr("Recording")); }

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
    // The area recorded last on the screen in focus (null: none, or the screen's another size now), and its size in pixels
    readonly property var lastArea: {
        const name = Hyprland.focusedMonitor?.name ?? "", box = ScreenRecorder.lastArea(name);
        const s = Quickshell.screens.find(s => s.name === name);
        return box && s && box.x + box.width <= s.width && box.y + box.height <= s.height ? box : null;
    }
    readonly property string lastAreaSize: {
        const scale = Hyprland.focusedMonitor?.scale ?? 1;
        return lastArea ? `${Math.round(lastArea.width * scale)} × ${Math.round(lastArea.height * scale)}` : "";
    }
    // From the window: the screen or the last area starts at once, a window or a new area (`draw`) is picked on the screen first
    function choose(draw) {
        const again = options.kind === "area" && !draw ? root.lastArea : null;
        root.cardOpen = false;
        root.monitor = Hyprland.focusedMonitor?.name ?? "";
        if (options.kind === "screen") begin("screen");
        else if (again) pickedArea(root.monitor, again);
        else root.picking = options.kind;
    }
    function pickedArea(monitorName, box) {
        const m = Hyprland.monitors.values.find(mon => mon.name === monitorName);
        const w = Math.max(2, Math.floor(box.width / 2) * 2), h = Math.max(2, Math.floor(box.height / 2) * 2); // Even sizes
        ScreenRecorder.keepArea(monitorName, box);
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

    // ── Recording ──
    // The recorder takes from a fifth of a second to two (cold) before its first frame, so it starts during the count:
    // paused at its first frame, and let go as the count ends, so the recording starts right then. It starts a moment
    // after Start all the same: the window or the picker has to be gone from the screen first
    property bool warm: false // Its first frame is written
    property bool countDone: false
    property bool prerolled: false // Paused at its first frame, waiting for the count
    property bool cancelled: false // Stopped during the count: its file goes
    function begin(kind) {
        if (root.running || launcher.running) return; // A cancelled one still closing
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
        if (root.running || launcher.running) {
            root.cancelled = true;
            root.sig(2); // Still starting: sent once it has (launcher)
        }
        root.state = "idle";
    }
    function stop() {
        if (state === "counting") cancel();
        else if (state === "recording") sig(2); // SIGINT: it finishes the file (TERM and KILL leave it broken)
    }
    function togglePause() {
        if (state !== "recording") return;
        sig(12); // SIGUSR2 pauses and resumes
        if (paused) pausedFor += Date.now() - pausedAt;
        else pausedAt = Date.now();
        paused = !paused;
        saveState();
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
        if (prerolled) sig(12);
        prerolled = false;
        root.paused = false;
        root.pausedFor = 0;
        root.seconds = 0;
        root.startedAt = Date.now();
        root.state = "recording";
        saveState();
    }

    function launch() {
        const m = Hyprland.monitors.values.find(mon => mon.name === root.monitor) ?? Hyprland.focusedMonitor;
        // H.264 plays everywhere (Discord's player too), but stops at 4096 px wide: wider screens (an ultrawide) in HEVC
        const wide = Math.max(m?.width ?? 0, root.kind === "area" ? root.area.width * (m?.scale ?? 1) : 0) > 4096;
        // The sounds as one track: players only play a video's first
        const app = options.app, sounds = [options.sound === "none" ? "" : app === "" || options.sound === "output" ? "default_output"
            : options.sound === "allbut" ? `app-inverse:${app}` : `app:${app}`, options.mic ? "default_input" : ""].filter(s => s !== "");
        const audio = sounds.length > 0 ? ["-a", sounds.join("|")] : [];
        root.file = `${root.folder}/Recording ${Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss")}.mp4`;
        launcher.command = [
            // The folder first. A window: the note for the portal's picker, which answers with it (no dialog). Then the
            // recorder in its own session, not the shell's child: a shell restart or reload would kill it, and only
            // SIGINT finishes its file (the end of a recording was lost that way). Its id out, its errors to the log
            "sh", "-c", '[ -n "$REC_WINDOW" ] && printf "%s %s" "$REC_WINDOW" "$(date +%s)" > "$XDG_RUNTIME_DIR/ninomae-clip-window"; '
                + ': > "$2"; mkdir -p -- "$1" || exit 1; log=$2; shift 2; setsid gpu-screen-recorder "$@" </dev/null >/dev/null 2>"$log" & echo $!',
            "screen-recorder", root.folder, root.logFile,
            ...(root.kind === "window" ? ["-w", "portal", "-restore-portal-session", "no"]
                : root.kind === "area" ? ["-w", "region", "-region", `${root.area.width}x${root.area.height}+${root.area.x}+${root.area.y}`]
                : ["-w", m?.name || "screen"]),
            "-f", String(options.fps), "-c", "mp4", "-k", wide ? "hevc" : "h264", "-ac", "aac", "-q", "very_high",
            "-cursor", options.cursor ? "yes" : "no", ...audio,
            "-write-first-frame-ts", "yes", // "<file>.ts" once the first frame is written: it's started
            "-o", root.file
        ];
        launcher.environment = { REC_WINDOW: root.kind === "window" ? root.window : "" };
        launcher.running = true;
    }
    Process { // Starts the recorder (launch) and hands over its id
        id: launcher
        stdout: StdioCollector { id: launched }
        onExited: {
            root.pid = parseInt(launched.text.trim()) || 0;
            if (root.pid <= 0) { probe.running = true; return; } // Never started: the log says why
            root.saveState();
            watcher.running = true;
            if (root.cancelled) root.sig(2); // Cancelled while it started
            else firstFrame.running = true;
        }
    }

    // ── Outliving the shell: the recorder's id and the recording's state in a file, so a restarted or reloaded shell
    // takes it back (the capsule, the time, Stop), or, ended meanwhile, says it's saved ──
    property int pid: 0
    readonly property bool running: pid > 0
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string stateFile: `${runDir}/ninomae-recording.json`
    readonly property string logFile: `${runDir}/ninomae-recording.log`
    property bool dying: false // This shell going (a reload): the watcher's end isn't the recording's
    Component.onDestruction: dying = true
    function sig(n) { if (pid > 0) Quickshell.execDetached(["kill", `-${n}`, String(pid)]); }
    function saveState() {
        if (pid <= 0) return;
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$2" > "$1"', "recording-state", stateFile, JSON.stringify({
            pid, file, kind, state: state === "recording" ? "recording" : "counting", startedAt, pausedFor, paused, pausedAt })]);
    }
    Process { // Waits for the recorder to end
        id: watcher
        command: ["tail", "-s", "0.2", `--pid=${root.pid}`, "-f", "/dev/null"]
        onExited: if (!root.dying) root.ended()
    }
    function ended() {
        firstFrame.running = false;
        root.pid = 0;
        root.paused = false;
        Quickshell.execDetached(["rm", "-f", "--", `${root.file}.ts`, root.stateFile]);
        if (root.cancelled) { // Stopped during the count: nothing to keep
            root.cancelled = false;
            Quickshell.execDetached(["rm", "-f", "--", root.file]);
            return;
        }
        probe.running = true;
    }
    function adopt() { adopter.running = true; }
    Process { // A recording this shell didn't start (before a restart): still going, or ended meanwhile
        id: adopter
        command: ["sh", "-c", '[ -s "$1" ] || exit 1; cat "$1"; echo; pid=$(sed -n \'s/.*"pid":\\([0-9]*\\).*/\\1/p\' "$1"); '
            + '[ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = gpu-screen-reco ] && echo alive || echo ended', "adopt", root.stateFile]
        stdout: StdioCollector { id: adopted }
        onExited: exitCode => {
            if (exitCode !== 0) return;
            const [json, alive] = adopted.text.trim().split("\n");
            let st;
            try { st = JSON.parse(json); } catch (e) { Quickshell.execDetached(["rm", "-f", "--", root.stateFile]); return; }
            root.file = st.file;
            root.kind = st.kind;
            if (alive !== "alive") { // Ended while the shell was away: finished if it was recording (only SIGINT stops it)
                Quickshell.execDetached(["rm", "-f", "--", root.stateFile, `${st.file}.ts`]);
                if (st.state === "recording") probe.running = true;
                else Quickshell.execDetached(["rm", "-f", "--", st.file]);
                return;
            }
            root.pid = st.pid;
            watcher.running = true;
            if (st.state !== "recording") { root.cancelled = true; root.sig(2); return; } // Mid-count: dropped
            root.startedAt = st.startedAt;
            root.pausedFor = st.pausedFor;
            root.pausedAt = st.pausedAt;
            root.paused = st.paused;
            root.seconds = Math.max(0, Math.floor(((st.paused ? st.pausedAt : Date.now()) - st.startedAt - st.pausedFor) / 1000));
            root.state = "recording";
        }
    }
    Process { // Waits for the recorder's first frame (its .ts note), then deletes the note. As long as the recorder runs:
        // the portal can ask which window in a dialog of its own, and that takes as long as you do
        id: firstFrame
        command: ["sh", "-c", 'while [ -e "/proc/$2" ]; do [ -e "$1.ts" ] && { rm -f -- "$1.ts"; exit 0; }; sleep 0.025; done; exit 1',
            "first-frame", root.file, String(root.pid)]
        onExited: exitCode => {
            if (exitCode !== 0 || !root.running || root.state !== "counting") return;
            root.warm = true;
            if (!root.countDone) {
                root.sig(12); // Paused until the count ends
                root.prerolled = true;
            } else root.goLive();
        }
    }
    Process { // What was saved: its length, size and first frame, for the notification. Nothing: the log's last line, why
        id: probe
        command: ["sh", "-c", `
            [ -s "$1" ] || { grep -v '^$' "$2" 2>/dev/null | tail -n 1; exit 1; }
            thumb="\${XDG_CACHE_HOME:-$HOME/.cache}/ninomae-recordings/$(basename "$1" .mp4).jpg"
            mkdir -p "$(dirname "$thumb")"
            find "$(dirname "$thumb")" -maxdepth 1 -name '*.jpg' -mtime +30 -delete
            ffmpeg -v error -y -ss 0.3 -i "$1" -frames:v 1 -vf scale=640:-2 "$thumb" 2>/dev/null
            printf '%s\\n%s\\n%s\\n' "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$1")" "$(stat -c %s "$1")" "$thumb"`,
            "probe", root.file, root.logFile]
        stdout: StdioCollector { id: probeOut }
        onExited: exitCode => {
            if (exitCode !== 0) {
                root.state = "idle";
                Quickshell.execDetached(["notify-send", "-a", "Screen recorder", "-u", "critical", "-i", "dialog-error",
                    Translation.tr("Recording failed"), probeOut.text.trim() || Translation.tr("gpu-screen-recorder stopped")]);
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

    Timer { // The capsule ends "saved" itself: this is for when there's no bar to
        running: root.state === "saved"
        interval: 5000
        onTriggered: root.dismiss()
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
            + '--method org.freedesktop.FileManager1.ShowItems "[\'$2\']" "" >/dev/null 2>&1 || xdg-open "$(dirname -- "$1")"', "show", f, uri(f)]);
    }
    function openFolder() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p -- "$1" && xdg-open "$1"', "folder", root.folder]);
    }
    function copy(path) { // As a file, like a clip: pasting into a chat sends the video
        const f = path ?? saved?.file;
        if (f) Quickshell.execDetached(["sh", "-c", 'printf "%s\\r\\n" "$1" | wl-copy -t text/uri-list', "copy", uri(f)]);
    }
    function trash(path) {
        const f = path ?? saved?.file;
        if (!f) return;
        Quickshell.execDetached(["gio", "trash", "--", f]);
        if (f === saved?.file) dismiss();
        if (f === editFile) editFile = "";
        refreshSoon.restart();
    }
    function rename(path, name) { // In its folder, its ending kept, never over another
        const clean = name.replace(/[\/\s\0]+/g, " ").trim().replace(/^\.+/, "");
        const cut = path.lastIndexOf("/") + 1, to = path.slice(0, cut) + clean + path.slice(path.lastIndexOf("."));
        if (clean === "" || to === path || renamer.running) return;
        renamer.name = clean;
        renamer.command = ["sh", "-c", '[ ! -e "$2" ] && mv -n -- "$1" "$2"', "rename", path, to];
        renamer.running = true;
    }
    Process {
        id: renamer
        property string name
        onExited: exitCode => {
            if (exitCode !== 0) Quickshell.execDetached(["notify-send", "-a", "Screen recorder", "-i", "dialog-error",
                Translation.tr("Couldn't rename it"), Translation.tr("There may already be one called %1").arg(name)]);
            root.refresh();
        }
    }
    // An edited copy beside it ("… (edit).mp4", scripts/clips/export_clip.py): the parts kept, crop, speed and sound
    // (modules/screenRecorder/RecordingEditor)
    property real saveProgress: -1 // 0–1 while one is made
    function edit(path, spec) {
        if (!path || exporter.running) return;
        saveProgress = 0;
        exporter.command = ["python3", "-I", Quickshell.shellPath("scripts/clips/export_clip.py"), "edit", path, JSON.stringify(spec)];
        exporter.running = true;
    }
    Process {
        id: exporter
        onExited: { // Ended without a word (killed): not left saving
            if (root.saveProgress < 0) return;
            root.saveProgress = -1;
            Quickshell.execDetached(["notify-send", "-a", "Screen recorder", "-i", "dialog-error", Translation.tr("Couldn't save it"), Translation.tr("It stopped before it was done")]);
        }
        stdout: SplitParser {
            onRead: line => {
                const [what, ...rest] = line.split(" ");
                if (what === "progress") root.saveProgress = parseFloat(rest[0]) || 0;
                else if (what === "done") {
                    root.saveProgress = -1;
                    root.refresh();
                } else if (what === "error") {
                    root.saveProgress = -1;
                    Quickshell.execDetached(["notify-send", "-a", "Screen recorder", "-i", "dialog-error", Translation.tr("Couldn't save it"), rest.join(" ")]);
                }
            }
        }
    }

    // The recordings in the folder, newest first: [{ file, name, modified (ms), seconds, bytes, thumb }]. The clips' lister
    // (scripts/clips/list_clips.py), its details and thumbnails kept in a cache of their own. While the window's open
    property var recordings: []
    readonly property real recordingsBytes: recordings.reduce((sum, r) => sum + r.bytes, 0)
    function refresh() { if (cardOpen) { lister.running = false; lister.running = true; } }
    onCardOpenChanged: { refresh(); if (!cardOpen) editFile = ""; }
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

    // Saved: a notification with its first frame, Play, Copy (as a file, to paste in a chat), Edit (the window, editing
    // it) and Show in folder. It waits for a click, so it goes off on its own. Sent once notifications are back on (held
    // while recording)
    function notifySaved() {
        const what = { window: Translation.tr("Window"), area: Translation.tr("Area") }[saved?.kind] ?? Translation.tr("Screen");
        Quickshell.execDetached(["setsid", "-f", "bash", "-c", `
            action=$(notify-send -a "Screen recorder" -i "$4" --action=play="$5" --action=copy="$8" --action=edit="$6" --action=show="$7" "$1" "$2" 2>/dev/null)
            case "$action" in
                play) xdg-open "$3" ;;
                copy) printf "%s\r\n" "$9" | wl-copy -t text/uri-list ;;
                edit) qs -c Ninomae ipc call recorder edit "$3" ;;
                show) gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 \
                        --method org.freedesktop.FileManager1.ShowItems "['$9']" "" >/dev/null 2>&1 || xdg-open "$(dirname -- "$3")" ;;
            esac`, "recording-notify",
            Translation.tr("Recording saved"), [what, clock(saved?.seconds ?? 0), size(saved?.bytes ?? 0)].join(" · "),
            saved?.file ?? "", saved?.thumb || "video-x-generic", Translation.tr("Play"), Translation.tr("Edit"), Translation.tr("Show in folder"), Translation.tr("Copy"),
            uri(saved?.file ?? "")]);
    }
    // The window open on one, editing it (the notification's Edit)
    property string editFile: ""
    function openEdit(path) {
        if (busy) return; // The window stays shut while recording
        editFile = path;
        if (cardOpen) refresh(); else open();
    }

    // ── The sound's levels: the loudest since the last look, ten times a second (not at the peaks' own rate: each change
    // redraws). On the window's sound rows, and while recording as one line on the bar's capsule ──
    property list<real> outLevels: [0, 0, 0, 0, 0]
    property list<real> micLevels: [0, 0, 0, 0, 0]
    property list<real> levels: [0, 0, 0, 0, 0, 0, 0, 0]
    property real outPeak: 0
    property real micPeak: 0
    // The sound recorded: what plays (one app's is part of it), and your mic if it's on, so you see it hears you
    readonly property bool hasSound: options.sound !== "none" || options.mic
    readonly property bool levelShown: state === "recording" && !paused && hasSound
    readonly property bool rowsShown: cardOpen && editFile === "" // Not behind the editor
    function db(peak) { return peak > 0 ? Math.max(0, Math.min(1, (20 * Math.log10(peak) + 50) / 50)) : 0; } // -50 dB … 0
    PwNodePeakMonitor {
        enabled: (root.rowsShown && root.options.sound === "output") || (root.levelShown && root.options.sound !== "none")
        node: Audio.sink
        onPeakChanged: root.outPeak = Math.max(root.outPeak, peak)
    }
    PwNodePeakMonitor {
        enabled: (root.rowsShown || (root.levelShown && root.options.mic)) && !(Audio.source?.audio?.muted ?? true)
        node: Audio.source
        onPeakChanged: root.micPeak = Math.max(root.micPeak, peak)
    }
    Timer {
        interval: 100
        repeat: true
        running: root.rowsShown || root.levelShown
        onTriggered: {
            if (root.rowsShown) {
                root.outLevels = [...root.outLevels.slice(1), root.db(root.outPeak)];
                root.micLevels = [...root.micLevels.slice(1), root.db(root.micPeak)];
            } else root.levels = [...root.levels.slice(1), root.db(Math.max(root.outPeak, root.micPeak))];
            root.outPeak = 0;
            root.micPeak = 0;
        }
    }
    onLevelShownChanged: if (!levelShown) levels = [0, 0, 0, 0, 0, 0, 0, 0]

    // The apps playing sound now, for "One app" and "All but one": the names gpu-screen-recorder knows them by
    property list<string> apps: []
    function listApps() { if (!appLister.running) appLister.running = true; }
    Process {
        id: appLister
        command: ["gpu-screen-recorder", "--list-application-audio"]
        stdout: StdioCollector {
            onStreamFinished: { // Only when they changed: the row's pieces are made anew with it
                const now = text.trim().split("\n").filter((a, i, all) => a !== "" && all.indexOf(a) === i);
                if (now.join("\n") !== root.apps.join("\n")) root.apps = now;
            }
        }
    }
    Timer { // While you pick one: an app that starts playing turns up
        interval: 3000
        repeat: true
        running: root.rowsShown && (root.options.sound === "app" || root.options.sound === "allbut")
        onTriggered: root.listApps()
    }
    Component.onCompleted: if (options.sound === "both") { // How "computer and mic" was kept before the mic had its own switch
        options.sound = "output";
        options.mic = true;
    }
}
