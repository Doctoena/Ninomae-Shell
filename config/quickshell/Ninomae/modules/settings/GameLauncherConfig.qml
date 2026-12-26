import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.services
import qs.modules.common
import qs.modules.common.widgets
// Settings → Games: what happens while you play, the library's covers, Steam (its login start, download settings and
// the plugin), GE-Proton and the API keys. Clips and backing them up are in CapturesConfig.qml
ContentPage {
    Component.onCompleted: KeyringStorage.fetchKeyringData() // This Settings window is its own process
    ContentSection {
        title: Translation.tr("While you play")
        icon: "play_circle"
        ConfigSwitch {
            text: Translation.tr("Launch progress")
            description: Translation.tr("What Steam is doing, until the game opens")
            option: "gameLauncher.launchAnimation"
        }
        ConfigSwitch { // modules/gameOverlay
            text: Translation.tr("In-game overlay")
            description: Translation.tr("Super+Shift+G: clips, crosshair, volumes and more")
            option: "gameLauncher.overlayEnabled"
        }
        ConfigSwitch {
            visible: PowerProfiles.hasPerformanceProfile
            text: Translation.tr("Performance while you play")
            description: Translation.tr("Back to your power mode when the game closes")
            option: "power.performanceInGames"
        }
        ConfigSwitch {
            text: Translation.tr("Quiet while you play")
            description: Translation.tr("Notifications go straight to the sidebar")
            option: "notifications.quietInGames"
        }
    }
    ContentSection { // The order and which games show are in the launcher's own Filter panel
        id: library
        title: Translation.tr("Library")
        icon: "sports_esports"
        readonly property var launcher: Config.options.gameLauncher
        ShellState { id: shelf; target: "gameLibrary" }
        // The line about a choice, with how many games it hides
        function hiding(line, hidden, count) {
            return hidden && count > 0 ? Translation.tr("%1. %2 hidden").arg(line).arg(count) : line;
        }
        ConfigChoiceRow { // Two options as one choice: hidden, or shown with the icon or blank
            text: Translation.tr("Games without a cover")
            description: library.hiding(Translation.tr("Mostly servers and tools"), library.launcher.hideWithoutBoxArt, shelf.value.withoutCover)
            currentValue: library.launcher.hideWithoutBoxArt ? "hide" : library.launcher.fallbackToIcons ? "icon" : "blank"
            options: [
                { displayName: Translation.tr("Hide"), icon: "visibility_off", value: "hide" },
                { displayName: Translation.tr("Icon"), icon: "apps", value: "icon" },
                { displayName: Translation.tr("Blank tile"), icon: "crop_portrait", value: "blank" }
            ]
            onSelected: value => {
                library.launcher.hideWithoutBoxArt = value === "hide";
                if (value !== "hide") library.launcher.fallbackToIcons = value === "icon";
            }
        }
        ConfigSwitch {
            text: Translation.tr("Show auto-made covers")
            description: library.hiding(Translation.tr("Steam's stand-in for games with no cover of their own"), library.launcher.hidePartialBoxArt, shelf.value.autoCover)
            checked: !library.launcher.hidePartialBoxArt
            onClicked: {
                library.launcher.hidePartialBoxArt = !library.launcher.hidePartialBoxArt;
                checked = Qt.binding(() => !library.launcher.hidePartialBoxArt);
            }
        }
    }
    // Steam's own download settings are in its config.vdf (launch_options.py downloads-get/-set). Steam only
    // reads them when it starts, so a change closes it and starts it again in the tray, a moment after the
    // last change (picking both hours restarts it once)
    ContentSection {
        id: steamDownloads
        title: Translation.tr("Steam")
        icon: "download"
        readonly property string helper: Quickshell.shellPath("scripts/game-launcher/launch_options.py")
        property var current: null // As Steam has them, null until read (or with no Steam)
        property var pending: ({})  // Changes waiting to be written
        property string error: ""
        readonly property bool saving: writeProc.running || applyTimer.running
        readonly property string restarting: Translation.tr("Restarting Steam in the tray…")
        function reload() { readProc.running = true; } // The Proton versions there are changed
        readonly property var shown: Object.assign({}, current ?? {}, pending)
        // A switch flips itself when clicked: the change comes from Steam's value instead, and the switch
        // goes back to showing it (after its own handler), so a change that fails shows as undone
        function toggle(sw, key) {
            change(key, !(shown[key] ?? false));
            Qt.callLater(() => sw.checked = Qt.binding(() => steamDownloads.shown[key] ?? false));
        }
        function change(key, value) {
            pending = Object.assign({}, pending, { [key]: value });
            error = "";
            applyTimer.restart();
        }
        Component.onCompleted: readProc.running = true
        Process {
            id: readProc
            command: ["python3", "-I", steamDownloads.helper, "downloads-get"]
            stdout: StdioCollector { onStreamFinished: { try { steamDownloads.current = JSON.parse(text); } catch (e) {} } }
        }
        Timer {
            id: applyTimer
            interval: 1500
            onTriggered: if (!writeProc.running) {
                writeProc.command = ["python3", "-I", steamDownloads.helper, "downloads-set", JSON.stringify(steamDownloads.pending), "--restart"];
                writeProc.running = true;
            }
        }
        Process {
            id: writeProc
            stdout: StdioCollector {
                onStreamFinished: {
                    let r = null; try { r = JSON.parse(text); } catch (e) {}
                    steamDownloads.error = r?.ok ? "" : ({
                        "game-running": Translation.tr("A game is running. Close it and change this again."),
                        "steam-wont-close": Translation.tr("Steam didn't close, so nothing was changed. Try again.")
                    })[r?.error] ?? Translation.tr("Couldn't change Steam's settings.");
                    steamDownloads.pending = ({});
                    readProc.running = true;
                }
            }
        }

        // An hour of the day as a drop-down: when updates may start, and when they stop
        component HourPiece: StyledComboBox {
            required property string key // In Steam's settings: windowStart, windowEnd
            required property int usual
            Layout.fillWidth: false
            lit: true
            options: [...Array(24).keys()].map(h => ({ displayName: Qt.formatTime(new Date(2000, 0, 1, h), Qt.locale().timeFormat(Locale.ShortFormat)), value: h }))
            value: steamDownloads.shown[key] ?? usual
            onSelected: v => steamDownloads.change(key, v)
        }
        ConfigSwitch {
            text: Translation.tr("Start at login")
            description: Translation.tr("Hidden in the tray, so games start faster")
            option: "gameLauncher.steamAtLogin"
        }
        StyledText {
            Layout.fillWidth: true
            Layout.margins: 16
            visible: steamDownloads.current === null
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: Translation.tr("Steam's settings will show here once Steam has been opened.")
        }
        ConfigSwitch {
            id: duringGameplaySwitch
            visible: steamDownloads.current !== null
            enabled: !writeProc.running
            text: Translation.tr("Download while playing")
            description: Translation.tr("Off, they wait for the game to close. Changing this restarts Steam")
            checked: steamDownloads.shown.duringGameplay ?? false
            onClicked: steamDownloads.toggle(duringGameplaySwitch, "duringGameplay")
        }
        ConfigSwitch {
            id: windowSwitch
            visible: steamDownloads.current !== null
            enabled: !writeProc.running
            text: Translation.tr("Only update at certain hours")
            description: Translation.tr("Playing a game still updates it first. Changing this restarts Steam")
            checked: steamDownloads.shown.windowEnabled ?? false
            onClicked: steamDownloads.toggle(windowSwitch, "windowEnabled")
        }
        SettingRow { // From and until, side by side
            visible: steamDownloads.current !== null && (steamDownloads.shown.windowEnabled ?? false)
            enabled: !writeProc.running
            text: Translation.tr("Between")
            description: Translation.tr("When updates may start, and when they stop")
            HourPiece { key: "windowStart"; usual: 1 }
            MaterialSymbol { text: "arrow_forward"; iconSize: 16; color: Appearance.colors.colSubtext }
            HourPiece { key: "windowEnd"; usual: 7 }
        }
        SettingRow { // A save under way, or why it didn't go through
            visible: steamDownloads.saving || steamDownloads.error !== ""
            text: steamDownloads.error !== "" ? Translation.tr("Nothing was changed") : Translation.tr("Saving")
            description: steamDownloads.error || steamDownloads.restarting
            descriptionColor: steamDownloads.error !== "" ? Appearance.colors.colError : undefined
        }
        // Pause and resume from the launcher go through the shell's Millennium plugin
        // (themes/steam/ninomae-plugin, scripts/game-launcher/steam_control.py): whether it's there
        SettingRow { // Only when it needs something: its state in a chip
            id: plugin
            visible: status !== "" && status !== "on"
            property string status: "" // steam_control.py status: on, outdated, installed (Steam isn't running), unreachable or missing
            Component.onCompleted: pluginCheck.running = true
            Process {
                id: pluginCheck
                command: ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/steam_control.py"), "status"]
                stdout: StdioCollector { onStreamFinished: plugin.status = text.trim() }
            }
            text: Translation.tr("Ninomae plugin")
            description: plugin.status === "outdated" ? Translation.tr("Updated. Restart Steam to load it")
                : plugin.status === "unreachable" ? Translation.tr("Not answering, so saving restarts Steam. Restart Steam, or run ninomae update")
                : plugin.status === "installed" ? Translation.tr("Pause and resume work while Steam is running")
                : plugin.status === "missing" ? Translation.tr("Steam needs Millennium and the plugin to pause and resume downloads. Run ninomae update")
                : ""
            Rectangle { // Its state
                implicitHeight: 32
                implicitWidth: stateRow.implicitWidth + 24
                radius: 16
                color: Appearance.ink(0.07)
                Row {
                    id: stateRow
                    anchors.centerIn: parent
                    spacing: 6
                    readonly property color tone: plugin.status === "unreachable" || plugin.status === "missing" ? Appearance.colors.colError
                        : Appearance.colors.colOnLayer1
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: plugin.status === "missing" || plugin.status === "unreachable" ? "extension_off" : "extension"
                        iconSize: 16
                        color: stateRow.tone
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: plugin.status === "outdated" ? Translation.tr("Restart Steam")
                            : plugin.status === "unreachable" ? Translation.tr("Not answering")
                            : plugin.status === "installed" ? Translation.tr("Steam closed")
                            : Translation.tr("Not set up")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: stateRow.tone
                    }
                }
            }
        }
    }
    ProtonGeSection { steam: steamDownloads }
    ContentSection {
        title: Translation.tr("Keys")
        icon: "key"
        component KeyLink: RippleButtonWithIcon { // Where to get one, until there is one
            required property string url
            materialIcon: "open_in_new"
            mainText: Translation.tr("Get a key")
            onClicked: Quickshell.execDetached(["xdg-open", url])
        }
        StyledText { // While the keyring is locked
            Layout.fillWidth: true
            Layout.margins: 16
            visible: !KeyringStorage.loaded
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: Translation.tr("Your keyring is locked, so the keys can't be read or saved right now. Log out and back in (logging in unlocks it), then come back here.")
        }
        SettingRow {
            text: Translation.tr("Steam Web API")
            description: Translation.tr("Your games, playtime and last played")
            KeyLink { visible: steamKey.text === ""; url: "https://steamcommunity.com/dev/apikey" }
            tooltip: Translation.tr("Optional. Keeps your library to the games you own (and family-shared ones). From steamcommunity.com/dev/apikey. Stored in your system keyring")
            SecretChip { // Hidden until shown: they're personal credentials
                id: steamKey
                enabled: KeyringStorage.loaded
                placeholderText: Translation.tr("Paste your key")
                text: KeyringStorage.get("gameLauncher", "steamApiKey") || Config.options.gameLauncher.steamApiKey
                onEditingFinished: if (text !== KeyringStorage.get("gameLauncher", "steamApiKey")) {
                    KeyringStorage.set("gameLauncher", "steamApiKey", text);
                    Config.options.gameLauncher.steamApiKey = "";
                }
            }
        }
        SettingRow {
            text: Translation.tr("SteamGridDB")
            description: Translation.tr("Covers, banners and logos to pick from")
            KeyLink { visible: gridKey.text === ""; url: "https://www.steamgriddb.com/profile/preferences/api" }
            tooltip: Translation.tr("Optional. An API key, stored in your system keyring")
            SecretChip { // Hidden until shown: they're personal credentials
                id: gridKey
                enabled: KeyringStorage.loaded
                placeholderText: Translation.tr("Paste your key")
                text: KeyringStorage.get("gameLauncher", "steamGridDbApiKey") || Config.options.gameLauncher.steamGridDbApiKey
                onEditingFinished: if (text !== KeyringStorage.get("gameLauncher", "steamGridDbApiKey")) {
                    KeyringStorage.set("gameLauncher", "steamGridDbApiKey", text);
                    Config.options.gameLauncher.steamGridDbApiKey = "";
                }
            }
        }
    }
}
