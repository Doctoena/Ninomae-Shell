pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.modules.common
import qs.modules.common.functions

/**
 * The weather city. It's personal, so it lives in its own file in the state folder instead of config.json
 * (which is in the public Ninomae-Shell repo). The shell, Settings and the welcome window each load this:
 * the file is watched, so a city set in one shows up in the others. Its second line is the place picked, when several
 * share the name.
 */
Singleton {
    id: root
    readonly property string path: FileUtils.trimFileProtocol(`${Directories.state}/user/weather_city.txt`)
    property string city: ""
    property var chosen: null // Which of the places by that name was picked, { name, place, lat, lon }, else the lookup's first
    property bool loaded: false

    // Typing in a city field calls this on every key: the file (and the shell's lookup) waits for a pause
    function setCity(name, place = null) {
        root.chosen = place;
        root.city = name;
        saveTimer.restart();
    }
    Timer {
        id: saveTimer
        interval: 700
        onTriggered: cityFile.setText(root.city.trim() + (root.chosen ? "\n" + JSON.stringify(root.chosen) : ""))
    }

    FileView {
        id: cityFile
        path: root.path
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            if (!saveTimer.running) { // Not while a typed city waits to be saved
                const [city, place] = text().trim().split("\n");
                let chosen = null;
                try { if (place) chosen = JSON.parse(place); } catch (e) {}
                root.chosen = chosen;
                root.city = city;
            }
            root.loaded = true;
            root.moveFromConfig();
        }
        onLoadFailed: error => {
            root.loaded = true; // No file yet
            root.moveFromConfig();
        }
    }

    // Older setups kept the city in config.json: move it here once, then clear it there
    function moveFromConfig() {
        if (!root.loaded || !Config.ready) return;
        const old = (Config.options.bar.weather.city ?? "").trim();
        if (old.length === 0) return;
        if (root.city.length === 0) {
            root.city = old;
            cityFile.setText(old);
        }
        Config.options.bar.weather.city = "";
    }
    Connections {
        target: Config
        function onReadyChanged() { root.moveFromConfig(); }
    }
}
