import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Settings → Appearance: how strong the wallpaper's colours come out (appearance.palette.type), each style a disc in
 * its own colours for this wallpaper: the accent on top, its deep shade and the third colour below. matugen works them
 * out from the wallpaper's main colour (scheme.json), which takes no time. Auto is the wallpaper's own colours.
 */
SettingRow {
    id: root
    text: Translation.tr("Colour style")
    description: Translation.tr("How strong the colours come out")

    readonly property string saved: Config.options.appearance.palette.type
    readonly property string current: saved === "scheme-content" ? "auto" : saved // The same, older setups
    readonly property var styles: {
        const list = [
            { type: "auto", name: Translation.tr("Auto") },
            { type: "scheme-tonal-spot", name: Translation.tr("Soft") },
            { type: "scheme-neutral", name: Translation.tr("Muted") },
            { type: "scheme-monochrome", name: Translation.tr("Grey") }
        ];
        // Another of matugen's, from the config file: shown while it's in use
        return list.some(s => s.type === current) ? list : list.concat([{ type: current, name: Translation.tr("Custom") }]);
    }
    function scheme(type) { return type === "auto" ? "scheme-content" : type; }
    property var colours: ({}) // By type: [accent, its deep shade, third]

    readonly property bool dark: Appearance.m3colors.darkmode
    onDarkChanged: Qt.callLater(palettes.read) // Later: its command still has the old one in it here
    Component.onCompleted: palettes.read()
    onCurrentChanged: Qt.callLater(palettes.read)
    Connections { // New colours are in: so is the new wallpaper's main colour
        target: Appearance.m3colors
        function onM3primaryChanged() { Qt.callLater(palettes.read); }
    }
    Process {
        id: palettes
        property bool again: false // Changed while it's working them out: once more after
        function read() {
            again = running;
            if (!running) running = true;
        }
        onRunningChanged: if (!running && again) Qt.callLater(read)
        command: ["bash", "-c", `
            source=$(jq -r '.colors.source_color.default.color' "$1") || exit
            for type in "\${@:3}"; do
                matugen color hex "$source" --type "$type" --mode "$2" --dry-run --json hex 2>/dev/null \
                    | jq -r --arg type "$type" '.colors | [$type, .primary.default.color, .primary_container.default.color, .tertiary.default.color] | join(" ")'
            done`, "palettes", Directories.generatedMaterialThemePath.replace(/[^\/]*$/, "scheme.json"), root.dark ? "dark" : "light",
            ...root.styles.map(s => root.scheme(s.type))]
        stdout: StdioCollector {
            onStreamFinished: {
                if (palettes.again) return;
                const found = {};
                for (const line of text.trim().split("\n")) {
                    const [type, ...three] = line.split(" ");
                    if (three.length === 3) found[type] = three;
                }
                root.colours = found;
            }
        }
    }
    Row {
        spacing: 4
        Repeater {
            model: root.styles
            DiscChoice {
                id: style
                required property var modelData
                label: modelData.name
                chosen: root.current === modelData.type
                onPicked: {
                    Config.set("appearance.palette.type", modelData.type);
                    // The type by hand: the config file is saved a moment later
                    Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath, "--type", modelData.type, "--noswitch"]);
                }
                Canvas {
                    anchors.fill: parent
                    renderStrategy: Canvas.Cooperative
                    readonly property var three: root.colours[root.scheme(style.modelData.type)] ?? null
                    onThreeChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d");
                        c.reset();
                        const r = width / 2;
                        const wedge = (colour, from, to) => {
                            c.fillStyle = colour;
                            c.beginPath();
                            c.moveTo(r, r);
                            c.arc(r, r, r, from, to);
                            c.closePath();
                            c.fill();
                        };
                        if (!three) { wedge(String(Appearance.ink(0.12)), 0, Math.PI * 2); return; }
                        wedge(three[1], Math.PI / 2, Math.PI);
                        wedge(three[2], 0, Math.PI / 2);
                        wedge(three[0], Math.PI, Math.PI * 2);
                    }
                }
            }
        }
    }
}
