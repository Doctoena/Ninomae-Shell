pragma Singleton
import Quickshell

/**
 * Settings' options for app search. Its index is read the first time something is typed.
 */
Singleton {
    id: root
    readonly property var pages: settingsPages.list
    SettingsPages { id: settingsPages }
    SettingsSearch {
        id: index
        pages: settingsPages.list
        keybinds: false
    }
    // The best few options for what's typed. A word in the name has to start with it, unless `anywhere`
    function find(query, anywhere) {
        if (query.trim().length < 3) return [];
        return index.results(query).filter(r => anywhere || r.s < 2).slice(0, 3);
    }
}
