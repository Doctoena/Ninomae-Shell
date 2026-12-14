pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Recording a box of the screen (the selector's Record): gpu-screen-recorder films it as an MP4 (H.264, 60 fps, the
 * sound, and the mic when asked) into the recordings folder. While it runs, a red rim round the box and a small rail
 * out of the left edge (away from the box) with the time, Pause and Stop; only the rail takes clicks, and neither is
 * inside the box, so neither is in the video. Stopped, a notification to open it, show it or delete it.
 */
Scope {
    id: root
    readonly property bool recording: recorder.running
    property bool paused: false
    property var screen: null
    property rect box: Qt.rect(0, 0, 0, 0)
    property string file: ""
    property real startedAt: 0
    property real pausedAt: 0
    property real pausedFor: 0
    property real now: 0
    readonly property int seconds: recording ? Math.max(0, Math.floor(((paused ? pausedAt : now) - startedAt - pausedFor) / 1000)) : 0
    readonly property string time: `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`
    readonly property string folder: Config.expandHome(Config.options.regionSelector.recordDir || "~/Videos/Recordings")

    function start(screen, box, withMic) {
        if (recording) return;
        const m = Hyprland.monitorFor(screen);
        // Even sizes (H.264 wants them), in the compositor's points across all monitors
        const w = Math.max(2, Math.floor(box.width / 2) * 2), h = Math.max(2, Math.floor(box.height / 2) * 2);
        root.screen = screen;
        root.box = Qt.rect(box.x, box.y, w, h);
        root.file = `${folder}/Recording_${Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss")}.mp4`;
        recorder.command = ["sh", "-c", 'mkdir -p -- "$1" && shift && exec gpu-screen-recorder "$@"', "region-recorder", folder,
            "-w", "region", "-region", `${w}x${h}+${Math.round(m.x + box.x)}+${Math.round(m.y + box.y)}`,
            "-f", "60", "-c", "mp4", "-k", "h264", "-q", "very_high",
            "-a", withMic ? "default_output|default_input" : "default_output",
            "-o", root.file];
        paused = false;
        pausedFor = 0;
        startedAt = now = Date.now();
        recorder.running = true;
    }
    function stop() { if (recording) recorder.signal(2); } // SIGINT: it finishes the file
    function togglePause() {
        if (!recording) return;
        recorder.signal(12); // SIGUSR2 pauses and resumes
        if (paused) pausedFor += Date.now() - pausedAt;
        else pausedAt = Date.now();
        paused = !paused;
    }

    Process {
        id: recorder
        stderr: StdioCollector { id: errors }
        onExited: (exitCode, exitStatus) => {
            const file = root.file;
            Quickshell.execDetached(["sh", "-c", '[ -s "$1" ] && exec "$2" "$1" || notify-send -a Screenshot -u critical -i dialog-error "Recording failed" "$3"',
                "recorded", file, Quickshell.shellPath("scripts/screenshot/recorded.sh"), errors.text.trim().split("\n").slice(-1)[0] || `gpu-screen-recorder stopped (${exitCode})`]);
        }
    }
    Timer { // The time on the rail: a tick a second
        interval: 1000
        repeat: true
        running: root.recording && !root.paused
        onTriggered: root.now = Date.now()
    }

    Loader {
        active: root.recording
        sourceComponent: PanelWindow {
            id: overlay
            screen: root.screen
            color: "transparent"
            WlrLayershell.namespace: "quickshell:regionRecorder"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            mask: Region { item: rail }
            readonly property color red: Appearance.colors.colError
            Repeater { // The rim, just outside the box
                model: 3
                Rectangle {
                    required property int index
                    x: root.box.x - 2 - index
                    y: root.box.y - 2 - index
                    width: root.box.width + (2 + index) * 2
                    height: root.box.height + (2 + index) * 2
                    radius: 2 + index
                    color: "transparent"
                    border { width: index === 0 ? 2 : 1; color: ColorUtils.transparentize(overlay.red, [0.05, 0.6, 0.85][index]) }
                    opacity: root.paused ? 0.5 : 1
                }
            }
            RailDrawer {
                id: rail
                // Out of the left edge, beside the box rather than over it when it reaches the edge
                readonly property bool clash: root.box.x < width + 8
                readonly property real middle: (overlay.height - height) / 2
                readonly property bool roomAbove: root.box.y >= height + 16
                y: !clash ? middle : roomAbove ? Math.max(0, Math.min(middle, root.box.y - height - 8))
                    : Math.min(overlay.height - height, Math.max(middle, root.box.y + root.box.height + 8))
                Column {
                    spacing: 10
                    Rectangle { // The time, a red dot over it (hollow while paused)
                        width: 52
                        height: 66
                        radius: 26
                        color: ColorUtils.transparentize(overlay.red, 0.82)
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 14
                            width: 12
                            height: 12
                            radius: 6
                            color: root.paused ? "transparent" : overlay.red
                            border { width: 2; color: overlay.red }
                        }
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 34
                            text: root.time
                            font.family: Appearance.font.family.numbers
                            font.features: { "tnum": 1 }
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.Bold
                            color: Appearance.colors.colInk
                        }
                    }
                    Item {
                        width: 52
                        height: buttons.implicitHeight + 8
                        GlassWell { anchors.fill: parent; radius: width / 2 }
                        Column {
                            id: buttons
                            x: 4
                            y: 4
                            spacing: 2
                            RailButton {
                                icon: root.paused ? "play_arrow" : "pause"
                                tip: root.paused ? Translation.tr("Go on recording") : Translation.tr("Pause")
                                onClicked: root.togglePause()
                            }
                            RailButton {
                                icon: "stop"
                                active: true
                                danger: true
                                tip: Translation.tr("Stop and save it (Super+Shift+A)")
                                onClicked: root.stop()
                            }
                        }
                    }
                }
            }
        }
    }
}
