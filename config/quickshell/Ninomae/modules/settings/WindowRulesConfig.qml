pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
// Settings → Windows: how windows tile and look (WindowLayoutSection), then the window rules: every rule Hyprland
// applies to windows, shipped ones included (services/WindowRules.qml saves them and hands them to Hyprland). A rule
// matches apps (or titles, or other window states) and sets how their windows open and look. Fields Settings has no
// control for are kept as they are.
ContentPage {
    id: page
    Component.onCompleted: HyprlandData.updateAll() // The open apps, for the app search

    // ── Apps ──
    // The installed apps load a moment after the page: names and icons are worked out again once they're there
    readonly property int appsLoaded: DesktopEntries.applications.values.length
    // One that isn't installed: "net.lutris.Lutris" as Lutris
    function appName(cls) {
        page.appsLoaded;
        return DesktopEntries.heuristicLookup(cls)?.name ?? (/^[a-z]+(\.[\w-]+){2,}$/.test(cls) ? cls.split(".").pop() : cls);
    }
    function appIcon(cls) { return Quickshell.iconPath(AppSearch.guessIcon(cls), "application-x-executable"); }
    // A class pattern that's just a list of apps, "^(kitty|org\.gnome\.Nautilus)$", as that list. Else null
    function classList(pattern) {
        if (!pattern) return [];
        const m = /^\^\((.*)\)\$$/.exec(pattern) ?? /^\^(.*)\$$/.exec(pattern);
        if (!m) return null;
        const alts = [];
        let current = "";
        for (let i = 0; i < m[1].length; i++) {
            const ch = m[1][i];
            if (ch === "\\") { current += m[1][i + 1] ?? ""; i++; continue; } // An escaped character is itself
            if (ch === "|") { alts.push(current); current = ""; continue; }
            if ("()*+?[]{}^$.".includes(ch)) return null; // Regex-like (groups, wildcards): a pattern, not names
            current += ch;
        }
        alts.push(current);
        return alts.some(a => a === "") ? null : alts;
    }
    function classPattern(list) { return list.length === 0 ? "" : "^(" + list.map(c => c.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|") + ")$"; }
    // The same for titles, which can also be a part of one: "^(Save As|.*Preferences.*)$". \u0001 stands for the .*
    function titleList(pattern) { return page.classList(pattern ? String(pattern).replace(/\.\*/g, "\u0001") : ""); }
    function titlePattern(list) { return page.classPattern(list).replace(/\u0001/g, ".*"); }
    function titleName(title) { return title.replace(/\u0001/g, "…"); }
    // A pattern as words: "^(Open File|Save As)(.*)$" → "Open File, Save As…"
    function readable(pattern) {
        return String(pattern ?? "").replace(/^\^/, "").replace(/\$$/, "").replace(/\(\.\*\)|\.\*/g, "…")
            .replace(/^\((.*?)\)/, "$1").replace(/\\(.)/g, "$1").replace(/\|/g, ", ");
    }

    // ── Describing a rule ──
    function target(rule) {
        page.appsLoaded;
        const m = rule?.match ?? {};
        const parts = [];
        const apps = page.classList(m.class);
        if (apps && apps.length > 0) parts.push(apps.length <= 3 ? apps.map(page.appName).join(", ")
            : Translation.tr("%1 and %2 more").arg(apps.slice(0, 2).map(page.appName).join(", ")).arg(apps.length - 2));
        else if (m.class) parts.push(m.class === ".*" ? Translation.tr("every app") : Translation.tr("apps like “%1”").arg(page.readable(m.class)));
        if (m.title) parts.push(Translation.tr("titled “%1”").arg(page.readable(m.title)));
        if (m.xwayland === true) parts.push(Translation.tr("XWayland windows"));
        if (m.float === true) parts.push(Translation.tr("floating windows"));
        if (m.float === false) parts.push(Translation.tr("tiled windows"));
        const text = parts.join(", ");
        return text === "" ? (rule?.name ?? "") : text.charAt(0).toUpperCase() + text.slice(1);
    }
    function opacityParts(value) {
        const nums = String(value ?? "").split(/\s+/).filter(t => /^[\d.]+$/.test(t)).map(Number);
        return [nums[0] ?? 1, nums[1] ?? nums[0] ?? 1];
    }
    function summary(rule) {
        const e = rule.effects ?? {};
        const out = [];
        const across = v => String(v).split(/\s+/).join(" × ").replace("% ×", " ×").replace(/(\d)$/, "$1 px"); // "60 × 65%"
        if (e.float) out.push(Translation.tr("Floats"));
        if (e.tile) out.push(Translation.tr("Tiled"));
        if (e.center) out.push(Translation.tr("In the middle"));
        if (e.size) out.push(across(e.size));
        if (e.move) {
            const [x, y] = String(e.move).split(/\s+/);
            const right = /window_w/.test(x), low = /window_h/.test(y);
            out.push(right || low || e.move === "20 60" ? (low ? right ? Translation.tr("Bottom right") : Translation.tr("Bottom left")
                                                               : right ? Translation.tr("Top right") : Translation.tr("Top left"))
                : Translation.tr("%1 from the left, %2 from the top").arg(x).arg(y));
        }
        if (e.pin) out.push(Translation.tr("On every workspace"));
        if (e.workspace) out.push(Translation.tr("Workspace %1").arg(String(e.workspace).replace(" silent", "")));
        if (e.maximize) out.push(Translation.tr("Maximised"));
        if (e.fullscreen) out.push(Translation.tr("Fullscreen"));
        if (e.opacity) {
            const [a, b] = page.opacityParts(e.opacity);
            out.push(a === b ? Translation.tr("%1% opaque").arg(Math.round(a * 100))
                             : Translation.tr("%1% / %2% opaque").arg(Math.round(a * 100)).arg(Math.round(b * 100)));
        }
        if (e.no_blur) out.push(Translation.tr("No blur"));
        if (e.no_shadow) out.push(Translation.tr("No shadow"));
        if (e.rounding === 0) out.push(Translation.tr("Square corners"));
        if (e.no_anim) out.push(Translation.tr("No animations"));
        if (e.keep_aspect_ratio) out.push(Translation.tr("Keeps its shape"));
        if (e.no_initial_focus) out.push(Translation.tr("Doesn't take focus"));
        if (e.idle_inhibit && e.idle_inhibit !== "none") out.push(Translation.tr("Keeps the screen awake"));
        if (e.immediate) out.push(Translation.tr("Allows tearing"));
        return out.join(" · ");
    }

    // ── The list: your apps' rules (the built-in ones, and yours of their kinds, have their own: BuiltinRules) ──
    readonly property var appRules: WindowRules.rules.map((rule, index) => ({ rule: rule, index: index })).filter(item => !item.rule.builtin && !item.rule.kind)
    property string query: ""
    readonly property bool searchable: appRules.length > 8 // Fewer are all in view
    readonly property var shownApps: {
        const q = page.searchable ? page.query.trim().toLowerCase() : "";
        return page.appRules.filter(item => q === "" || [item.rule.note, page.target(item.rule), page.summary(item.rule), item.rule.match?.class, item.rule.match?.title]
            .some(t => String(t ?? "").toLowerCase().includes(q)));
    }
    property bool builtinOpen: false

    // ── Editing: a copy of the rule, saved back as a whole ──
    property int editing: -2 // -2 none, -1 a new rule, else its index
    property string editingName: "" // The rule being edited: followed by name, as other changes move it in the list
    property string newKind: "" // A new rule of a built-in kind (BuiltinRules shows it), else for the list here
    property var form: ({})
    Connections {
        target: WindowRules
        function onRulesChanged() {
            if (page.editing < 0) return;
            const index = WindowRules.rules.findIndex(r => r.name === page.editingName);
            page.editing = index >= 0 ? index : -2; // Removed: close the editor
        }
    }
    function add(kind, effects) {
        HyprlandData.updateAll(); // The open windows, to pick from
        page.edit(-1);
        page.newKind = kind;
        page.form = Object.assign({}, page.form, { kind: kind, effects: JSON.parse(JSON.stringify(effects)) });
    }
    function edit(index) {
        page.newKind = "";
        page.editingName = index >= 0 ? (WindowRules.rules[index]?.name ?? "") : "";
        const r = index >= 0 ? WindowRules.rules[index]
                             : { name: "", note: "", enabled: true, match: {}, effects: { float: true, center: true } };
        page.form = JSON.parse(JSON.stringify(r));
        page.editing = -2; // The editor is made afresh, so its controls start from the form
        Qt.callLater(() => page.editing = index);
    }
    function setMatch(key, value) {
        const m = Object.assign({}, page.form.match);
        if (value === undefined || value === "") delete m[key]; else m[key] = value;
        page.form = Object.assign({}, page.form, { match: m });
    }
    function setEffect(key, value) {
        const e = Object.assign({}, page.form.effects);
        if (value === undefined || value === "" || value === false) delete e[key]; else e[key] = value;
        page.form = Object.assign({}, page.form, { effects: e });
    }
    readonly property bool formValid: Object.keys(page.form.match ?? {}).length > 0 && Object.keys(page.form.effects ?? {}).length > 0
    function saveForm(useNow) { // useNow: the windows already open too
        const rule = JSON.parse(JSON.stringify(page.form));
        if (!rule.name) { // A name Hyprland can tell apart: from the first app, else "rule"
            const apps = page.classList(rule.match.class || rule.match.title) ?? [];
            const base = (apps[0] ?? "rule").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "rule";
            let name = base, n = 2;
            while (WindowRules.rules.some(r => r.name === name)) name = `${base}-${n++}`;
            rule.name = name;
        }
        if (page.editing >= 0) WindowRules.replace(page.editing, rule);
        else WindowRules.add(rule);
        if (useNow) {
            useTimer.rule = rule;
            useTimer.restart();
        }
        page.editing = -2;
    }

    Timer { // Once Hyprland has read the rules again (the looks, it then changes on open windows by itself)
        id: useTimer
        property var rule: null
        interval: 500
        onTriggered: WindowPlacement.use(rule)
    }

    WindowLayoutSection {}
    WindowBehaviourSection {}

    ContentSection {
        title: Translation.tr("App rules")
        icon: "rule"
        SettingRow {
            text: page.editing === -1 && page.newKind === "" ? Translation.tr("New rule") : Translation.tr("Open an app your way")
            description: Translation.tr("Its size, place, workspace and how see-through it is")
            RippleButtonWithIcon {
                visible: page.editing !== -1 || page.newKind !== "" // The new one has its own Cancel
                materialIcon: "add"
                mainText: Translation.tr("Add a rule")
                onClicked: page.edit(-1)
            }
        }
        Loader { // A new rule, over the others
            Layout.fillWidth: true
            readonly property bool settingsRow: true
            active: page.editing === -1 && page.newKind === ""
            visible: active
            sourceComponent: WindowRuleEditor { owner: page }
        }
        SettingsCard {
            visible: page.searchable
            padding: 10
            ChipField {
                Layout.fillWidth: true
                icon: "search"
                pencil: false
                placeholderText: Translation.tr("Search rules")
                onTextChanged: page.query = text
                Keys.onEscapePressed: text = ""
            }
        }
        Repeater {
            model: page.shownApps
            delegate: WindowRuleRow { owner: page }
        }
        SettingRow {
            visible: page.shownApps.length === 0 && page.appRules.length > 0
            text: Translation.tr("No rules match")
        }
        RippleButton { // The built-in fixes, folded
            Layout.fillWidth: true
            id: builtinRow
            readonly property bool settingsRow: true // One stack with the rows over it
            GroupCorners { id: builtinCorners; item: builtinRow; outer: 12 }
            implicitHeight: Math.max(52, builtinHeader.implicitHeight + 18)
            buttonRadiusTop: builtinCorners.top
            buttonRadiusBottom: builtinCorners.bottom
            colBackground: Appearance.ink(0.045)
            colBackgroundHover: Appearance.ink(0.08)
            onClicked: page.builtinOpen = !page.builtinOpen
            contentItem: RowLayout {
                id: builtinHeader
                spacing: 12
                RowText {
                    Layout.leftMargin: 8 // With the button's own, where the rows' names start
                    text: Translation.tr("Built-in fixes")
                    description: Translation.tr("Small things the setup relies on. Rarely worth changing")
                }
                MaterialSymbol {
                    Layout.rightMargin: 12
                    text: page.builtinOpen ? "expand_less" : "expand_more"
                    iconSize: 22
                    color: Appearance.colors.colPrimary
                }
            }
        }
        Loader {
            Layout.fillWidth: true
            active: page.builtinOpen
            visible: active
            sourceComponent: BuiltinRules { owner: page }
        }
    }
}
