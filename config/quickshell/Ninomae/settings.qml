//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
// Tells the services they're in the Settings window, not the shell (no battery warnings or notification server)
//@ pragma Env NINOMAE_SETTINGS_APP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
// Adjust this to make the app smaller or larger
//@ pragma Env QT_SCALE_FACTOR=1
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings
import qs.modules.common.functions as CF
ApplicationWindow {
    id: root
    property real contentPadding: 8
    // In groups in the page list; the description goes under the page's title
    property var pages: [
        { name: Translation.tr("Appearance"), group: Translation.tr("Look"), icon: "palette", component: "modules/settings/AppearanceConfig.qml",
            description: Translation.tr("Wallpaper, colours and theming") },
        { name: Translation.tr("Bar & dock"), group: Translation.tr("Look"), icon: "toast", iconRotation: 180, component: "modules/settings/BarConfig.qml",
            description: Translation.tr("Shape, what's on it, the tray and the dock") },
        { name: Translation.tr("Sidebar & notifications"), group: Translation.tr("Look"), icon: "side_navigation", component: "modules/settings/SidebarConfig.qml",
            description: Translation.tr("What's in the sidebar, quick toggles and pop-ups") },
        { name: Translation.tr("Display"), group: Translation.tr("Devices"), icon: "monitor", component: "modules/settings/DisplayConfig.qml",
            description: Translation.tr("Resolution, brightness, HDR and night light") },
        { name: Translation.tr("Input"), group: Translation.tr("Devices"), icon: "mouse", component: "modules/settings/InputConfig.qml",
            description: Translation.tr("Keyboard, mouse, touchpad and pointer") },
        { name: Translation.tr("Lock & power"), group: Translation.tr("Devices"), icon: "lock", component: "modules/settings/LockPowerConfig.qml",
            description: Battery.available ? Translation.tr("The lock screen and the battery") : Translation.tr("The lock screen") },
        { name: Translation.tr("Games"), group: Translation.tr("Gaming"), icon: "sports_esports", component: "modules/settings/GameLauncherConfig.qml",
            description: Translation.tr("The launcher, the overlay, Steam and GE-Proton") },
        { name: Translation.tr("Crosshair"), group: Translation.tr("Gaming"), icon: "my_location", component: "modules/settings/CrosshairConfig.qml",
            description: Translation.tr("Its look, part by part, with a live preview") },
        { name: Translation.tr("Calendar & weather"), group: Translation.tr("Apps"), icon: "calendar_month", component: "modules/settings/CalendarConfig.qml",
            description: Translation.tr("The forecast, and your CalDAV calendars") },
        { name: Translation.tr("Search"), group: Translation.tr("Apps"), icon: "search", component: "modules/settings/SearchConfig.qml",
            description: Translation.tr("What app search finds and where the web goes") },
        { name: Translation.tr("Captures"), group: Translation.tr("Apps"), icon: "photo_camera", component: "modules/settings/CapturesConfig.qml",
            description: Translation.tr("Screenshots, recordings and clips, and where they go") },
        { name: Translation.tr("Windows"), group: Translation.tr("System"), icon: "select_window", component: "modules/settings/WindowRulesConfig.qml",
            description: Translation.tr("How windows look and tile, and rules for single apps") },
        { name: Translation.tr("Keybinds"), group: Translation.tr("System"), icon: "keyboard", component: "modules/settings/KeybindsConfig.qml",
            description: Translation.tr("Every shortcut, read live from Hyprland. Change them here") },
        { name: Translation.tr("Advanced"), group: Translation.tr("System"), icon: "construction", component: "modules/settings/AdvancedConfig.qml",
            description: Translation.tr("Your default apps, a backup of your settings, and expert options") },
        { name: Translation.tr("About"), group: Translation.tr("System"), icon: "info", component: "modules/settings/About.qml",
            description: Translation.tr("Versions and system info") }
    ]
    // NINOMAE_SETTINGS_PAGE=keybinds (pageIndex) opens straight on that page
    property int currentPage: {
        return Math.max(0, pageIndex(Quickshell.env("NINOMAE_SETTINGS_PAGE") ?? ""));
    }
    // A page by name, any case: its whole name, else what it starts with, else a word in it ("bar" and "dock" are
    // Bar & dock, "power" is Lock & power). -1: none
    function pageIndex(name) {
        const wanted = name.trim().toLowerCase();
        if (wanted === "") return -1;
        const names = pages.map(page => page.name.toLowerCase());
        for (const fits of [n => n === wanted, n => n.startsWith(wanted), n => n.split(/\W+/).includes(wanted)]) {
            const index = names.findIndex(fits);
            if (index >= 0) return index;
        }
        console.warn("[Settings] There's no page called", name);
        return -1;
    }
    visible: true
    // For checking the design: NINOMAE_SETTINGS_SNAPSHOT=/dir renders every page, all of it, to /dir/NN-name.png
    // and quits. It takes no input meanwhile, so a click meant for something else can't change a setting
    readonly property string snapshotDir: Quickshell.env("NINOMAE_SETTINGS_SNAPSHOT") ?? ""
    flags: snapshotDir !== "" ? (Qt.Window | Qt.WindowTransparentForInput) : Qt.Window
    property int snapshotPage: -1
    Timer {
        running: root.snapshotDir !== "" && Config.ready
        interval: 1500
        repeat: true
        onTriggered: {
            if (root.snapshotPage >= root.pages.length) { stop(); Qt.quit(); return; } // A turn after the last one: it's saved by now
            if (root.snapshotPage >= 0) {
                const page = pageLoader.item;
                const target = page?.column ?? page;
                const n = root.snapshotPage;
                const file = `${root.snapshotDir}/${String(n + 1).padStart(2, "0")}-${root.pages[n].name.replace(/[^A-Za-z]+/g, "-")}.png`;
                target?.grabToImage(result => result.saveToFile(file));
            }
            root.snapshotPage += 1;
            if (root.snapshotPage < root.pages.length) root.currentPage = root.snapshotPage;
        }
    }
    onClosing: Qt.quit()
    title: "Ninomae Settings"
    // scripts/open-settings.sh calls this when Settings is already open: switch page and come forward
    IpcHandler {
        target: "settings"
        // The background colour it shows: switchwall.sh waits for the new one before a theme change is revealed
        function background(): string { return Appearance.m3colors.m3background.toString(); }
        // `qs -p settings.qml ipc call settings search "blur"`: fills the search box
        function search(text: string): void {
            headerBar.searchField.text = text;
            headerBar.searchField.forceActiveFocus();
        }
        // Opens the best match for `text`, like pressing Enter in the search box
        function jump(text: string): void {
            root.openResult(searchIndex.results(text)[0]);
        }
        function open(page: string): void {
            const index = root.pageIndex(page);
            if (index >= 0) root.currentPage = index;
            root.raise();
            root.requestActivate();
            Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.focus({ window = "title:^${root.title}$" })`]);
        }
    }
    // ── Search ──
    SettingsSearch {
        id: searchIndex
        pages: root.pages
    }
    readonly property string query: headerBar.searchField.text
    property string shownQuery: "" // What the results panel shows: the last query, kept while the panel folds away
    // A page's results together, each page where its best one ranks
    readonly property var shownResults: {
        const groups = [], best = searchIndex.results(shownQuery);
        for (const r of best) {
            const group = groups.find(g => g[0].page === r.page);
            if (group) group.push(r);
            else groups.push([r]);
        }
        // The same name twice on a page: its section tells them apart
        for (const group of groups) for (const r of group) r.twice = group.some(o => o !== r && o.label === r.label);
        const all = [].concat(...groups); // No flat in this JS engine
        all.total = best.total ?? 0;
        return all;
    }
    readonly property var results: query !== "" ? shownResults : [] // What Up, Down and Enter act on
    property int selectedResult: 0
    onQueryChanged: {
        if (query === "") return; // Folding away: the panel keeps its rows and highlight
        selectedResult = 0;
        shownQuery = query;
        resultsPanel.toTop();
    }
    property var pendingJump: null // { label, section, keybind }: found and highlighted once its page has loaded
    function openResult(result) {
        if (!result) return;
        root.pendingJump = { label: result.label, section: result.section ?? "", keybind: result.keybind, tries: 0, opened: false };
        if (root.currentPage !== result.page) root.currentPage = result.page; // The page loads, then jumpTimer runs
        else jumpTimer.restart();
        headerBar.searchField.text = "";
    }
    // After a page change (or right away on the same page): find the option, scroll to it and flash it
    Timer {
        id: jumpTimer
        interval: 120
        onTriggered: {
            const jump = root.pendingJump;
            const page = pageLoader.item;
            if (!jump || !page) return;
            if (jump.keybind) {
                page.applyQuery?.(jump.label);
                root.pendingJump = null;
                return;
            }
            // A page that shows one section at a time (the crosshair's parts) opens the result's first, then it's found a
            // moment later. Within its section: two options can share a name ("Gap from the centre")
            if (!jump.opened) { // The result's section, or the result when it's a section itself
                jump.opened = true;
                if (page.openSection?.(jump.section || jump.label)) { restart(); return; }
            }
            const scope = jump.section ? root.findItem(page, jump.section) : null;
            const target = (scope ? root.findItem(scope, jump.label) : null) ?? root.findItem(page, jump.label);
            if (!target && ++jump.tries < 10) { restart(); return; } // Not built yet (monitors, keyring): try again
            root.pendingJump = null;
            if (target) root.reveal(target);
        }
    }
    // The first visible item showing `label` (a row, a section's title, a field's placeholder)
    function findItem(item, label) {
        const stack = [item];
        while (stack.length > 0) {
            const node = stack.shift();
            if (node !== item && [node.text, node.title, node.placeholderText, node.mainText].includes(label)) {
                let shown = node;
                while (shown && !shown.visible) shown = shown.parent; // Hidden until something above is on: show that
                return shown;
            }
            for (const child of node.children ?? []) stack.push(child);
        }
        return null;
    }
    function reveal(target) {
        let flick = target.parent;
        while (flick && flick.contentY === undefined) flick = flick.parent;
        if (!flick) return;
        const pos = target.mapToItem(flick.contentItem, 0, 0);
        flick.contentY = Math.max(0, Math.min(pos.y - 60, flick.contentHeight - flick.height));
        highlightComponent.createObject(flick.contentItem, {
            x: pos.x - 6, y: pos.y - 4, width: target.width + 12, height: target.height + 8
        });
    }
    // An accent glow over the found option: in the page's own content, so it scrolls with it
    Component {
        id: highlightComponent
        Rectangle {
            id: glow
            radius: Appearance.rounding.normal
            color: CF.ColorUtils.transparentize(Appearance.colors.colPrimary, 0.85)
            border.width: 2
            border.color: Appearance.colors.colPrimary
            opacity: 0
            SequentialAnimation on opacity {
                running: true
                NumberAnimation { to: 1; duration: 150 }
                PauseAnimation { duration: 1100 }
                NumberAnimation { to: 0; duration: 500 }
                ScriptAction { script: glow.destroy() }
            }
        }
    }
    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Config.readWriteDelay = 0 // Settings app always only sets one var at a time so delay isn't needed
        LoginScreen.load()
    }
    minimumWidth: 750
    minimumHeight: 500
    // As the window rule "settings-window" floats it: 77 % × 80 % of the screen
    readonly property size openSize: Appearance.screenShare(Screen.width, Screen.height, 0.77, 0.8)
    width: openSize.width
    height: openSize.height
    // Glass (Settings → Appearance → Glass panels): the bar's 80 % over Hyprland's window blur, as the control centre;
    // the rows (ContentSection, SettingsCard…) read `glass`, and `insetLists` gives it the control centre's look:
    // each group one glass card under its name, the rows flat on it with hairlines from `insetIndent`
    readonly property bool glass: true
    readonly property bool insetLists: true
    readonly property bool wellLights: false // Its cards are flat: the rim alone, no light along the top
    // How much lower the header is once the page has scrolled (ContentPage leaves that much room over its cards)
    readonly property real headerRoom: 28
    readonly property real insetIndent: 16 // Its rows start with their name (the control centre's, with an icon)
    color: Appearance.colors.colWindowGlass
    Rectangle { // Glass: the edge light along the top, brightest in the middle, as the control centre's
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 160; rightMargin: 160 }
        height: 1
        z: 10
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: CF.ColorUtils.transparentize(Appearance.colors.colInk, 0.6) }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    // Ctrl K / Ctrl F: search. Ctrl Page Up / Down: the page before / after. Ctrl Tab: round and round
    Shortcut { sequences: ["Ctrl+K", "Ctrl+F"]; onActivated: headerBar.searchField.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+PgDown"; onActivated: root.currentPage = Math.min(root.currentPage + 1, root.pages.length - 1) }
    Shortcut { sequence: "Ctrl+PgUp"; onActivated: root.currentPage = Math.max(root.currentPage - 1, 0) }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: root.currentPage = (root.currentPage + 1) % root.pages.length }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: root.currentPage = (root.currentPage - 1 + root.pages.length) % root.pages.length }
    ColumnLayout {
        anchors {
            fill: parent
            margins: contentPadding
        }
        RowLayout { // Sidebar + content
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.contentPadding
            PageMenu { // You, the pages in their groups (the open one with its line), Collapse
                pages: root.pages.map(page => Object.assign({ status: page.description }, page))
                currentPage: root.currentPage
                stateFile: `${CF.FileUtils.trimFileProtocol(Directories.state)}/user/settings_app.json`
                narrow: root.width <= 900
                compact: true
                expandedWidth: 226
                title: SystemInfo.username
                subtitle: SystemInfo.distroName.replace(/\s*\(.*\)$/, "") // "Fedora Linux 44", not the edition
                onPageChosen: index => root.currentPage = index
            }
            Item { // The open page
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                Item { // Lined up with the page's cards (ContentPage's column: 20 px margin, Appearance.pageColumnWidth)
                    id: pageHeader
                    z: 1 // Over the search results' frame
                    anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 20 - 10 * slim } // Close sits as far from the top edge as from the right
                    height: headerBar.implicitHeight + 18 - 8 * slim
                    // It draws in as fast as the page scrolls under it, so the page never jumps. Another page: it glides
                    property real slim: Math.max(0, Math.min(1, pageLoader.scrolled / root.headerRoom))
                    Behavior on slim { enabled: pageLoader.changing; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    SettingsHeader {
                        id: headerBar
                        width: Appearance.pageColumnWidth(parent.width - 40)
                        x: (parent.width - width) / 2
                        slim: pageHeader.slim
                        joined: Math.min(1, resultsPanel.reveal)
                        found: root.results.length
                        foundInAll: root.results.total ?? 0
                        section: pageLoader.item?.section ?? ""
                        page: pageLoader.shownPage // The page on screen: it changes as that one swaps in, not before
                        onCloseClicked: root.close()
                        onSearchMoved: step => root.selectedResult = Math.max(0, Math.min(root.selectedResult + step, root.results.length - 1))
                        onSearchAccepted: root.openResult(root.results[root.selectedResult])
                    }
                }
                Item { // The page: two loaders, the one shown and a spare that builds the next page while this one stays
                    id: pageLoader
                    anchors {
                        top: parent.top
                        topMargin: 10 + headerBar.slimHeight + 10 // Under the header at its slimmest
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    property bool changing: false // To another page
                    readonly property real scrolled: item?.contentY ?? 0
                    property PageLoader shown: loaderA
                    readonly property PageLoader spare: shown === loaderA ? loaderB : loaderA
                    readonly property var item: shown.item
                    readonly property var shownPage: root.pages.find(p => shown.source.toString().endsWith(p.component)) ?? root.pages[root.currentPage]
                    function wanted(loader) { return loader.source.toString().endsWith(root.pages[root.currentPage].component); }
                    // Built: the first page just shows; a page changed to swaps in (unless it's no longer the one wanted)
                    function built(loader) {
                        if (loader === shown) {
                            compileTimer.start(); // The first page: the others get compiled while you look at it
                        } else {
                            if (!wanted(loader)) return;
                            swapAnim.from = shown;
                            swapAnim.to = loader;
                            changing = true;
                            shown = loader;
                            swapAnim.start();
                        }
                        if (root.pendingJump) jumpTimer.restart();
                    }
                    Connections {
                        target: root
                        function onCurrentPageChanged() {
                            if (swapAnim.running) { // Mid-swap: finish it at once
                                swapAnim.stop();
                                swapAnim.from.source = "";
                                swapAnim.to.opacity = 1;
                                swapAnim.to.anchors.topMargin = 0;
                            }
                            if (pageLoader.wanted(pageLoader.shown)) { pageLoader.spare.source = ""; return; } // Back before it swapped
                            const next = pageLoader.spare;
                            next.opacity = 0;
                            next.source = root.pages[root.currentPage].component;
                            if (next.status === Loader.Ready && pageLoader.wanted(next)) pageLoader.built(next); // Already there
                        }
                    }
                    // Built off the main thread, a few items a frame, so the window keeps drawing; the old page stays up
                    // meanwhile. A blocking build froze it, faded out, for 100–300 ms before the new page popped in
                    component PageLoader: Loader {
                        anchors.fill: parent
                        asynchronous: true
                        active: Config.ready
                        onLoaded: pageLoader.built(this)
                    }
                    PageLoader {
                        id: loaderA
                        Component.onCompleted: source = root.pages[root.currentPage].component
                    }
                    PageLoader { id: loaderB; opacity: 0 }
                    // The other pages compiled ahead, one at a time once the first is up: a page's first build compiles
                    // it too, about half its time. Held so the engine keeps them
                    property var compiled: []
                    Timer {
                        id: compileTimer
                        interval: 300
                        repeat: true
                        onTriggered: {
                            const page = root.pages.find(p => !pageLoader.compiled.some(c => c.url.toString().endsWith(p.component)));
                            if (!page) { stop(); return; }
                            pageLoader.compiled = [...pageLoader.compiled, Qt.createComponent(page.component, Component.Asynchronous)];
                        }
                    }
                    // The swap, once the new page is built: the old one fades out, then the new one fades in from a little lower
                    SequentialAnimation {
                        id: swapAnim
                        onStopped: pageLoader.changing = false
                        property PageLoader from
                        property PageLoader to
                        NumberAnimation {
                            target: swapAnim.from
                            property: "opacity"
                            to: 0
                            duration: 100
                            easing.type: Appearance.animation.elementMoveExit.type
                            easing.bezierCurve: Appearance.animationCurves.emphasizedFirstHalf
                        }
                        ScriptAction {
                            script: {
                                swapAnim.from.source = ""; // Gone: the spare for the next change
                                swapAnim.to.anchors.topMargin = 20;
                            }
                        }
                        ParallelAnimation {
                            NumberAnimation {
                                target: swapAnim.to
                                property: "opacity"
                                to: 1
                                duration: 200
                                easing.type: Appearance.animation.elementMoveEnter.type
                                easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                            }
                            NumberAnimation {
                                target: swapAnim.to
                                property: "anchors.topMargin"
                                to: 0
                                duration: 200
                                easing.type: Appearance.animation.elementMoveEnter.type
                                easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                            }
                        }
                    }
                }
                Rectangle { // The page has gone under the header: a fine line between them
                    anchors { top: pageLoader.top; horizontalCenter: parent.horizontalCenter }
                    width: headerBar.width
                    height: 1
                    color: Appearance.ink(0.12)
                    opacity: Math.max(0, Math.min(1, (pageLoader.scrolled - root.headerRoom) / 20))
                    visible: opacity > 0
                }
                MouseArea { // A click beside the results puts the search away
                    anchors.fill: pageLoader
                    enabled: root.query !== ""
                    onClicked: headerBar.searchField.text = ""
                }
                SearchResults { // Round the search and Close, under them
                    id: resultsPanel
                    x: headerBar.x + headerBar.width - width + pad
                    y: pageHeader.y + headerBar.searchTop - pad
                    width: headerBar.searchWidth + pad * 2
                    headHeight: headerBar.slimHeight
                    endWidth: headerBar.closeWidth
                    maxHeight: parent.height - y - 12
                    results: root.shownResults
                    pages: root.pages
                    query: root.shownQuery
                    selected: root.selectedResult
                    open: root.query !== ""
                    onChosen: result => root.openResult(result)
                }
            }
        }
    }
}
