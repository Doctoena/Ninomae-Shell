pragma Singleton
import qs.modules.common
import qs.modules.common.functions
import Quickshell
import Quickshell.Io
/**
 * - Eases fuzzy searching for applications by name
 * - Guesses icon name for window class name
 */
Singleton {
    id: root
    property var substitutions: ({
        "code-url-handler": "visual-studio-code",
        "Code": "visual-studio-code",
        "gnome-tweaks": "org.gnome.tweaks",
        "pavucontrol-qt": "pavucontrol",
        "wps": "wps-office2019-kprometheus",
        "wpsoffice": "wps-office2019-kprometheus",
        "footclient": "foot",
    })
    property var regexSubstitutions: [
        {
            "regex": /^steam_app_(\d+)$/,
            "replace": "steam_icon_$1"
        },
        {
            "regex": /Minecraft.*/,
            "replace": "minecraft"
        },
        {
            "regex": /.*polkit.*/,
            "replace": "system-lock-screen"
        },
        {
            "regex": /gcr.prompter/,
            "replace": "system-lock-screen"
        }
    ]
    // Launches from the search (desktop entry id → { count, last }), so it opens with the usual apps first
    JsonStore {
        id: _usageStore
        filePath: `${FileUtils.trimFileProtocol(Directories.state)}/user/app_usage.json`
    }
    readonly property var usage: _usageStore.value
    function recordLaunch(entry) {
        if (!entry?.id) return;
        const u = Object.assign({}, _usageStore.value);
        const prev = u[entry.id] ?? { count: 0, last: 0 };
        u[entry.id] = { count: prev.count + 1, last: Date.now() };
        _usageStore.commit(u);
    }
    // How much it's used: its launches, worth half as much for every two weeks since the last one, so
    // something used a lot once doesn't stay on top for good. 0 for never launched from here
    function usageScore(entry) {
        const u = root.usage[entry?.id ?? ""];
        if (!u) return 0;
        return u.count * Math.pow(0.5, (Date.now() - u.last) / (14 * 86400000));
    }
    readonly property string usageState: JSON.stringify({ apps: Object.keys(root.usage).length })
    onUsageStateChanged: usageIpc.changed(usageState)
    IpcHandler { // Settings → Search: how many it remembers, and forgetting them
        id: usageIpc
        target: "appUsage"
        signal changed(state: string)
        function state(): string { return root.usageState; }
        function forget(): void { _usageStore.commit({}); }
    }
    readonly property list<DesktopEntry> list: Array.from(DesktopEntries.applications.values)
        .sort((a, b) => a.name.localeCompare(b.name))
    readonly property var preppedNames: list.map(a => ({
        name: Fuzzy.prepare(`${a.name} `),
        entry: a
    }))
    readonly property var preppedIcons: list.map(a => ({
        name: Fuzzy.prepare(`${a.icon} `),
        entry: a
    }))
    function fuzzyQuery(search: string): var { // Idk why list<DesktopEntry> doesn't work
        return Fuzzy.go(search, preppedNames, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }
    // What an app is, in a word or two: from its categories where they say it plainly, else its own words for it
    readonly property var kinds: [
        [["WebBrowser"], Translation.tr("Web browser")], [["InstantMessaging"], Translation.tr("Messaging")], [["Email"], Translation.tr("Email")],
        [["TerminalEmulator"], Translation.tr("Terminal")], [["FileManager"], Translation.tr("File manager")], [["IDE"], Translation.tr("Code editor")],
        [["TextEditor"], Translation.tr("Text editor")], [["Game", "PackageManager"], Translation.tr("Game library")],
        [["Game", "FileTransfer"], Translation.tr("Game library")], [["CardGame"], Translation.tr("Card game")], [["Game"], Translation.tr("Game")],
        [["Calendar"], Translation.tr("Calendar")], [["AudioVideoEditing"], Translation.tr("Video editor")],
        [["Video", "Player"], Translation.tr("Video player")], [["Audio", "Player"], Translation.tr("Music player")]
    ]
    readonly property var broadKinds: [
        [["Settings"], Translation.tr("Settings")], [["Graphics"], Translation.tr("Graphics")], [["Development"], Translation.tr("Development")],
        [["Office"], Translation.tr("Office")], [["Video"], Translation.tr("Video")], [["AudioVideo"], Translation.tr("Media")],
        [["Network"], Translation.tr("Internet")], [["System"], Translation.tr("System")], [["Utility"], Translation.tr("Utility")]
    ]
    function kindIn(list, categories) {
        return list.find(([all]) => all.every(c => categories.includes(c)))?.[1] ?? "";
    }
    function kind(entry): string {
        const categories = Array.from(entry?.categories ?? []);
        const plain = root.kindIn(root.kinds, categories);
        if (plain !== "") return plain;
        const own = String(entry?.genericName ?? "").trim();
        if (own !== "" && own.length <= 26 && !/[,\/]/.test(own) && !own.toLowerCase().includes(entry.name.toLowerCase()))
            return own.split(" ").map((w, i) => i > 0 && /^[A-Z][a-z]+$/.test(w) ? w.toLowerCase() : w).join(" "); // "Password Manager"
        return root.kindIn(root.broadKinds, categories);
    }
    // Apps by what they're for ("discord": Vesktop, "editor": Visual Studio Code): each word typed starts one in what it
    // is, its keywords or its description. Best first, the ones used more before the others
    readonly property var preppedAbout: list.map(a => ({
        entry: a,
        words: [`${root.kind(a)} ${a.genericName}`, Array.from(a.keywords ?? []).join(" "), a.comment]
            .map(t => " " + String(t ?? "").toLowerCase().replace(/[\s\-_.,;:\/()]+/g, " "))
    }))
    function aboutMatches(search: string): var {
        const typed = search.trim().toLowerCase().split(/\s+/);
        if (typed.join("").length < 3) return [];
        const found = [];
        for (const a of root.preppedAbout) {
            let worst = 0;
            for (const word of typed) {
                const at = a.words.findIndex(t => t.includes(" " + word));
                worst = at < 0 ? 9 : Math.max(worst, at);
            }
            if (worst < 9) found.push({ entry: a.entry, rank: worst, used: root.usageScore(a.entry) });
        }
        return found.sort((a, b) => a.rank - b.rank || b.used - a.used).map(f => f.entry);
    }
    // For a search that found nothing: what has a word that starts as typed but for a typo ("setam": Steam), two from 8
    // letters on, in the names `namesOf` gives for it. Closest first. Under 4 letters nearly everything's a typo away, and
    // sums aren't names
    function typoMatches(search: string, list: var, namesOf: var): var {
        const q = search.trim().toLowerCase();
        if (q.length < 4 || /[!-@\[-`{-~]/.test(q)) return [];
        const allowed = q.length < 8 ? 1 : 2;
        const found = [];
        for (const entry of list) {
            let best = allowed + 1;
            for (const name of namesOf(entry)) {
                const words = name.toLowerCase().split(/[\s\-_.]+/);
                for (let i = 0; i < words.length; ++i) { // From each word on, so "visaul studio" is one too
                    const from = words.slice(i).join(" ").slice(0, q.length + allowed);
                    if (from.length >= q.length - allowed) best = Math.min(best, StringUtils.typos(q, from, true));
                }
            }
            if (best <= allowed) found.push({ entry: entry, typos: best });
        }
        return found.sort((a, b) => a.typos - b.typos).map(f => f.entry);
    }
    function iconExists(iconName) {
        if (!iconName || iconName.length == 0) return false;
        return (Quickshell.iconPath(iconName, true).length > 0)
            && !iconName.includes("image-missing");
    }
    // An app's proper name, its launcher entry's ("Vesktop", "Zen Browser"), from the names it gives itself
    // (PipeWire's "vesktop", MPRIS's "zen", a Flatpak id): the first that matches an entry, else the first given
    function appName(names) {
        const entry = appEntry(names);
        if (entry?.name) return entry.name;
        const first = String((names ?? []).find(n => n) ?? "");
        return first.charAt(0).toUpperCase() + first.slice(1);
    }
    // The launcher entry behind those names, null when none: the first name that matches one, by Quickshell's
    // lookup or as the end of an entry's id (the program youtube-music is com.github.th-ch.youtube-music)
    function appEntry(names) {
        // Read first, so names are worked out again once the apps are in: just after a reload an app's packaged entry
        // is there before your own one that replaces it, and the lookup alone doesn't tell of changes
        const apps = DesktopEntries.applications.values;
        for (const n of (names ?? []).filter(n => n)) {
            const tail = "." + String(n).toLowerCase();
            const entry = DesktopEntries.heuristicLookup(n)
                ?? apps.find(e => e.id.toLowerCase().endsWith(tail));
            if (entry) return entry;
        }
        return null;
    }
    function playerName(player) { // A media player's ("Mozilla zen" → "Zen Browser")
        return player ? appName([player.desktopEntry, player.identity]) : "";
    }
    // A PipeWire stream's name, its app's: the Flatpak id first (Zen calls itself just "Zen"), then the program
    // (Electron apps' streams are all named "Chromium": YouTube Music's program is youtube-music)
    function streamAppName(node) {
        return appName(streamNames(node));
    }
    function streamNames(node) {
        const p = node?.properties ?? {};
        return [p["pipewire.access.portal.app_id"], p["application.process.binary"], p["application.name"],
            node?.description, node?.name];
    }
    function getReverseDomainNameAppName(str) {
        return str.split('.').slice(-1)[0]
    }
    function getKebabNormalizedAppName(str) {
        return str.toLowerCase().replace(/\s+/g, "-");
    }
    // guessIcon is called for every window icon in the bar and dock, and a miss does icon-theme lookups
    // and two fuzzy scans, so answers are kept until the installed apps change
    property var _iconCache: ({})
    onListChanged: _iconCache = {}
    function guessIcon(str) {
        if (!str || str.length == 0) return "image-missing";
        if (str in root._iconCache) return root._iconCache[str];
        const icon = root.guessIconUncached(str);
        root._iconCache[str] = icon;
        return icon;
    }
    function guessIconUncached(str) {
        // Quickshell's desktop entry lookup
        const entry = DesktopEntries.heuristicLookup(str);
        if (entry) return entry.icon;
        // Normal substitutions
        if (substitutions[str]) return substitutions[str];
        if (substitutions[str.toLowerCase()]) return substitutions[str.toLowerCase()];
        // Regex substitutions
        for (let i = 0; i < regexSubstitutions.length; i++) {
            const substitution = regexSubstitutions[i];
            const replacedName = str.replace(
                substitution.regex,
                substitution.replace,
            );
            if (replacedName != str) return replacedName;
        }
        // Icon exists -> return as is
        if (iconExists(str)) return str;
        // Simple guesses
        const lowercased = str.toLowerCase();
        if (iconExists(lowercased)) return lowercased;
        const reverseDomainNameAppName = getReverseDomainNameAppName(str);
        if (iconExists(reverseDomainNameAppName)) return reverseDomainNameAppName;
        const lowercasedDomainNameAppName = reverseDomainNameAppName.toLowerCase();
        if (iconExists(lowercasedDomainNameAppName)) return lowercasedDomainNameAppName;
        const kebabNormalizedGuess = getKebabNormalizedAppName(str);
        if (iconExists(kebabNormalizedGuess)) return kebabNormalizedGuess;
        // Search in desktop entries
        const iconSearchResults = Fuzzy.go(str, preppedIcons, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
        if (iconSearchResults.length > 0) {
            const guess = iconSearchResults[0].icon
            if (iconExists(guess)) return guess;
        }
        const nameSearchResults = root.fuzzyQuery(str);
        if (nameSearchResults.length > 0) {
            const guess = nameSearchResults[0].icon
            if (iconExists(guess)) return guess;
        }
        // Give up
        return str;
    }
}
