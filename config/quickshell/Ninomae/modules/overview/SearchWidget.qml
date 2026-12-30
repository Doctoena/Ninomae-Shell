import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settingsIndex
import Qt.labs.synchronizer
import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
Item { // Wrapper
    id: root
    property string searchingText: ""
    property string mathResult: ""
    property string mathFor: "" // The sum it's the answer to: a newer one may still be on its way
    property bool copyWhenDone: false // Enter came before the answer
    readonly property string mathQuery: StringUtils.cleanPrefix(searchingText, Config.options.search.prefix.math)
    // The query without its prefix, for highlighting matched letters: worked out once, not in every row
    readonly property string matchQuery: {
        const prefix = Config.options.search.prefix;
        return StringUtils.cleanOnePrefix(searchingText, [prefix.action, prefix.app, prefix.clipboard, prefix.emojis,
            prefix.math, prefix.shellCommand, prefix.webSearch, prefix.vault]);
    }
    // The shell's own windows: not installed apps, so they're added here, above the apps ("settings" opens
    // these Settings rather than GNOME's), each found by any of its `words`
    function shellEntry(name, comment, symbol, words, execute) {
        return {
            key: "ninomae-" + symbol,
            name: name,
            comment: comment,
            kind: comment.includes(" · ") ? comment.split(" · ")[0] : Translation.tr("Shell"), // "Control centre"
            clickActionName: Translation.tr("Open"),
            type: Translation.tr("Shell"),
            shellSymbol: symbol,
            words: words,
            execute: execute
        };
    }
    readonly property var shellEntries: [
        shellEntry(Translation.tr("Volume control"), Translation.tr("Control centre · Sound"), "volume_up",
            ["Volume control", "Control centre"], () => GlobalStates.openControlCenter("sound")),
        shellEntry(Translation.tr("Network"), Translation.tr("Control centre · Network"), "wifi",
            ["Wi-Fi", "Wifi", "Internet", "Network", "Ethernet", "Wired"], () => GlobalStates.openControlCenter("wifi")),
        shellEntry(Translation.tr("Bluetooth"), Translation.tr("Control centre · Bluetooth"), "bluetooth",
            ["Bluetooth"], () => GlobalStates.openControlCenter("bluetooth")),
        shellEntry(Translation.tr("Power mode"), Translation.tr("Control centre · Power"), "bolt",
            ["Power mode", "Power profile", "Battery", "Keep awake"], () => GlobalStates.openControlCenter("power")),
        shellEntry(Translation.tr("Display"), Translation.tr("Control centre · Display"), "brightness_6",
            ["Display", "Brightness", "Night light", "Screen"], () => GlobalStates.openControlCenter("display")),
        shellEntry(Translation.tr("Calendar"), Translation.tr("Your CalDAV calendars"), "calendar_month",
            ["Calendar", "Events", "Agenda"], () => { GlobalStates.calendarOpen = true; }),
        shellEntry(Translation.tr("Screen recorder"), Translation.tr("Record the screen, a window or an area"), "radio_button_checked",
            ["Screen recorder", "Record screen", "Screen recording", "Screencast", "Video capture"], () => ScreenRecorder.open()),
        shellEntry(Translation.tr("Ninomae Settings"), Translation.tr("Everything else"), "settings",
            ["Ninomae Settings"], () => Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh")])),
    ]
    // pavucontrol's own entry is called "Volume Control" too: it only shows for its program name, so that name
    // opens the control centre and "pavucontrol" opens pavucontrol
    readonly property string pavucontrolId: "org.pulseaudio.pavucontrol"
    property var searchActions: [
        {
            action: "accentcolor",
            execute: args => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--noswitch", "--color", ...(args != '' ? [`${args}`] : [])]);
            }
        },
        {
            action: "dark",
            execute: () => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", "dark", "--noswitch"]);
            }
        },
        {
            action: "konachanwallpaper",
            execute: () => {
                Quickshell.execDetached([Quickshell.shellPath("scripts/colors/random/random_konachan_wall.sh")]);
            }
        },
        {
            action: "light",
            execute: () => {
                Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", "light", "--noswitch"]);
            }
        },
        {
            action: "superpaste",
            execute: args => {
                if (!/^(\d+)/.test(args.trim())) { // Invalid if doesn't start with numbers
                    Quickshell.execDetached([
                        "notify-send",
                        Translation.tr("Superpaste"),
                        Translation.tr("Usage: <tt>%1superpaste NUM_OF_ENTRIES[i]</tt>\nSupply <tt>i</tt> when you want images\nExamples:\n<tt>%1superpaste 4i</tt> for the last 4 images\n<tt>%1superpaste 7</tt> for the last 7 entries").arg(Config.options.search.prefix.action),
                        "-a", "Shell"
                    ]);
                    return;
                }
                const syntaxMatch = /^(?:(\d+)(i)?)/.exec(args.trim());
                const count = syntaxMatch[1] ? parseInt(syntaxMatch[1]) : 1;
                const isImage = !!syntaxMatch[2];
                Cliphist.superpaste(count, isImage);
            }
        },
        {
            action: "wallpaper",
            execute: () => {
                Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath]);
            }
        },
        {
            action: "wipeclipboard",
            execute: () => {
                Cliphist.wipe();
            }
        },
    ]
    // The segments under the field: what's searched. A typed prefix (";" clipboard, ":" emoji, ">" apps) lights
    // its segment too, so both ways work
    readonly property var modes: [
        { key: "all", name: Translation.tr("All"), symbol: "apps" },
        { key: "apps", name: Translation.tr("Apps"), symbol: "grid_view" },
        { key: "shell", name: Translation.tr("Shell"), symbol: "tune" },
        { key: "clipboard", name: Translation.tr("Clipboard"), symbol: "content_paste" },
        { key: "emoji", name: Translation.tr("Emoji"), symbol: "mood" },
        ...(root.vaultOn ? [{ key: "vault", name: Translation.tr("Vault"), symbol: "key" }] : []),
    ]
    property string mode: "all"
    readonly property bool vaultOn: Config.options.search.vault.enable // Off: no Vault segment or prefix, rbw never asked
    readonly property var prefixModes: [[Config.options.search.prefix.clipboard, "clipboard"], [Config.options.search.prefix.emojis, "emoji"],
        [Config.options.search.prefix.app, "apps"], [root.vaultOn ? Config.options.search.prefix.vault : "", "vault"]]
        .filter(([p]) => p) // An emptied one (or the vault's, turned off): none
    readonly property string effectiveMode: prefixModes.find(([p]) => root.searchingText.startsWith(p))?.[1] ?? root.mode
    // The query without the prefix that chose its segment
    readonly property string modeQuery: {
        const hit = prefixModes.find(([p]) => root.searchingText.startsWith(p));
        return hit ? root.searchingText.slice(hit[0].length) : root.searchingText;
    }
    readonly property bool typing: modeQuery.trim() !== ""
    readonly property bool listMode: effectiveMode !== "emoji"
    function setMode(m) { // A segment chosen: a prefix typed for another goes
        const hit = prefixModes.find(([p]) => root.searchingText.startsWith(p));
        if (hit) root.setSearchingText(root.modeQuery);
        root.mode = root.modes.some(x => x.key === m) ? m : "all"; // The vault's, turned off: All
        root.focusSearchInput();
    }
    function cycleMode(step) {
        const i = root.modes.findIndex(m => m.key === root.effectiveMode);
        root.setMode(root.modes[(i + step + root.modes.length) % root.modes.length].key);
    }
    readonly property string placeholder: ({
        all: Translation.tr("Search apps and settings"), apps: Translation.tr("Search apps"), shell: Translation.tr("Search the shell"),
        clipboard: Translation.tr("Search what you copied"), emoji: Translation.tr("Search emoji"),
        vault: Translation.tr("Search your Bitwarden vault")
    })[root.mode] ?? ""
    // The keys, from the search field: each segment's view takes them its own way
    readonly property var currentResult: root.listMode ? appResults.currentItem : null
    function move(step) {
        if (root.effectiveMode === "emoji") emojiGrid.move(0, step);
        else if (step > 0) appResults.incrementCurrentIndex();
        else appResults.decrementCurrentIndex();
    }
    function horizontal(step) { // Whether it was used (else the field moves its cursor)
        if (root.effectiveMode === "emoji") { emojiGrid.move(step, 0); return true; }
        return false;
    }
    function activate() {
        if (root.effectiveMode === "emoji") emojiGrid.activate();
        else appResults.currentItem?.clicked();
    }
    QtObject { // The Emoji segment's grid, while it's built
        id: emojiGrid
        property var target: null
        function move(dx, dy) { target?.move(dx, dy); }
        function activate() { target?.activate(); }
    }
    function focusFirstItem() {
        appResults.currentIndex = 0;
    }
    function focusSearchInput() {
        searchBar.forceFocus();
    }
    function cancelSearch() { // Opening starts with an empty search on All (it used to keep the last query, selected)
        root.mathResult = "";
        root.mathFor = "";
        root.copyWhenDone = false;
        searchBar.searchInput.text = "";
        root.searchingText = "";
        root.mode = "all";
        root.pinsOpen = false;
        // And on the first result: the text may have been empty already, so nothing else resets it
        appResults.currentIndex = 0;
        appResults.positionViewAtBeginning();
        // Open at the empty search's height straight away, not the last search's growing into it
        appResults.snapHeight = true;
        appResults.allFit = false;
        appResults.fitHeight = appResults.restFitHeight > 0 ? appResults.restFitHeight : appResults.maxHeight;
        fitTimer.restart();
    }
    function setSearchingText(text) {
        searchBar.searchInput.text = text;
        root.searchingText = text;
    }
    Timer {
        id: nonAppResultsTimer
        interval: 30 // Not qalc on every key of a quick typist
        onTriggered: {
            mathProcess.calculateExpression(root.mathQuery);
        }
    }
    Process {
        id: mathProcess
        property list<string> baseCommand: ["qalc", "-t"]
        property string expression: ""
        function calculateExpression(expression) {
            mathProcess.running = false;
            mathProcess.expression = expression;
            mathProcess.command = baseCommand.concat(expression);
            mathProcess.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                root.mathResult = data;
                root.mathFor = mathProcess.expression;
                if (root.copyWhenDone) Quickshell.clipboardText = data;
                root.copyWhenDone = false;
                root.focusFirstItem();
            }
        }
    }
    Keys.onPressed: event => {
        // Prevent Esc and Backspace from registering
        if (event.key === Qt.Key_Escape)
            return;
        // Handle Backspace: focus and delete character if not focused
        if (event.key === Qt.Key_Backspace) {
            if (!searchBar.searchInput.activeFocus) {
                root.focusSearchInput();
                if (event.modifiers & Qt.ControlModifier) {
                    // Delete word before cursor
                    let text = searchBar.searchInput.text;
                    let pos = searchBar.searchInput.cursorPosition;
                    if (pos > 0) {
                        // Find the start of the previous word
                        let left = text.slice(0, pos);
                        let match = left.match(/(\s*\S+)\s*$/);
                        let deleteLen = match ? match[0].length : 1;
                        searchBar.searchInput.text = text.slice(0, pos - deleteLen) + text.slice(pos);
                        searchBar.searchInput.cursorPosition = pos - deleteLen;
                    }
                } else {
                    // Delete character before cursor if any
                    if (searchBar.searchInput.cursorPosition > 0) {
                        searchBar.searchInput.text = searchBar.searchInput.text.slice(0, searchBar.searchInput.cursorPosition - 1) + searchBar.searchInput.text.slice(searchBar.searchInput.cursorPosition);
                        searchBar.searchInput.cursorPosition -= 1;
                    }
                }
                // Always move cursor to end after programmatic edit
                searchBar.searchInput.cursorPosition = searchBar.searchInput.text.length;
                event.accepted = true;
            }
            // If already focused, let TextField handle it
            return;
        }
        // Only handle visible printable characters (ignore control chars, arrows, etc.)
        if (event.text && event.text.length === 1 && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Return && event.key !== Qt.Key_Delete && event.text.charCodeAt(0) >= 0x20) // ignore control chars like Backspace, Tab, etc.
        {
            if (!searchBar.searchInput.activeFocus) {
                root.focusSearchInput();
                // Insert the character at the cursor position
                searchBar.searchInput.text = searchBar.searchInput.text.slice(0, searchBar.searchInput.cursorPosition) + event.text + searchBar.searchInput.text.slice(searchBar.searchInput.cursorPosition);
                searchBar.searchInput.cursorPosition += 1;
                event.accepted = true;
                root.focusFirstItem();
            }
        }
    }
    // ---- The results, for the segment ----
    // Apps for the query (or all, most used first, with none), without game shortcuts: Apps and All share them. The ones
    // whose name has it, then the ones it says what they're for, then names it's the initials or word starts of ("vscode").
    // Nothing found: the ones a typo away, unless `exact`
    function appEntries(query, exact = false) {
        const mine = e => !root.isGameShortcut(e) && e.id !== root.pavucontrolId;
        const q = query.trim().toLowerCase();
        let found = [];
        if (q !== "") {
            const named = root.byWordStart(AppSearch.fuzzyQuery(query).filter(e => mine(e) && StringUtils.placesIn(e.name, query)), query);
            const whole = named.filter(e => e.name.toLowerCase().includes(q));
            const about = AppSearch.aboutMatches(query).filter(e => mine(e) && !whole.includes(e)).slice(0, 6);
            found = [...whole, ...about, ...named.filter(e => !whole.includes(e) && !about.includes(e))];
        }
        if (found.length === 0 && q !== "" && !exact) found = AppSearch.typoMatches(query, AppSearch.list, e => [e.name]).filter(mine);
        const list = query.trim() === ""
            ? AppSearch.list.filter(e => !root.isGameShortcut(e))
                .map(entry => ({ entry: entry, score: Config.options.search.mostUsedFirst ? AppSearch.usageScore(entry) : 0 }))
                .sort((a, b) => b.score - a.score || a.entry.name.localeCompare(b.entry.name))
                .map(({ entry }) => entry)
            : found;
        return list.map(entry => {
            entry.clickActionName = Translation.tr("Launch");
            entry.type = Translation.tr("App");
            entry.key = entry.execute;
            return entry;
        });
    }
    // How well a name matches: 0 it starts with what's typed, 1 a word in it does, 2 the letters are only inside it.
    // The shell's own names count from after "Ninomae" ("settings": Ninomae Settings starts with it)
    function matchRank(name, query) {
        const n = String(name ?? "").toLowerCase().replace(/^ninomae\s+/, ""), q = query.trim().toLowerCase();
        if (q === "" || n.startsWith(q)) return 0;
        return n.split(/[\s\-_.&]+/).some(w => w.startsWith(q)) ? 1 : 2;
    }
    // Word starts first ("fi": Files before Color Profile Viewer), the fuzzy order kept within each
    function byWordStart(list, query) {
        return list.map((e, i) => ({ e: e, i: i, r: root.matchRank(e.name, query) }))
            .sort((a, b) => a.r - b.r || a.i - b.i).map(x => x.e);
    }
    // The Vault segment: your Bitwarden logins (services/Vault.qml), asked for as it opens. Not set up or locked, one
    // row saying so with what to do. A login: Copy password, then Copy username, Copy code (its 2FA code) and Open site.
    // All shows the best few logins too, once unlocked
    onEffectiveModeChanged: if (effectiveMode === "vault") Vault.refresh(false)
    onTypingChanged: if (typing && vaultOn && Config.options.search.vault.inAll) Vault.refresh(false)
    function vaultMatches(query) {
        if (Vault.vaultState !== "unlocked") return [];
        const q = query.trim().toLowerCase();
        if (!q) return Vault.entries;
        // Name starts with it, then has it, then only its username, site or folder does (lowercased as it loads)
        return Vault.entries.filter(e => e.hay.includes(q))
            .map(e => ({ e: e, r: e.lowName.startsWith(q) ? 0 : e.lowName.includes(q) ? 1 : 2 }))
            .sort((a, b) => a.r - b.r).map(x => x.e);
    }
    function vaultEntries(query) {
        const note = (name, comment, symbol, action, run) => [{ key: "vault-" + Vault.vaultState, name: name, comment: comment,
            materialSymbol: symbol, clickActionName: action, type: Translation.tr("Password"), execute: run, actions: [] }];
        switch (Vault.vaultState) {
        case "":
            return note(Translation.tr("Opening your vault"), "", "key", "", () => {});
        case "missing":
        case "setup":
            return note(Translation.tr("Set up Bitwarden"), Translation.tr("Installs rbw and logs in to your account, in a terminal"),
                "key", Translation.tr("Set up"), () => Vault.setUp());
        case "locked":
            return note(Translation.tr("Your vault is locked"), Vault.unlocking ? Translation.tr("Waiting for your master password")
                : Translation.tr("Unlock it with your master password to search it"), "lock", Translation.tr("Unlock"), () => Vault.unlock());
        }
        return root.vaultMatches(query).map(e => ({
            key: "vault-" + e.id,
            name: e.name,
            kind: e.user,
            comment: [e.user, e.uri.replace(/^https?:\/\//, "").replace(/\/.*$/, ""), e.totp ? "2FA" : ""].filter(x => x).join(" · "),
            materialSymbol: "key",
            clickActionName: Translation.tr("Copy password"),
            type: Translation.tr("Password"),
            execute: () => Vault.copy(e.id, "password"),
            actions: [
                ...(e.user ? [{ name: Translation.tr("Copy username"), materialIcon: "person", execute: () => Vault.copy(e.id, "username") }] : []),
                ...(e.totp ? [{ name: Translation.tr("Copy code"), materialIcon: "pin", execute: () => Vault.copy(e.id, "code") }] : []),
                ...(e.uri ? [{ name: Translation.tr("Open site"), materialIcon: "open_in_new", execute: () => Qt.openUrlExternally(e.uri) }] : []),
            ]
        }));
    }
    // The clipboard: the pins, then the history. A long list of pins folds to its first ones, a row under them opening
    // it, but not while searching. A pin copied again isn't in the history too
    readonly property int pinsShown: 3
    property bool pinsOpen: false
    property string chooseNext: "" // The key of the row to choose in the next results, in place of the top one
    function clipboardEntries(query) {
        const pins = Cliphist.find(query, Cliphist.pins).map(e => root.clipboardEntry(e, true));
        const folds = query.trim() === "" && pins.length > root.pinsShown + 1; // One more row is no longer than the fold
        const hidden = folds && !root.pinsOpen ? pins.splice(root.pinsShown) : [];
        if (folds) pins.push({
            key: "pins-fold",
            pinned: true,
            stay: true,
            name: root.pinsOpen ? Translation.tr("Show fewer") : Translation.tr("%1 more pinned").arg(hidden.length),
            kind: "",
            comment: root.pinsOpen ? Translation.tr("Only the newest pins") : hidden.map(e => e.shownName || e.name).join(", ").replace(/\s+/g, " "),
            materialSymbol: root.pinsOpen ? "expand_less" : "expand_more",
            clickActionName: root.pinsOpen ? Translation.tr("Fold") : Translation.tr("Show"),
            type: Translation.tr("Clipboard"),
            execute: () => {
                root.chooseNext = root.pinsOpen ? "pins-fold" : hidden[0].key;
                root.pinsOpen = !root.pinsOpen;
            }
        });
        // cliphist cuts its lines at 100 letters: a longer one may only start the same
        const kept = new Set(Cliphist.pins.map(StringUtils.cleanCliphistEntry).filter(text => text.length < 100 && !text.startsWith("[[ binary data")));
        return pins.concat(Cliphist.find(query).filter(e => !kept.has(StringUtils.cleanCliphistEntry(e))).map(e => root.clipboardEntry(e, false)));
    }
    function clipboardEntry(entry, pinned) {
        const text = StringUtils.cleanCliphistEntry(entry);
        const image = Cliphist.entryIsImage(entry);
        const size = image ? (entry.match(/(\d+x\d+)/)?.[1] ?? "").replace("x", " × ") : "";
        const link = !image && /^https?:\/\/\S+$/.test(text.trim());
        const when = pinned ? Translation.tr("pinned %1").arg(Qt.formatDate(new Date(Number(Cliphist.pinId(entry))), "MMM d")) : Cliphist.ago(entry);
        const colour = !image && /^(#[0-9a-f]{3}|#[0-9a-f]{6}|#[0-9a-f]{8})$/i.test(text.trim()) ? text.trim() : "";
        const kind = image ? Translation.tr("Picture") : link ? Translation.tr("Link") : colour ? Translation.tr("Colour") : Translation.tr("Text");
        const copy = () => pinned ? Cliphist.copyPin(entry) : Cliphist.copy(entry);
        return {
            key: pinned ? `pin ${entry}` : entry,
            pinned: pinned,
            cliphistRawString: entry,
            file: pinned && image ? Cliphist.pinFile(entry) : "",
            name: image ? Translation.tr("Picture") : text,
            shownName: link ? text.trim().replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, "") : "",
            kind: [kind, pinned ? "" : when].filter(x => x).join(" · "),
            comment: [image && size ? size : kind, when].filter(x => x).join(" · "),
            materialSymbol: image ? "image" : link ? "link" : colour ? "palette" : "notes",
            swatch: colour,
            clickActionName: Translation.tr("Copy"),
            type: Translation.tr("Clipboard"),
            execute: copy,
            actions: [{ name: Translation.tr("Copy"), materialIcon: "content_copy", main: true, execute: copy }].concat(pinned
                ? [{ name: Translation.tr("Unpin"), materialIcon: "keep_off", stay: true, execute: () => Cliphist.unpin(entry) }]
                : [{ name: Translation.tr("Pin"), materialIcon: "keep", stay: true, execute: () => Cliphist.pin(entry) },
                    { name: Translation.tr("Delete"), materialIcon: "delete", execute: () => Cliphist.deleteEntry(entry) }])
        };
    }
    // The Shell segment: the shell's own entries, the ones matching what's typed (none: a typo away, unless `exact`)
    function shellResults(query, exact = false) {
        if (query.trim() === "") return root.shellEntries;
        const found = root.byWordStart(root.shellEntries.filter(e => e.words.some(w => StringUtils.placesIn(w, query))), query);
        return found.length > 0 || exact ? found : AppSearch.typoMatches(query, root.shellEntries, e => e.words);
    }
    // Settings' options: they open it there. With nothing else found, ones that only mention it too
    function settingEntries(query, anywhere) {
        return SettingsLookup.find(query, anywhere).map(r => {
            const page = SettingsLookup.pages[r.page];
            return {
                key: `setting ${r.where} ${r.label}`,
                name: r.label,
                kind: r.where, // The page and its section: two options can have the same name
                comment: `${Translation.tr("Settings")} › ${r.where}`,
                materialSymbol: page.icon,
                symbolRotation: page.iconRotation ?? 0,
                clickActionName: Translation.tr("Open"),
                type: Translation.tr("Setting"),
                execute: () => Quickshell.execDetached([Quickshell.shellPath("scripts/open-settings.sh"), page.name, r.label, r.section])
            };
        });
    }
    // Everything, for All: the shell's entries, apps, Settings' options, actions, passwords, then maths, a command, the web
    function allEntries() {
        if (!root.typing) return root.appEntries("");
        ////////////////// Init ///////////////////
        // Whether it starts with that prefix (an emptied one: never)
        const startsWith = prefix => prefix !== "" && root.searchingText.startsWith(prefix);
        const offer = Config.options.search.offer;
        const plainNumber = /^[\d\s.,]+$/.test(root.searchingText); // Nothing to work out
        const startsWithNumber = /^\d/.test(root.searchingText) && !plainNumber;
        const startsWithMathPrefix = startsWith(Config.options.search.prefix.math);
        const startsWithShellCommandPrefix = startsWith(Config.options.search.prefix.shellCommand);
        const startsWithWebSearchPrefix = startsWith(Config.options.search.prefix.webSearch);
        // Offered: a sum that starts with something else, "sqrt(2)" or "(3 + 4) * 2"
        const offersMath = offer.math && !plainNumber && !startsWithNumber && !startsWithMathPrefix && !startsWithShellCommandPrefix
            && !startsWithWebSearchPrefix && /\d/.test(root.searchingText);
        // qalc only when the result is shown, not on every keystroke
        const sum = startsWithNumber || startsWithMathPrefix || offersMath;
        if (sum && root.mathFor !== root.mathQuery)
            nonAppResultsTimer.restart();
        const mathResultObject = {
            key: "math",
            name: root.mathResult,
            comment: root.mathFor,
            clickActionName: Translation.tr("Copy"),
            type: Translation.tr("Math result"),
            fontType: "monospace",
            materialSymbol: 'calculate',
            execute: () => { // Never the last sum's answer
                if (root.mathFor === root.mathQuery) Quickshell.clipboardText = root.mathResult;
                else root.copyWhenDone = true;
            }
        };
        const appQuery = root.searchingText;
        let appResultObjects = root.appEntries(appQuery, true);
        const typed = appQuery.trim().toLowerCase();
        let shellObjects = root.shellResults(appQuery, true);
        const settingObjects = root.settingEntries(appQuery, appResultObjects.length + shellObjects.length === 0);
        if (appResultObjects.length + shellObjects.length + settingObjects.length === 0) { // Typos, with nothing else found
            appResultObjects = root.appEntries(appQuery);
            shellObjects = root.shellResults(appQuery);
        }
        const vault = Config.options.search.vault;
        const vaultObjects = root.vaultOn && vault.inAll && !(vault.hideWhileSharing && ScreenShare.active) && Vault.vaultState === "unlocked"
            && typed.length >= 2 ? root.vaultEntries(appQuery).slice(0, 4) : [];
        const pavucontrol = DesktopEntries.byId(root.pavucontrolId);
        const pavucontrolObjects = pavucontrol && appQuery.trim() !== "" && StringUtils.placesIn("pavucontrol", appQuery) ? [{
            key: "pavucontrol",
            name: "pavucontrol",
            comment: pavucontrol.comment,
            icon: pavucontrol.icon,
            clickActionName: Translation.tr("Launch"),
            type: Translation.tr("App"),
            execute: () => pavucontrol.execute()
        }] : [];
        const commandResultObject = {
            key: `cmd ${root.searchingText}`,
            name: StringUtils.cleanPrefix(root.searchingText, Config.options.search.prefix.shellCommand).replace("file://", ""),
            clickActionName: Translation.tr("Run"),
            type: Translation.tr("Run command"),
            fontType: "monospace",
            materialSymbol: 'terminal',
            execute: () => {
                let cleanedCommand = root.searchingText.replace("file://", "");
                cleanedCommand = StringUtils.cleanPrefix(cleanedCommand, Config.options.search.prefix.shellCommand);
                if (cleanedCommand.startsWith(Config.options.search.prefix.shellCommand)) {
                    cleanedCommand = cleanedCommand.slice(Config.options.search.prefix.shellCommand.length);
                }
                // sudo needs a terminal for the password; the command goes in as an argument so
                // quotes in it reach fish intact
                if (cleanedCommand.trim().startsWith("sudo"))
                    Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} fish -C "$1"`, "run-in-terminal", cleanedCommand]);
                else
                    Quickshell.execDetached(["bash", "-c", cleanedCommand]);
            }
        };
        const webSearchResultObject = {
            key: `website ${root.searchingText}`,
            name: StringUtils.cleanPrefix(root.searchingText, Config.options.search.prefix.webSearch),
            clickActionName: Translation.tr("Search"),
            type: Translation.tr("Search the web"),
            materialSymbol: 'travel_explore',
            execute: () => {
                let query = StringUtils.cleanPrefix(root.searchingText, Config.options.search.prefix.webSearch);
                for (let site of Config.options.search.excludedSites) {
                    query += ` -site:${site}`;
                }
                // Encoded, so "c++", "a & b" or "#tag" reach the search engine as typed. Where the link has %s, or at its end
                const link = Config.options.search.engineBaseUrl.trim() || "https://www.google.com/search?q=";
                const words = encodeURIComponent(query);
                Qt.openUrlExternally(link.includes("%s") ? link.replace("%s", words) : link + words);
            }
        }
        const launcherActionObjects = root.searchActions.map(action => {
            const actionString = `${Config.options.search.prefix.action}${action.action}`;
            if (actionString.startsWith(root.searchingText) || root.searchingText.startsWith(actionString)) {
                return {
                    key: `Action ${actionString}`,
                    name: root.searchingText.startsWith(actionString) ? root.searchingText : actionString,
                    clickActionName: Translation.tr("Run"),
                    type: Translation.tr("Action"),
                    materialSymbol: 'settings_suggest',
                    execute: () => {
                        action.execute(root.searchingText.split(" ").slice(1).join(" "));
                    }
                };
            }
            return null;
        }).filter(Boolean);
        //////// Prioritized by prefix /////////
        let result = [];
        // A number is a sum, unless an app's name starts with it ("7-Zip")
        const mathFirst = startsWithMathPrefix || (startsWithNumber && !(appResultObjects.length > 0 && root.matchRank(appResultObjects[0].name, appQuery) === 0));
        if (mathFirst) {
            if (root.mathResult !== "") result.push(mathResultObject);
        } else if (startsWithShellCommandPrefix) {
            result.push(commandResultObject);
        } else if (startsWithWebSearchPrefix) {
            result.push(webSearchResultObject);
        }
        //////////////// Apps //////////////////
        // Best match: the shell's top entry when it matches as well as the top app or better ("settings": Ninomae
        // Settings before GNOME's), else the top app
        const shellFirst = shellObjects.length > 0 && (appResultObjects.length === 0
            || root.matchRank(shellObjects[0].name, appQuery) <= root.matchRank(appResultObjects[0].name, appQuery));
        if (shellFirst || appResultObjects.length === 0) result = result.concat(shellObjects, pavucontrolObjects, appResultObjects);
        else result = result.concat([appResultObjects[0]], shellObjects, pavucontrolObjects, appResultObjects.slice(1));
        ////// Settings' own options ///////////
        result = result.concat(settingObjects);
        ////////// Launcher actions ////////////
        result = result.concat(launcherActionObjects);
        /////// Passwords (the best few) ///////
        result = result.concat(vaultObjects);
        /// Math result, command, web search ///
        if (offer.command && !startsWithShellCommandPrefix) result.push(commandResultObject);
        if ((offersMath || (startsWithNumber && !mathFirst)) && root.mathResult !== "") result.push(mathResultObject);
        // The web too when there's nothing else to show
        if (!startsWithWebSearchPrefix && (offer.web || (result.length === 0 && !sum && !startsWith(Config.options.search.prefix.action))))
            result.push(webSearchResultObject);
        return result;
    }
    readonly property var results: {
        switch (root.effectiveMode) {
        case "apps": {
            const apps = root.appEntries(root.modeQuery);
            return root.typing ? apps : apps.slice().sort((a, b) => a.name.localeCompare(b.name)); // A–Z with none
        }
        case "shell": return root.shellResults(root.modeQuery);
        case "clipboard": return root.clipboardEntries(root.modeQuery);
        case "vault": return root.vaultEntries(root.modeQuery);
        case "all": return root.allEntries();
        default: return [];
        }
    }
    onResultsChanged: model.take()
    // The sections: All's most used, or its best match and then each kind as it starts
    function sectionOf(e) {
        switch (e?.type) {
        case Translation.tr("App"): return Translation.tr("Apps");
        case Translation.tr("Shell"): return Translation.tr("Shell");
        case Translation.tr("Setting"): return Translation.tr("Settings");
        case Translation.tr("Action"): return Translation.tr("Actions");
        case Translation.tr("Password"): return Translation.tr("Passwords");
        case Translation.tr("Math result"): return Translation.tr("Maths");
        case Translation.tr("Run command"): return Translation.tr("Command");
        case Translation.tr("Search the web"): return Translation.tr("Web");
        default: return "";
        }
    }
    function headsFor(r) {
        if (root.effectiveMode === "apps") return r.map((e, i) => i === 0 ? (root.typing ? "" : Translation.tr("All apps")) : "");
        if (root.effectiveMode === "clipboard" && r[0]?.pinned) // Nothing pinned: no names, just the history
            return r.map((e, i) => i === 0 ? Translation.tr("Pinned") : !e.pinned && r[i - 1].pinned ? Translation.tr("Recent") : "");
        if (root.effectiveMode !== "all") return r.map(() => "");
        if (!root.typing) return r.map((e, i) => i === 0 ? (Config.options.search.mostUsedFirst && Object.keys(AppSearch.usage).length > 0 ? Translation.tr("Most used") : Translation.tr("All apps")) : "");
        const sections = r.map(root.sectionOf);
        const nothing = r.length === 1 && r[0].type === Translation.tr("Search the web")
            && !(Config.options.search.prefix.webSearch && root.searchingText.startsWith(Config.options.search.prefix.webSearch));
        return sections.map((section, i) => i === 0 ? (nothing ? Translation.tr("Nothing found here") : Translation.tr("Best match"))
            : i === 1 || section !== sections[i - 1] ? section : "");
    }
    // Each result's place in its section, by its key: a row that only moves up or down needn't look again. Worked out
    // before the list takes the results, so its new rows are right the first time
    property var places: new Map()
    function findPlaces() {
        const heads = root.headsFor(root.results), map = new Map();
        root.results.forEach((e, i) => map.set(e.key, { head: heads[i],
            headHeight: heads[i] === "" ? 0 : i === 0 ? root.firstHeadHeight : root.headHeight }));
        root.places = map;
    }
    // While typing, how many each segment has (the web search isn't something found)
    readonly property var counts: root.typing ? {
        all: root.effectiveMode === "all" ? root.results.filter(e => e.type !== Translation.tr("Search the web")).length : -1,
        apps: root.effectiveMode === "all" ? root.results.filter(e => e.type === Translation.tr("App")).length
            : root.effectiveMode === "apps" ? root.results.length : root.appEntries(root.modeQuery).length,
        shell: root.effectiveMode === "all" ? root.results.filter(e => e.type === Translation.tr("Shell")).length
            : root.effectiveMode === "shell" ? root.results.length : root.shellResults(root.modeQuery).length,
        vault: !root.vaultOn || Vault.vaultState !== "unlocked" ? -1 : root.effectiveMode === "vault" ? root.results.length
            : root.vaultMatches(root.modeQuery).length,
    } : ({})

    // ════════════════════════════════════════════════════════════════════
    // Drawer that slides out of the bar (inspired by caelestia-dots/shell):
    // same colour and border as the bar, joined to it by concave corners.
    // ════════════════════════════════════════════════════════════════════
    // Games have their own launcher (Super+Shift+O): hide Steam/Lutris game shortcuts here.
    // The Steam and Lutris apps themselves still show.
    function isGameShortcut(entry) {
        const cmd = (entry?.execString ?? entry?.command?.join(" ") ?? "");
        return cmd.includes("steam://rungameid/") || cmd.includes("lutris:rungame");
    }
    readonly property real panelWidth: 540 // One column: the chosen result grows in place
    readonly property real panelPadding: 14
    readonly property real cornerRadius: Appearance.rounding.windowRounding // matches the bar's rounding
    readonly property real sideMargin: 40 // Room for the gooey bulge beside the drawer
    readonly property bool useBlobs: blobBg.status === Loader.Ready
    // No bar on this screen (a fullscreen game): a free-standing card instead of a drawer joined to nothing
    readonly property bool barAttached: GlobalStates.barShownOn(root.QsWindow.window?.screen ?? null)
    readonly property real bottomRadius: 28
    readonly property int maxShown: 7 // Plain rows under the chosen one before the list scrolls
    readonly property real itemHeight: 42 // A plain row (SearchItem)
    readonly property real headHeight: 30 // A section's name over one
    readonly property real firstHeadHeight: 24 // The top one has the gap under the search card too
    readonly property real fullHeight: content.implicitHeight
    // 0 = fully out, 1 = tucked behind the bar. Overview.qml keeps the window
    // mapped while this animates so the drawer can slide back in on close.
    property bool windowReady: true // Set by Overview.qml once the window has rendered
    property real offsetScale: (GlobalStates.overviewOpen && windowReady) ? 0 : 1
    Behavior on offsetScale {
        NumberAnimation {
            // Open: gentle start so it visibly eases out of the bar (the expressive curve put the drawer
            // ~60px out on its first frame), then a slight overshoot. Close: decelerate into the bar.
            duration: GlobalStates.overviewOpen ? Appearance.animationCurves.drawerOpenDuration : Appearance.animationCurves.drawerCloseDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: GlobalStates.overviewOpen ? Appearance.animationCurves.drawerOpen : Appearance.animationCurves.drawerClose
        }
    }
    // Opening: the shell buttons and results cascade in, top to bottom, as the drawer slides out
    property real openReveal: 1
    function entrance(index) {
        return Math.max(0, Math.min(1, root.openReveal * 1.8 - Math.min(index, 10) * 0.09));
    }
    NumberAnimation {
        id: openRevealAnim
        target: root
        property: "openReveal"
        from: 0
        to: 1
        duration: Appearance.animationCurves.drawerOpenDuration // Lands with the drawer
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
    }
    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() {
            if (GlobalStates.overviewOpen) openRevealAnim.restart(); // Closing leaves it at 1: it slides back whole
            listHover.armed = false; // Hover waits for the pointer to move again
        }
    }
    // When hidden, tuck the drawer this far past the bar edge so the blob merge leaves no bump
    readonly property real hiddenExtra: 60
    readonly property real drawerTop: -(fullHeight + hiddenExtra) * offsetScale
    // The open curve overshoots (offsetScale < 0): stretch the drawer instead of pulling it off the bar
    readonly property real drawerY: Math.min(0, drawerTop)
    readonly property real drawerHeight: fullHeight + Math.max(0, drawerTop)
    readonly property real visibleHeight: Math.max(0, drawerY + drawerHeight)

    implicitWidth: panelWidth + sideMargin * 2
    implicitHeight: fullHeight

    // Tells the bar where the drawer joins it (GlobalStates.drawerJoinSources), gooey joins and all, so its bottom
    // rim stops there. The window spans the screen with this centred in it
    readonly property var barJoin: {
        const win = root.QsWindow.window;
        if (!win || !barAttached || visibleHeight <= 0 || GlobalStates.barAtBottom) return null;
        const left = (win.width - width) / 2 + sideMargin;
        return { screen: win.screen?.name ?? "", left: left - 20, right: left + panelWidth + 20 };
    }
    Component.onCompleted: GlobalStates.addDrawerJoin(root)
    Component.onDestruction: GlobalStates.removeDrawerJoin(root)

    Item { // Clips everything above the bar's bottom edge, so the drawer emerges from under it
        id: clipper
        anchors.fill: parent
        clip: true
        transform: BarSideFlip { size: clipper.height } // Bar along the bottom: rises from it

        // Preferred: caelestia's blob renderer, so the drawer oozes out of the bar
        Loader {
            id: blobBg
            anchors.fill: parent
            visible: root.barAttached // Hidden, not unloaded, while it's a card
            source: "BlobDrawerBackground.qml"
            onLoaded: {
                // The clipper starts on the bar's 1px bottom border row. End the stand-in just
                // above it so only the drawer covers that row (hiding the seam), not the whole width
                item.barBottom = 0;
                item.barHeight = Appearance.sizes.baseBarHeight;
                item.barRadius = Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0;
                item.drawerX = Qt.binding(() => root.sideMargin);
                item.drawerY = Qt.binding(() => root.drawerY);
                item.drawerWidth = Qt.binding(() => root.panelWidth);
                item.drawerHeight = Qt.binding(() => root.drawerHeight);
                // While only a sliver is out, shrink the corners so it reads as a strip leaving
                // the bar rather than a shallow bump (rounded corners meeting the joins)
                item.drawerRadius = Qt.binding(() => Math.min(root.bottomRadius, root.visibleHeight / 2));
                item.fillOpacity = Qt.binding(() => Appearance.colors.glassOn ? 0.8 : 0.92); // Glass: the bar's 80 %, over Hyprland's blur
            }
        }

        Rectangle { // No bar to join: a card where the drawer is
            visible: !root.barAttached && root.visibleHeight > 0
            x: root.sideMargin
            y: root.drawerY
            width: root.panelWidth
            height: root.drawerHeight
            radius: Math.min(root.bottomRadius, root.drawerHeight / 2)
            color: Appearance.colors.colLayer0
            opacity: Appearance.colors.glassOn ? 0.8 : 0.92
        }
        Item { // Fallback background (no plugin): corners + panel as one translucent surface
            visible: !root.useBlobs && root.barAttached
            anchors.fill: parent
            opacity: Appearance.colors.glassOn ? 0.8 : 0.92
            layer.enabled: visible // Group opacity, so the corners and panel don't double up where they meet

            ConcaveCorner {
                anchors { top: parent.top; right: drawer.left }
                size: Math.min(root.cornerRadius, root.visibleHeight)
            }
            ConcaveCorner {
                anchors { top: parent.top; left: drawer.right }
                size: Math.min(root.cornerRadius, root.visibleHeight)
                transform: Scale { xScale: -1; origin.x: root.cornerRadius / 2 }
            }
            Shape {
                id: drawer
                x: root.sideMargin
                y: root.drawerY
                width: root.panelWidth
                height: root.drawerHeight
                preferredRendererType: Shape.CurveRenderer
                readonly property real r: Math.min(root.bottomRadius, height / 2)
                // The side border begins where the concave corner's arc ends
                readonly property real borderStart: height - root.visibleHeight + Math.min(root.cornerRadius, root.visibleHeight)
                ShapePath { // Fill
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillColor: Appearance.colors.colLayer0
                    startX: 0; startY: 0
                    PathLine { x: 0; y: drawer.height - drawer.r }
                    PathArc { x: drawer.r; y: drawer.height; radiusX: drawer.r; radiusY: drawer.r; direction: PathArc.Counterclockwise }
                    PathLine { x: drawer.width - drawer.r; y: drawer.height }
                    PathArc { x: drawer.width; y: drawer.height - drawer.r; radiusX: drawer.r; radiusY: drawer.r; direction: PathArc.Counterclockwise }
                    PathLine { x: drawer.width; y: 0 }
                }
                ShapePath { // Border on the sides and bottom only, continuing the bar's outline
                    strokeWidth: 1
                    strokeColor: Appearance.colors.colLayer0Border
                    fillColor: "transparent"
                    startX: 0; startY: drawer.borderStart
                    PathLine { x: 0; y: drawer.height - drawer.r }
                    PathArc { x: drawer.r; y: drawer.height; radiusX: drawer.r; radiusY: drawer.r; direction: PathArc.Counterclockwise }
                    PathLine { x: drawer.width - drawer.r; y: drawer.height }
                    PathArc { x: drawer.width; y: drawer.height - drawer.r; radiusX: drawer.r; radiusY: drawer.r; direction: PathArc.Counterclockwise }
                    PathLine { x: drawer.width; y: drawer.borderStart }
                }
            }
        }

        Item { // Content slides with the drawer
            id: content
            x: root.sideMargin
            y: root.drawerY
            width: root.panelWidth
            implicitHeight: columnLayout.implicitHeight + root.panelPadding * 2
            opacity: 1 - root.offsetScale // Fade in step with the drawer so it never slides in empty
            transform: [
                BarSideFlip { size: content.height }, // Upright in a flipped stage
                Matrix4x4 { // Wobble with the blob, as caelestia does for its panels
                    matrix: root.useBlobs && root.barAttached ? blobBg.item.deformMatrix : Qt.matrix4x4()
                }
            ]

            ColumnLayout {
                id: columnLayout
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: root.panelPadding
                }
                spacing: 10

                Rectangle { // The search field and the segments, one card
                    Layout.fillWidth: true
                    implicitHeight: 82
                    radius: 22
                    color: Appearance.ink(0.07)

                    SearchBar {
                        id: searchBar
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        widget: root
                        Synchronizer on searchingText {
                            property alias source: root.searchingText
                        }
                    }

                    Item { // The segments: the chosen one on a tinted pill, counts while typing
                        anchors { left: parent.left; right: parent.right; top: searchBar.bottom; leftMargin: 8; rightMargin: 8 }
                        implicitHeight: 28
                        Row {
                            id: segmentRow
                            anchors.fill: parent
                            // Each as wide as its icon, name and count need, and an equal share of the rest. The count's place
                            // is kept while there's none, so typing doesn't move them
                            property real needed: 0
                            function measure() { needed = Array.from(children).reduce((all, s) => all + (s.need ?? 0), 0); }
                            Repeater {
                                model: root.modes
                                onItemRemoved: Qt.callLater(segmentRow.measure)
                                delegate: RippleButton {
                                    id: segment
                                    required property var modelData
                                    required property int index
                                    readonly property bool chosen: root.effectiveMode === modelData.key
                                    readonly property int count: root.counts[modelData.key] ?? -1
                                    readonly property real enter: root.entrance(index * 0.6)
                                    opacity: enter
                                    transform: Translate { y: (1 - segment.enter) * 10 }
                                    readonly property bool counted: modelData.key !== "clipboard" && modelData.key !== "emoji"
                                    readonly property real need: Math.ceil(nameSize.advanceWidth) + 22 + (counted ? 16 : 0)
                                    onNeedChanged: Qt.callLater(segmentRow.measure)
                                    Component.onCompleted: Qt.callLater(segmentRow.measure)
                                    TextMetrics { // As when it's chosen, its widest
                                        id: nameSize
                                        text: segment.modelData.name
                                        font { family: segmentName.font.family; pixelSize: segmentName.font.pixelSize; weight: Font.DemiBold }
                                    }
                                    width: need + (segmentRow.width - segmentRow.needed) / root.modes.length
                                    readonly property color ink: chosen ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                                    implicitHeight: 28
                                    buttonRadius: 14
                                    colBackground: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : "transparent"
                                    colBackgroundHover: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) : Appearance.ink(0.07)
                                    colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                                    onClicked: root.setMode(modelData.key)
                                    StyledToolTip { text: Translation.tr("Ctrl+Tab: the next one") }
                                    contentItem: Item {
                                        RowLayout {
                                            anchors.centerIn: parent
                                            spacing: 6
                                            MaterialSymbol {
                                                text: segment.modelData.symbol
                                                iconSize: 16
                                                fill: segment.chosen ? 1 : 0
                                                color: segment.ink
                                            }
                                            StyledText {
                                                id: segmentName
                                                text: segment.modelData.name
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                font.weight: segment.chosen ? Font.DemiBold : Font.Medium
                                                color: segment.ink
                                            }
                                            StyledText { // How many, while typing
                                                visible: segment.count > 0
                                                text: segment.count
                                                font.pixelSize: Appearance.font.pixelSize.smallest
                                                font.weight: Font.Bold
                                                color: segment.ink
                                                opacity: 0.75
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Loader { // The Emoji segment: a grid (built while it's shown)
                    active: root.effectiveMode === "emoji"
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: EmojiGrid {
                        query: root.modeQuery
                        onCloseRequested: GlobalStates.overviewOpen = false
                    }
                    onLoaded: emojiGrid.target = item
                }

                Item { // The results, each a card of its own
                    visible: root.listMode && appResults.count > 0
                    Layout.fillWidth: true
                    implicitHeight: appResults.implicitHeight
                    ListView { // Results (all apps, most used first, when the query is empty)
                        id: appResults
                        property bool changing: false
                        cacheBuffer: 0 // Only the rows in view: typing swaps them all, and one more is quick to make
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        // The chosen result's row and up to maxShown rows under it, ending on a whole row (fitHeight)
                        readonly property real maxHeight: root.firstHeadHeight + 60 + (root.itemHeight + spacing) * root.maxShown
                        property real fitHeight: maxHeight
                        property real restFitHeight: 0 // The empty search's fitted height, which reopening starts at
                        property bool snapHeight: false // Reopening: no resize animation until the rows have been fitted
                        property bool allFit: false // No scrolling: it follows its rows, as when the chosen one's actions open
                        implicitHeight: Math.min(contentHeight, allFit ? maxHeight : fitHeight)
                        function fit() { // The rows from the top that fit whole (the chosen one grown)
                            let h = 0, i = 0;
                            for (; i < count; i++) {
                                // One that isn't made yet is a plain row
                                const row = itemAtIndex(i)?.settledHeight
                                    ?? root.itemHeight + (root.places.get(root.results[i]?.key)?.headHeight ?? 0);
                                const more = row + (i > 0 ? spacing : 0);
                                if (h + more > maxHeight) break;
                                h += more;
                            }
                            allFit = i === count;
                            fitHeight = h > 0 ? h : maxHeight;
                            if (!root.typing && root.mode === "all") restFitHeight = fitHeight;
                            snapHeight = false;
                        }
                        Timer { // Once the chosen row has grown
                            id: fitTimer
                            interval: Appearance.durations.normal + 20
                            onTriggered: appResults.fit()
                        }
                        Behavior on implicitHeight { // The drawer resizes smoothly as results come and go
                            enabled: GlobalStates.overviewOpen && root.windowReady && !appResults.snapHeight
                            NumberAnimation { duration: Appearance.durations.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel }
                        }
                        clip: true
                        spacing: 5
                        // No add/move transitions: they work out where each row goes when they start, and the chosen card
                        // growing at the same moment left rows stranded on top of each other while typing fast
                        highlightFollowsCurrentItem: false
                        onCurrentIndexChanged: positionTimer.restart()
                        // Hovering chooses a result, as soon as the pointer itself moves: the chosen card grows, so rows
                        // slide under a still pointer, and those slides mustn't choose anything
                        HoverHandler {
                            id: listHover
                            property point lastScenePos: Qt.point(-1, -1)
                            property bool armed: false // The first event after opening only notes where the pointer is
                            onPointChanged: {
                                const p = point.scenePosition;
                                if (!hovered || (p.x === lastScenePos.x && p.y === lastScenePos.y)) return;
                                lastScenePos = p;
                                if (!armed) { armed = true; return; }
                                // indexAt wants the list's content coordinates: mapped from the pointer's place on screen
                                // (adding contentY to a position isn't enough: rows of different heights move the content's origin)
                                const c = appResults.contentItem.mapFromItem(null, p.x, p.y);
                                const i = appResults.indexAt(c.x, c.y);
                                if (i >= 0) appResults.currentIndex = i;
                            }
                        }
                        function showChosen() { // Glides to it rather than jumping
                            const from = contentY;
                            positionViewAtIndex(currentIndex, ListView.Contain);
                            const to = contentY;
                            if (from === to) return;
                            contentY = from;
                            scrollAnim.to = to;
                            scrollAnim.restart();
                        }
                        Timer { // The chosen card's nearly its full height by now
                            id: positionTimer
                            interval: 90
                            onTriggered: {
                                appResults.showChosen();
                                positionEndTimer.restart();
                            }
                        }
                        Timer { // And the last few pixels once it has grown, so it fits whole
                            id: positionEndTimer
                            interval: Appearance.durations.normal - 90 + 20
                            onTriggered: appResults.showChosen()
                        }
                        NumberAnimation {
                            id: scrollAnim
                            target: appResults
                            property: "contentY"
                            duration: Appearance.durations.normal
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
                        }
                        model: ScriptModel {
                            id: model
                            objectProp: "key"
                            // New results: the top one is chosen. The list would otherwise follow the chosen row as rows are
                            // inserted above it, leaving the card on an old result halfway down
                            function take() {
                                root.findPlaces();
                                appResults.changing = true; // Rows chosen in passing don't build their card
                                values = root.results;
                                const next = root.chooseNext === "" ? -1 : root.results.findIndex(e => e.key === root.chooseNext);
                                root.chooseNext = "";
                                appResults.currentIndex = Math.max(0, next);
                                appResults.changing = false;
                                scrollAnim.stop();
                                appResults.positionViewAtBeginning();
                                appResults.fit(); // To its new height at once
                                fitTimer.restart(); // And should the chosen row have changed since
                            }
                            Component.onCompleted: take()
                        }
                        delegate: SearchItem {
                            required property var modelData
                            required property int index
                            anchors.left: parent?.left
                            anchors.right: parent?.right
                            entry: modelData
                            grown: ListView.isCurrentItem
                            listChanging: appResults.changing
                            readonly property var place: root.places.get(modelData?.key)
                            sectionHead: place?.head ?? ""
                            headHeight: place?.headHeight ?? 0
                            enter: root.entrance(index)
                            onBackRequested: root.focusSearchInput()
                            onShowAllActionsChanged: if (grown) { // Taller: all of it in view
                                fitTimer.restart();
                                positionTimer.restart();
                            }
                            query: root.matchQuery
                        }
                    }
                }

                Rectangle { // Nothing found
                    // Not while a sum's first answer is on its way
                    visible: root.listMode ? appResults.count === 0 && !nonAppResultsTimer.running && !mathProcess.running : (emojiGrid.target?.count ?? 1) === 0
                    Layout.fillWidth: true
                    implicitHeight: 60
                    radius: 22
                    color: Appearance.ink(0.045)
                    Rectangle {
                        id: noneDisc
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 42; height: 42; radius: 21
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86)
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "search_off"
                            iconSize: 20
                            color: Appearance.colors.colPrimary
                        }
                    }
                    StyledText {
                        anchors { left: noneDisc.right; leftMargin: 12; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        text: root.typing ? Translation.tr("Nothing matches \"%1\"").arg(root.modeQuery.trim()) : Translation.tr("Nothing here yet")
                        color: Appearance.colors.colOnLayer3
                        font.pixelSize: Appearance.font.pixelSize.small
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    // Quarter-circle cut-out that blends the drawer into the bar's bottom edge
    component ConcaveCorner: Shape {
        id: corner
        property real size: 18
        width: root.cornerRadius
        height: root.cornerRadius
        preferredRendererType: Shape.CurveRenderer
        // Anchored to the drawer's top corner; grows with the visible drawer height
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: Appearance.colors.colLayer0
            startX: corner.width - corner.size; startY: 0
            PathLine { x: corner.width; y: 0 }
            PathLine { x: corner.width; y: corner.size }
            PathArc {
                x: corner.width - corner.size; y: 0
                radiusX: corner.size; radiusY: corner.size
                direction: PathArc.Counterclockwise
            }
        }
        ShapePath {
            strokeWidth: 1
            strokeColor: Appearance.colors.colLayer0Border
            fillColor: "transparent"
            startX: corner.width; startY: corner.size
            PathArc {
                x: corner.width - corner.size; y: 0
                radiusX: corner.size; radiusY: corner.size
                direction: PathArc.Counterclockwise
            }
        }
    }
}
