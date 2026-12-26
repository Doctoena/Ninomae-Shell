import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Updates, in Settings → About: whether there are any, over what the last ones brought or what's waiting. The
 * installer's parts tick off while it updates, then what's new and Restart. All of the changes are in ChangesSection.
 * setup/background.py runs the update apart from this window and writes how far it is to a file read here, so closing
 * Settings doesn't stop it and opening it again finds it.
 */
ContentSection {
    id: root
    property var version: null // The shell's: { hash, date }, null when it isn't a git checkout
    title: Translation.tr("Updates")
    icon: "system_update"

    // ── What's waiting: fetched when the page opens, and on Check ──
    property string checked: "checking" // checking, latest, behind, failed
    property int behind: 0
    property var waiting: [] // The titles of the changes you don't have
    // Parts put in from these files can be older than files that match GitHub: the login screen (copied into
    // /usr/share with sudo) and the drawer plugin (built, and only rebuilt at login or on a shell restart)
    property var partsBehind: [] // "login", "drawers"
    readonly property bool updatable: state === "behind" || (state === "latest" && partsBehind.length > 0)
    function check() {
        if (checkProc.running || partsProc.running) return;
        root.checked = "checking";
        checkProc.running = true;
    }
    Process {
        id: checkProc
        running: root.version !== null
        command: ["bash", "-c", 'cd "$1" && timeout 20 git fetch -q && git rev-list --count HEAD..@{u} && git log --no-merges --format=%s HEAD..@{u}', "check-updates", Directories.dotfiles]
        stdout: StdioCollector { id: checkOut }
        onExited: exitCode => {
            const lines = checkOut.text.trim().split("\n");
            root.behind = parseInt(lines[0]) || 0;
            root.waiting = lines.slice(1);
            if (exitCode === 0 && root.behind === 0) partsProc.running = true; // "checking" until it answers
            else root.checked = exitCode !== 0 ? "failed" : "behind";
        }
    }

    Process { // The installer's own tests (setup/components): one line for each part that's behind
        id: partsProc
        command: ["bash", "-c", `DOTFILES="$1"; . "$1/setup/components/sddm.sh"; . "$1/setup/components/shell.sh"
            login_theme_outdated && echo login; blobs_current || echo drawers; exit 0`, "parts-behind", Directories.dotfiles]
        stdout: StdioCollector { id: partsOut }
        onExited: {
            root.partsBehind = partsOut.text.split("\n").filter(l => l === "login" || l === "drawers");
            root.checked = "latest";
        }
    }
    readonly property string partsBehindText: {
        const login = partsBehind.includes("login"), drawers = partsBehind.includes("drawers");
        return login && drawers ? Translation.tr("The login screen and drawer plugin are older than your files")
            : login ? Translation.tr("The login screen is older than your files")
            : drawers ? Translation.tr("The drawer plugin is older than your files") : "";
    }

    // ── The update: the progress file (setup/progress.sh), null without one ──
    property var run: null
    readonly property string state: run?.state ?? root.checked // running, done, failed (run), or the above
    readonly property bool stopped: run?.state === "failed"
    readonly property var parts: run?.parts ?? []
    readonly property int finished: parts.filter(p => p.status !== "wait" && p.status !== "now").length
    readonly property var problems: parts.filter(p => p.status === "fail" || p.status === "todo")
    readonly property int failures: parts.filter(p => p.status === "fail").length
    readonly property string progressFile: `${Directories.runtime}/ninomae-update.json`
    function update() {
        Quickshell.watchFiles = false; // New files mustn't reload this window halfway
        root.showAll = false;
        root.run = { state: "running", pid: 0, doing: Translation.tr("Starting"), parts: [], needs: [] };
        startTimeout.restart();
        Quickshell.execDetached(["bash", "-c", 'rm -f "$2"; exec python3 -I "$1/setup/background.py"', "update", Directories.dotfiles, root.progressFile]);
    }
    function stoppedBy(why) { root.run = Object.assign({}, root.run, { state: "failed", error: why }); }
    function restart() {
        Quickshell.execDetached(["bash", "-c", 'rm -f "$1"; exec "$2"', "restart", root.progressFile, `${Quickshell.env("HOME")}/.config/hypr/hyprland/scripts/restart_shell.sh`]);
    }
    FileView {
        id: progress
        property bool ready: false // Once an old one is cleared away
        path: ready ? root.progressFile : ""
        printErrors: false
        onLoaded: {
            let read = null;
            try { read = JSON.parse(text()); } catch (e) { return; }
            startTimeout.stop();
            if (read.state === "running") Quickshell.watchFiles = false;
            if (read.state !== "running" && root.run?.state !== read.state) newsProc.running = true;
            root.run = read;
        }
    }
    Timer { // While it updates
        interval: 400
        repeat: true
        running: root.state === "running"
        onTriggered: progress.reload()
    }
    Timer { id: startTimeout; interval: 15000; onTriggered: root.stoppedBy(Translation.tr("The installer didn't start")) }
    Timer { // Killed, it can't say so itself
        interval: 3000
        repeat: true
        running: root.state === "running" && (root.run?.pid ?? 0) > 0
        onTriggered: aliveProc.running = true
    }
    Process {
        id: aliveProc
        command: ["bash", "-c", 'kill -0 "$1" 2>/dev/null || grep -qv \'"state":"running"\' "$2"', "alive", `${root.run?.pid ?? 0}`, root.progressFile]
        onExited: exitCode => { if (exitCode !== 0 && root.state === "running") root.stoppedBy(Translation.tr("It stopped before it was done")); }
    }
    Process { // An update from before: one the shell has been restarted since is old news
        running: true
        command: ["bash", "-c", `
            [[ -f $1 ]] || exit 0
            if ! grep -q '"state":"running"' "$1"; then
                shell=$(pgrep -of '^qs -c Ninomae$') && up=$(ps -o etimes= -p "$shell") \\
                    && (( $(date +%s) - up > $(stat -c %Y "$1") )) && rm -f "$1"
            fi; exit 0`, "before", root.progressFile]
        onExited: progress.ready = true
    }

    // ── The newest ones you have ──
    property var recent: []
    Process {
        running: root.version !== null
        command: ["git", "-C", Directories.dotfiles, "log", "--no-merges", "--format=%s", "-60"]
        stdout: StdioCollector { onStreamFinished: root.recent = text.trim().split("\n") }
    }

    // ── What the update brought: the range the installer noted (setup/news.sh) ──
    property var news: []
    Process {
        id: newsProc
        command: ["bash", "-c", 'read -r from to <"${XDG_STATE_HOME:-$HOME/.local/state}/ninomae-install/news" && git -C "$1" log --no-merges --format=%s "$from..$to"', "news", Directories.dotfiles]
        stdout: StdioCollector { onStreamFinished: root.news = text.trim().split("\n") }
    }

    function day(date) {
        const then = new Date(`${date}T12:00`), days = Math.round((new Date().setHours(12, 0, 0, 0) - then) / 86400000);
        return days === 0 ? Translation.tr("today") : days === 1 ? Translation.tr("yesterday") : then.toLocaleDateString(Qt.locale(), "d MMMM yyyy");
    }

    // Titles ("Calendar: a week view") by the part before the colon, as `ninomae news` does: [{ name, texts }]
    function byPart(titles) {
        const parts = new Map();
        for (const title of titles) {
            if (!title) continue;
            const m = title.match(/^([^:]{1,24}): (.+)$/);
            const name = m ? m[1] : Translation.tr("Also"), text = (m ? m[2] : title).split(" - ")[0], key = m ? name.toLowerCase() : "~";
            if (["readme", "gitignore", "audit"].includes(key)) continue;
            if (!parts.has(key)) parts.set(key, { name, texts: [], last: !m });
            parts.get(key).texts.push(text.charAt(0).toUpperCase() + text.slice(1));
        }
        const all = [...parts.values()]; // Not sort(): it doesn't keep equals in order here
        return [...all.filter(p => !p.last), ...all.filter(p => p.last)];
    }
    readonly property var changes: byPart(state === "done" ? news : state === "behind" ? waiting : recent)
    readonly property int firstFew: 4 // As many rows as the computer's tiles beside it
    readonly property bool working: state === "running" || stopped // The installer's parts are shown instead
    readonly property bool hasMore: !working && (changes.length > firstFew || changes.some(c => c.texts.length > 1))
    property bool showAll: false
    function iconFor(name) {
        const icons = [[/media|player|volume/, "music_note"], [/calendar/, "calendar_month"], [/recorder/, "videocam"], [/zen/, "language"], [/news/, "newspaper"], [/clock/, "schedule"], [/search/, "manage_search"], [/screenshot|captures|clips/, "screenshot_region"],
            [/notification/, "notifications"], [/sidebar/, "side_navigation"], [/bar\b/, "toast"], [/drawer/, "toast"], [/control centre/, "tune"],
            [/settings/, "settings"], [/session|power/, "power_settings_new"], [/lock|login/, "lock"], [/launcher|game|steam|achievements/, "sports_esports"],
            [/downloads|install|update/, "download"], [/welcome/, "waving_hand"], [/customi[sz]e|wallpaper|colour/, "palette"],
            [/weather/, "partly_cloudy_day"], [/display/, "monitor"], [/keyb/, "keyboard"], [/crosshair/, "my_location"]];
        return icons.find(i => i[0].test(name.toLowerCase()))?.[1] ?? "auto_awesome";
    }

    component Line: StyledText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: root.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
    }
    component MainButton: RippleButton { // The one that does the thing, in the accent
        id: mainButton
        property string symbol
        property string label
        implicitHeight: 38
        horizontalPadding: 14
        buttonRadius: height / 2
        toggled: true
        colBackgroundToggled: Appearance.colors.colPrimary
        colBackgroundToggledHover: Appearance.colors.colPrimaryHover
        colRippleToggled: Appearance.colors.colPrimaryActive
        contentItem: Row {
            spacing: 6
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: mainButton.symbol; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnPrimary }
            StyledText { anchors.verticalCenter: parent.verticalCenter; text: mainButton.label; font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.DemiBold; color: Appearance.colors.colOnPrimary }
        }
    }

    SettingsCard {
        padding: 10
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 52
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            spacing: 8
            Rectangle {
                Layout.rightMargin: 6
                implicitWidth: 44
                implicitHeight: 44
                radius: 22
                color: Qt.alpha(statusMark.color, 0.16)
                MaterialSymbol {
                    id: statusMark
                    anchors.centerIn: parent
                    text: ({ running: "download", done: "check", behind: "download", latest: root.partsBehind.length > 0 ? "download" : "check", failed: root.stopped ? "priority_high" : "cloud_off" })[root.state] ?? "refresh"
                    iconSize: 23
                    color: root.state === "failed" ? Appearance.colors.colError : Appearance.colors.colPrimary
                }
            }
            RowText {
                text: {
                    switch (root.state) {
                    case "running": return Translation.tr("Updating");
                    case "done": return root.failures === 0 ? Translation.tr("Updated")
                        : root.failures === 1 ? Translation.tr("Updated, but one part failed") : Translation.tr("Updated, but %1 parts failed").arg(root.failures);
                    case "behind": return root.behind === 1 ? Translation.tr("1 update") : Translation.tr("%1 updates").arg(root.behind);
                    case "latest": return Translation.tr("Up to date");
                    case "failed": return root.stopped ? Translation.tr("The update stopped") : Translation.tr("Couldn't check");
                    default: return Translation.tr("Checking");
                    }
                }
                description: {
                    const yours = root.version ? Translation.tr("Yours is from %1, %2").arg(root.day(root.version.date)).arg(root.version.hash) : "";
                    if (root.stopped) return root.run.error;
                    switch (root.state) {
                    case "running": return root.parts.length === 0 ? Translation.tr("Starting")
                        : Translation.tr("Part %1 of %2. You can close Settings, it carries on").arg(Math.min(root.finished + 1, root.parts.length)).arg(root.parts.length);
                    case "done": return Translation.tr("Restart the shell to load it. Settings closes too");
                    case "failed": return Translation.tr("GitHub couldn't be reached");
                    case "behind": return Translation.tr("Updating keeps your settings");
                    case "latest": return root.partsBehindText || yours;
                    default: return yours;
                    }
                }
                descriptionColor: root.state === "failed" ? Appearance.colors.colError : root.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
            }
            RippleButtonWithIcon {
                visible: root.hasMore
                materialIcon: root.showAll ? "expand_less" : "history"
                mainText: root.showAll ? Translation.tr("Show less") : Translation.tr("All changes")
                onClicked: root.showAll = !root.showAll
            }
            RippleButtonWithIcon {
                visible: (root.stopped || root.failures > 0) && !!root.run?.log && root.state !== "running"
                materialIcon: "description"
                mainText: Translation.tr("Log")
                onClicked: Qt.openUrlExternally(`file://${root.run.log}`)
            }
            RippleButtonWithIcon {
                visible: root.state === "done" && root.failures > 0
                materialIcon: "refresh"
                mainText: Translation.tr("Try again")
                onClicked: root.update()
            }
            RippleButtonWithIcon {
                visible: !root.run && !root.updatable
                enabled: root.state !== "checking"
                materialIcon: "refresh"
                mainText: Translation.tr("Check")
                onClicked: root.check()
            }
            MainButton { visible: root.updatable; symbol: "download"; label: Translation.tr("Update"); onClicked: root.update() }
            MainButton { visible: root.stopped; symbol: "refresh"; label: Translation.tr("Try again"); onClicked: root.update() }
            MainButton { visible: root.state === "done"; symbol: "restart_alt"; label: Translation.tr("Restart"); onClicked: root.restart() }
        }

        Rectangle { // How far it is
            visible: root.state === "running"
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            implicitHeight: 6
            radius: 3
            color: Appearance.ink(0.09)
            Rectangle {
                width: parent.width * (root.parts.length ? (root.finished + 0.4) / root.parts.length : 0.02)
                height: parent.height
                radius: 3
                color: Appearance.colors.colPrimary
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }

        // The installer's parts: all of them while it runs or if it stopped, else the ones that need a look
        Repeater {
            model: root.state === "running" || root.stopped ? root.parts.length : root.state === "done" ? root.problems.length : 0
            RowLayout {
                id: part
                required property int index
                readonly property var it: (root.state === "done" ? root.problems : root.parts)[index] ?? {}
                readonly property bool waits: it.status === "wait"
                readonly property bool now: it.status === "now" && root.state === "running"
                readonly property bool bad: it.status === "fail" || it.status === "todo" || (it.status === "now" && root.stopped)
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 6
                spacing: 10
                Item {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 20
                    implicitHeight: 20
                    Rectangle { // Waiting: a dot. Finished: its mark on a soft round
                        anchors.centerIn: parent
                        visible: !part.now
                        width: part.waits ? 8 : 20
                        height: width
                        radius: width / 2
                        color: part.waits ? Appearance.ink(0.2) : Qt.alpha(part.bad ? Appearance.colors.colError : Appearance.colors.colPrimary, 0.2)
                    }
                    MaterialSymbol {
                        id: mark
                        anchors.centerIn: parent
                        visible: !part.waits
                        text: part.now ? "progress_activity" : part.bad ? "priority_high" : part.it.status === "none" ? "remove" : "check"
                        iconSize: part.now ? 20 : 14
                        color: part.bad ? Appearance.colors.colError : Appearance.colors.colPrimary
                        onTextChanged: rotation = 0
                        Timer { // In steps, as the sections' spinner
                            interval: 33
                            repeat: true
                            running: part.now && root.visible
                            onTriggered: mark.rotation = (mark.rotation + 12) % 360
                        }
                    }
                }
                StyledText {
                    Layout.alignment: Qt.AlignTop
                    Layout.preferredWidth: 110
                    text: part.it.name ?? ""
                    opacity: part.waits ? Appearance.fadeOff : 1
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: part.now ? Font.DemiBold : Font.Normal
                    color: Appearance.colors.colOnLayer1
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 2
                    spacing: 2
                    Line { visible: text !== ""; text: part.now ? root.run?.doing ?? "" : part.it.msg ?? ""; wrapMode: Text.NoWrap; elide: Text.ElideRight }
                    Line { visible: part.bad && text !== ""; text: part.it.notes ?? "" }
                }
            }
        }
        Repeater { // What it left for you (close Steam, say)
            model: root.state === "done" ? root.run?.needs ?? [] : []
            RowLayout {
                id: need
                required property string modelData
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 6
                spacing: 10
                MaterialSymbol { Layout.alignment: Qt.AlignTop; text: "info"; iconSize: 20; color: Appearance.colors.colPrimary }
                Line { text: need.modelData }
            }
        }

        ColumnLayout { // The changes: the newest of each part
            Layout.fillWidth: true
            visible: !root.working && root.changes.length > 0
            spacing: 4
            Repeater {
                model: root.working ? 0 : Math.min(root.changes.length, root.firstFew)
                FactTile {
                    required property int index
                    readonly property var it: root.changes[index] ?? { name: "", texts: [] }
                    symbol: root.iconFor(it.name)
                    name: it.name
                    line: it.texts[0] ?? ""
                    extra: it.texts.length - 1
                    dot: root.state === "behind"
                }
            }
        }
    }
}
