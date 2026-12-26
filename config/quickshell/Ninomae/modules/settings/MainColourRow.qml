import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Settings → Appearance: which of the wallpaper's main colours the rest are made from, strongest first (matugen's
 * list, up to five). Kept with the wallpaper it was picked for (appearance.palette.sourceWallpaper): another one
 * starts on its strongest again. Dimmed on Grey, which has no colour.
 */
SettingRow {
    id: root
    text: Translation.tr("Main colour")
    description: Translation.tr("The one from the wallpaper that the rest follow")

    property var sources: []
    readonly property var palette: Config.options.appearance.palette
    readonly property string picked: palette.sourceWallpaper === Config.options.background.wallpaperPath ? palette.source : ""
    readonly property int chosen: Math.max(0, sources.indexOf(picked)) // None picked, or no longer in the list: the strongest
    readonly property string picture: Config.thumbnailPath || Config.wallpaperPath // A video's saved frame
    onPictureChanged: finder.running = true
    Component.onCompleted: finder.running = true
    Process {
        id: finder
        command: ["matugen", "image", root.picture, "--show-source-colors", "--dry-run"]
        stdout: StdioCollector { onStreamFinished: root.sources = [...new Set(text.toLowerCase().match(/#[0-9a-f]{6}\b/g) ?? [])] }
    }

    Row {
        spacing: 4
        opacity: root.enabled ? 1 : Appearance.fadeOff
        Repeater {
            model: root.sources
            DiscChoice {
                id: disc
                required property int index
                required property string modelData
                name: modelData
                chosen: index === root.chosen
                onPicked: {
                    const colour = index === 0 ? "" : modelData;
                    Config.set("appearance.palette.sourceWallpaper", Config.options.background.wallpaperPath);
                    Config.set("appearance.palette.source", colour);
                    // The colour by hand: the config file is saved a moment later
                    Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath, "--source", colour || "strongest", "--noswitch"]);
                }
                Rectangle { anchors.fill: parent; radius: width / 2; color: disc.modelData }
            }
        }
    }
}
