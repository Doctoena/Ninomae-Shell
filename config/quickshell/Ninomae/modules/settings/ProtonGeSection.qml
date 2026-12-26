import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * GE-Proton, in Settings → Games: the latest release, installed with one click (downloaded, checked against
 * its checksum and unpacked into Steam's compatibilitytools.d, where ProtonUp-Qt puts them too), and the
 * installed versions with their size and the games set to them, each removable once nothing uses it.
 * scripts/game-launcher/proton_ge.py does the work. Steam only looks for new versions when it starts, so
 * after an install it offers to restart it. The default for every game is
 * picked here, a game's own in its Launch options.
 */
ContentSection {
    id: root
    title: Translation.tr("GE-Proton")
    icon: "rocket_launch"
    required property var steam // Steam's settings (GameLauncherConfig): the default is one of them
    readonly property var defaults: (steam.current?.protonVersions ?? []).map(v => ({ displayName: shortName(v.label), value: v.name }))
        .concat({ displayName: Translation.tr("Steam's own pick"), value: "" })
    function shortName(name) { return name.replace(/-x86_64$/, ""); }
    Connections { // A new default: which one the versions below say it is
        target: root.steam
        function onCurrentChanged() {
            root.refresh();
            // "Install and use": it's among the versions now, so it becomes the default
            const next = root.useNext === "" ? undefined : root.defaults.find(v => v.displayName === root.useNext);
            root.useNext = "";
            if (next) defaultRow.selected(next.value);
        }
    }

    readonly property string script: Quickshell.shellPath("scripts/game-launcher/proton_ge.py")
    property var installed: []
    property bool steamRunning: false
    property var latest: null // { tag, published, bytes }, or { error }
    property string busy: ""  // "install", "remove" or "restart" while one runs
    property string removing: "" // The version being removed
    property real progress: -1
    property string error: ""
    property bool needsRestart: false
    property string useNext: "" // The version to make the default once it's installed
    readonly property bool latestInstalled: !!latest?.tag && installed.some(v => (v.version ?? v.name) === latest.tag)

    function size(bytes) {
        return bytes >= 1073741824 ? (bytes / 1073741824).toFixed(1) + " GB" : Math.round(bytes / 1048576) + " MB";
    }
    function usedText(usedBy) {
        if (usedBy.includes("default")) return Translation.tr("Default for all games");
        if (usedBy.length === 1) return Translation.tr("Used by 1 game");
        if (usedBy.length > 1) return Translation.tr("Used by %1 games").arg(usedBy.length);
        return Translation.tr("Not used by any game");
    }
    function refresh() {
        listProc.running = false;
        listProc.running = true;
    }
    function run(kind, args) {
        root.busy = kind;
        root.error = "";
        root.progress = -1;
        actionProc.command = ["python3", "-I", root.script, ...args];
        actionProc.running = true;
    }

    Process {
        id: listProc
        command: ["python3", "-I", root.script, "list"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.installed = d.installed;
                    root.steamRunning = d.steamRunning;
                } catch (e) {}
            }
        }
    }
    Process {
        id: latestProc
        command: ["python3", "-I", root.script, "latest"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.latest = JSON.parse(text); } catch (e) { root.latest = { error: "" }; }
            }
        }
    }
    Process {
        id: actionProc
        stdout: SplitParser {
            onRead: line => {
                const [word, ...rest] = line.split(" ");
                if (word === "progress") root.progress = parseFloat(rest[0]) || 0;
                else if (word === "error") root.error = rest.join(" ");
                else if (word === "done" && root.busy === "install") root.needsRestart = true;
                else if (word === "done" && root.busy === "restart") root.needsRestart = false;
            }
        }
        onExited: {
            if (root.error !== "" || !root.needsRestart) root.useNext = ""; // It didn't get installed
            root.busy = "";
            root.removing = "";
            root.steam.reload(); // The versions to pick from; the list below follows
        }
    }

    ConfigComboBox { // For the games without a pick of their own
        id: defaultRow
        visible: root.steam.current !== null && root.defaults.length > 1
        text: Translation.tr("Default for every game")
        description: picked && root.steam.error !== "" ? root.steam.error
            : root.steam.pending.proton !== undefined ? root.steam.restarting
            : Translation.tr("A game's own launch options come first. Changing this restarts Steam")
        property bool picked: false // The last change was made here: what went wrong with it shows here
        descriptionColor: picked && root.steam.error !== "" ? Appearance.colors.colError : undefined
        available: !root.steam.saving && root.busy === ""
        currentValue: root.steam.shown.proton ?? ""
        fallbackText: root.shortName(root.steam.shown.proton ?? "")
        options: root.defaults
        onSelected: value => {
            picked = true;
            root.needsRestart = false; // Steam finds a new version on the way
            root.steam.change("proton", value);
        }
    }
    // ── The latest release, until it's installed ──
    SettingRow {
        visible: !root.latestInstalled
        text: root.latest === null ? Translation.tr("Checking for the latest version…")
            : root.latest.tag ?? Translation.tr("Couldn't check for the latest version")
        description: {
            if (root.busy === "install")
                return root.progress < 0 ? Translation.tr("Starting the download…")
                    : root.progress < 0.9 ? Translation.tr("Downloading, %1 %").arg(Math.floor(root.progress / 0.9 * 100))
                    : Translation.tr("Unpacking…");
            if (!root.latest?.tag) return "";
            return [Translation.tr("New"), new Date(root.latest.published).toLocaleDateString(Qt.locale(), "d MMMM"), root.size(root.latest.bytes)].join(" · ");
        }
        RippleButtonWithIcon {
            visible: root.latest !== null && !root.latest.tag
            materialIcon: "refresh"
            mainText: Translation.tr("Try again")
            onClicked: {
                root.latest = null;
                latestProc.running = true;
            }
        }
        RippleButtonWithIcon { // For one game: picked in its launch options
            visible: installAndUse.visible
            enabled: root.busy === "" && !root.steam.saving
            materialIcon: "download"
            mainText: Translation.tr("Only install")
            onClicked: root.run("install", ["install", root.latest.tag])
        }
        LitButton { // And the default for every game, which restarts Steam once
            id: installAndUse
            visible: !!root.latest?.tag && root.busy !== "install"
            ready: root.busy === "" && !root.steam.saving && root.steam.current !== null
            symbol: "download"
            label: Translation.tr("Install and use")
            onClicked: if (ready) {
                root.needsRestart = false;
                root.useNext = root.latest.tag;
                root.run("install", ["install", root.latest.tag]);
            }
        }
    }
    // ── What's installed ──
    Repeater {
        model: root.installed
        SettingRow {
            id: versionRow
            required property var modelData
            readonly property bool used: modelData.usedBy.length > 0
            text: root.shortName(modelData.name)
            description: [(modelData.version ?? modelData.name) === root.latest?.tag ? Translation.tr("Newest") : Translation.tr("Installed"),
                root.usedText(modelData.usedBy), root.size(modelData.bytes)].join(" · ")
            RippleButtonWithIcon {
                // A version a game is set to stays (the game would no longer start): no button, its line says why
                visible: !versionRow.used
                enabled: root.busy === ""
                materialIcon: "delete"
                mainText: root.removing === versionRow.modelData.name ? Translation.tr("Removing…") : Translation.tr("Remove")
                onClicked: {
                    root.removing = versionRow.modelData.name;
                    root.run("remove", ["remove", versionRow.modelData.name]);
                }
            }
        }
    }

    // ── After an install: Steam only sees it once it has restarted ──
    SettingRow {
        visible: root.needsRestart && root.useNext === "" && (root.steamRunning || root.busy === "restart")
        text: Translation.tr("Restart Steam to use it")
        description: Translation.tr("Or pick it as the default above, which restarts it too")
        LitButton {
            ready: root.busy === ""
            symbol: "restart_alt"
            label: root.busy === "restart" ? Translation.tr("Restarting…") : Translation.tr("Restart Steam")
            onClicked: if (ready) root.run("restart", ["restart-steam"])
        }
    }

    // ── What went wrong ──
    SettingsCard {
        visible: root.error !== ""
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            MaterialSymbol {
                Layout.alignment: Qt.AlignTop
                text: "warning"
                iconSize: 18
                color: Appearance.colors.colError
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: root.error.charAt(0).toUpperCase() + root.error.slice(1)
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
    }
}
