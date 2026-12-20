pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
// Settings → Windows: how windows look (WindowLookSection) and tile, then the window rules: every rule Hyprland
// applies to windows, shipped ones included (services/WindowRules.qml saves them and hands them to Hyprland). A rule
// matches apps (or titles, or other window states) and sets how their windows open and look. Fields Settings has no
// control for are kept as they are.
ContentPage {
    id: page
    Component.onCompleted: HyprlandData.updateAll() // The open apps, for the app search

    // ── Apps ──
    // The installed apps load a moment after the page: names and icons are worked out again once they're there
    readonly property int appsLoaded: DesktopEntries.applications.values.length
    function appName(cls) { page.appsLoaded; return DesktopEntries.heuristicLookup(cls)?.name ?? cls; }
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
        if (e.float) out.push(Translation.tr("Floats"));
        if (e.center) out.push(Translation.tr("Centred"));
        if (e.size) out.push(Translation.tr("Size %1").arg(e.size));
        if (e.move) out.push(/^9{5}/.test(e.move) ? Translation.tr("Off screen") : Translation.tr("At %1").arg(e.move));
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

    // ── The list, searchable ──
    property string query: ""
    readonly property var shown: {
        const q = page.query.trim().toLowerCase();
        return WindowRules.rules.map((rule, index) => ({ rule: rule, index: index })).filter(item => q === ""
            || [item.rule.name, item.rule.note, page.target(item.rule), page.summary(item.rule), item.rule.match?.class, item.rule.match?.title]
                .some(t => String(t ?? "").toLowerCase().includes(q)));
    }
    // Built-in fixes (behind-the-scenes rules the setup relies on) sit folded under the app rules
    readonly property var shownApps: page.shown.filter(item => !item.rule.builtin)
    readonly property var shownBuiltin: page.shown.filter(item => item.rule.builtin)
    property bool builtinOpen: false

    // ── Editing: a copy of the rule, saved back as a whole ──
    property int editing: -2 // -2 none, -1 a new rule, else its index
    property string editingName: "" // The rule being edited: followed by name, as other changes move it in the list
    property var form: ({})
    Connections {
        target: WindowRules
        function onRulesChanged() {
            if (page.editing < 0) return;
            const index = WindowRules.rules.findIndex(r => r.name === page.editingName);
            page.editing = index >= 0 ? index : -2; // Removed: close the editor
        }
    }
    function edit(index) {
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
    function saveForm() {
        const rule = JSON.parse(JSON.stringify(page.form));
        if (!rule.name) { // A name Hyprland can tell apart: from the first app, else "rule"
            const apps = page.classList(rule.match.class) ?? [];
            const base = (apps[0] ?? "rule").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "rule";
            let name = base, n = 2;
            while (WindowRules.rules.some(r => r.name === name)) name = `${base}-${n++}`;
            rule.name = name;
        }
        if (page.editing >= 0) WindowRules.replace(page.editing, rule);
        else WindowRules.add(rule);
        page.editing = -2;
    }

    // A rule: its apps' icons in a row (+ how many more), what it does, then small actions (dim till it's pointed at)
    // and its switch. Flat on its section's card like the other pages' rows. A click on it, or Edit, opens it for
    // editing in place: the editor's groups follow on the card under it, and the list stays where it is
    component RuleRow: Item {
        id: ruleRow
        required property var modelData
        readonly property var rule: modelData.rule
        readonly property int ruleIndex: modelData.index
        readonly property var apps: page.classList(rule.match?.class) ?? []
        readonly property bool open: page.editing >= 0 && page.editing === ruleIndex
        readonly property bool lit: rowHover.hovered || open
        Layout.fillWidth: true
        implicitHeight: ruleColumn.implicitHeight
        ColumnLayout {
            id: ruleColumn
            anchors { left: parent.left; right: parent.right; top: parent.top }
            spacing: 0
            Item { // The header: a click on it opens (or closes) the editor
                Layout.fillWidth: true
                implicitHeight: ruleContent.implicitHeight + 24
                HoverHandler { id: rowHover }
                Rectangle { // Pointed at, or open: a soft wash, as Keybinds' rows
                    anchors.fill: parent
                    radius: Appearance.rounding.inWell
                    color: page.glass ? Appearance.colors.colWellRowHover : Appearance.m3colors.m3surfaceContainerHigh
                    opacity: ruleRow.lit ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ruleRow.open ? page.editing = -2 : page.edit(ruleRow.ruleIndex)
                }
                RowLayout {
                    id: ruleContent
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 12 }
                    spacing: 12
                    opacity: ruleRow.rule.enabled === false ? 0.55 : 1
                    Row { // Its apps' icons, round, overlapping a little, then how many more (else what it matches by)
                        spacing: -8
                        Repeater {
                            model: ruleRow.apps.slice(0, 4)
                            delegate: Rectangle {
                                required property string modelData
                                width: 32; height: 32; radius: 16
                                color: Appearance.m3colors.m3surfaceContainerHighest
                                border { width: 2; color: page.glass ? Appearance.colors.colLayer1 : Appearance.m3colors.m3surfaceContainer }
                                IconImage { anchors.centerIn: parent; implicitSize: 20; source: page.appIcon(parent.modelData) }
                            }
                        }
                        Rectangle {
                            visible: ruleRow.apps.length > 4
                            width: 32; height: 32; radius: 16
                            color: Appearance.m3colors.m3surfaceContainerHighest
                            border { width: 2; color: page.glass ? Appearance.colors.colLayer1 : Appearance.m3colors.m3surfaceContainer }
                            StyledText { anchors.centerIn: parent; text: `+${ruleRow.apps.length - 4}`; font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.Bold; color: Appearance.colors.colOnLayer1 }
                        }
                        Rectangle {
                            visible: ruleRow.apps.length === 0
                            width: 32; height: 32; radius: 16
                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                            MaterialSymbol { anchors.centerIn: parent; text: ruleRow.rule.match?.title ? "title" : "select_window"; iconSize: 18; color: Appearance.colors.colPrimary }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: page.target(ruleRow.rule)
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: page.summary(ruleRow.rule) + ((ruleRow.rule.note ?? "") !== "" ? ` · ${ruleRow.rule.note}` : "")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                    RuleAction { // A shipped rule you edited: back to how it ships
                        visible: WindowRules.isEdited(ruleRow.ruleIndex)
                        symbol: "undo"
                        lit: ruleRow.lit
                        tip: Translation.tr("Back to the rule as it ships")
                        onClicked: { if (page.editing === ruleRow.ruleIndex) page.editing = -2; WindowRules.restore(ruleRow.ruleIndex); }
                    }
                    RuleAction {
                        symbol: ruleRow.open ? "close" : "edit"
                        lit: ruleRow.lit
                        tip: ruleRow.open ? Translation.tr("Close without saving") : Translation.tr("Edit")
                        onClicked: ruleRow.open ? page.editing = -2 : page.edit(ruleRow.ruleIndex)
                    }
                    RuleAction {
                        symbol: "delete"
                        lit: ruleRow.lit
                        tip: Translation.tr("Remove")
                        onClicked: WindowRules.remove(ruleRow.ruleIndex) // An editor open on it closes (onRulesChanged)
                    }
                    StyledSwitch {
                        sizeScale: 0.6
                        checked: ruleRow.rule.enabled !== false
                        onClicked: WindowRules.setEnabled(ruleRow.ruleIndex, checked)
                        StyledToolTip { text: Translation.tr("Turn the rule on or off without removing it") }
                    }
                }
            }
            Loader { // The editor, in place, its groups on the section's card
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.bottomMargin: 12
                active: ruleRow.open
                visible: active
                sourceComponent: RuleEditor {}
            }
        }
    }
    // A rule's small action: dim till its rule's pointed at
    component RuleAction: Item {
        id: ruleAction
        property string symbol
        property string tip
        property bool lit: false
        signal clicked()
        implicitWidth: 30
        implicitHeight: 30
        Rectangle { anchors.fill: parent; radius: width / 2; color: Appearance.ink(actionArea.containsMouse ? 0.1 : 0) }
        MaterialSymbol {
            anchors.centerIn: parent
            text: ruleAction.symbol
            iconSize: 18
            color: actionArea.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            opacity: ruleAction.lit ? 1 : 0.3
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        MouseArea { id: actionArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ruleAction.clicked() }
        StyledToolTip { text: ruleAction.tip; extraVisibleCondition: actionArea.containsMouse }
    }

    WindowLookSection {}
    ContentSection {
        title: Translation.tr("Tiling layout")
        icon: "dashboard"
        TilingLayoutPicker {}
    }

    // ── Search and add ──
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        ChipField {
            Layout.fillWidth: true
            icon: "search"
            pencil: false
            well: true // The page's search: a well, as the header's
            placeholderText: Translation.tr("Search rules")
            onTextChanged: page.query = text
            Keys.onEscapePressed: text = ""
        }
        RippleButtonWithIcon { // A new rule open: Cancel
            materialIcon: page.editing === -1 ? "close" : "add"
            mainText: page.editing === -1 ? Translation.tr("Cancel") : Translation.tr("Add a rule")
            onClicked: page.editing === -1 ? page.editing = -2 : page.edit(-1)
        }
    }

    // ── The editor: under the rule while it's open, its groups on the section's card (a new rule's, at the top) ──
    component RuleEditor: ColumnLayout {
        id: editor
        spacing: 10
        readonly property var apps: page.classList(page.form.match?.class)
        property string appQuery: ""
        // More options: open from the start when the rule already uses one of them, or matches by a pattern
        property bool more: false
        Component.onCompleted: {
            const e = page.form.effects ?? {};
            const extra = ["move", "pin", "maximize", "fullscreen", "no_blur", "no_shadow", "rounding", "no_anim",
                           "keep_aspect_ratio", "no_initial_focus", "immediate", "idle_inhibit"];
            editor.more = extra.some(k => e[k] !== undefined) || editor.apps === null || !!page.form.match?.title;
        }
        // Open windows and installed apps matching the search, by window class
        readonly property var results: {
            const q = editor.appQuery.trim().toLowerCase();
            if (q.length === 0) return [];
            const open = (HyprlandData.windowList ?? []).map(w => w.class).filter(c => c && c !== "org.quickshell");
            const installed = DesktopEntries.applications.values.filter(e => !e.noDisplay).map(e => e.startupClass || e.id).filter(c => c);
            return [...new Set(open.concat(installed))].filter(c => (page.appName(c) + " " + c).toLowerCase().includes(q)).slice(0, 8);
        }

        ContentSubsection {
            Layout.fillWidth: true
            title: Translation.tr("Applies to")
            Flow { // The apps it applies to: click one to take it off
                Layout.fillWidth: true
                Layout.leftMargin: 16 // Where the rows' names start
                Layout.rightMargin: 16
                Layout.topMargin: 6 // Room under the group's name
                spacing: 8
                visible: (editor.apps ?? []).length > 0
                Repeater {
                    model: editor.apps ?? []
                    delegate: Rectangle { // A flat piece: its icon, name and ✕ (a click anywhere on it takes it off)
                        id: chosenChip
                        required property string modelData
                        implicitHeight: 34
                        implicitWidth: chosenRow.implicitWidth + 20
                        radius: height / 2
                        color: chipArea.containsMouse ? Appearance.ink(0.11) : Appearance.ink(0.07)
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Row {
                            id: chosenRow
                            x: 9
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 7
                            IconImage { anchors.verticalCenter: parent.verticalCenter; implicitSize: 18; source: page.appIcon(chosenChip.modelData) }
                            StyledText { anchors.verticalCenter: parent.verticalCenter; text: page.appName(chosenChip.modelData); font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "close"; iconSize: 14; color: chipArea.containsMouse ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext }
                        }
                        MouseArea {
                            id: chipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.setMatch("class", page.classPattern(editor.apps.filter(a => a !== chosenChip.modelData)))
                        }
                        StyledToolTip { extraVisibleCondition: chipArea.containsMouse; text: Translation.tr("Take off %1 (window class %2)").arg(page.appName(chosenChip.modelData)).arg(chosenChip.modelData) }
                    }
                }
            }
            StyledText { // A class pattern that isn't a plain list: edited under Advanced
                visible: editor.apps === null
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                wrapMode: Text.Wrap
                text: Translation.tr("This rule matches apps by a pattern (%1). Change it under More options → Advanced.").arg(page.form.match?.class ?? "")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            ChipField { // Find an app to add
                visible: editor.apps !== null
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 6 // Apart from the chips over it
                Layout.bottomMargin: 6
                icon: "search"
                pencil: false
                placeholderText: Translation.tr("Search apps to add")
                onTextChanged: editor.appQuery = text
                Keys.onEscapePressed: text = ""
            }
            Repeater {
                model: editor.results
                delegate: RippleButton {
                    id: resultRow
                    required property string modelData
                    readonly property bool added: (editor.apps ?? []).includes(modelData)
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    implicitHeight: 44
                    buttonRadius: Appearance.rounding.inWell
                    colBackground: "transparent"
                    colBackgroundHover: page.glass ? Appearance.colors.colWellRowHover : Appearance.m3colors.m3surfaceContainerHigh
                    onClicked: if (!added) page.setMatch("class", page.classPattern((editor.apps ?? []).concat([modelData])))
                    contentItem: RowLayout {
                        spacing: 12
                        IconImage { implicitSize: 28; source: page.appIcon(resultRow.modelData) }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText { text: page.appName(resultRow.modelData); color: Appearance.colors.colOnLayer1 }
                            StyledText { text: resultRow.modelData; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                        }
                        MaterialSymbol { text: resultRow.added ? "check" : "add"; iconSize: 20; color: Appearance.colors.colPrimary }
                    }
                }
            }
            StyledText {
                visible: editor.appQuery.trim() !== "" && editor.results.length === 0
                Layout.leftMargin: 16
                text: Translation.tr("No apps match. You can type a window class under More options → Advanced.")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            StyledText { // Conditions there's no control for: kept, and said
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                visible: text !== ""
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
                text: {
                    const m = page.form.match ?? {};
                    const extra = [];
                    if (m.xwayland === true) extra.push(Translation.tr("XWayland windows"));
                    if (m.float === true) extra.push(Translation.tr("floating windows"));
                    if (m.float === false) extra.push(Translation.tr("tiled windows"));
                    return extra.length ? Translation.tr("Only %1.").arg(extra.join(Translation.tr(" and "))) : "";
                }
            }
        }

        ContentSubsection {
            Layout.fillWidth: true
            title: Translation.tr("Placement")
            ConfigSwitch {
                text: Translation.tr("Floating")
                description: Translation.tr("Opens over the tiled windows instead of between them")
                checked: !!page.form.effects?.float
                onCheckedChanged: if (checked !== !!page.form.effects?.float) page.setEffect("float", checked)
            }
            ConfigSwitch {
                text: Translation.tr("Centred")
                description: Translation.tr("In the middle of the screen")
                checked: !!page.form.effects?.center
                onCheckedChanged: if (checked !== !!page.form.effects?.center) page.setEffect("center", checked)
            }
            SettingRow {
                text: Translation.tr("Size")
                tooltip: Translation.tr("Width and height, in % of the screen or pixels, like 60% 65%. On a wide screen the width is of its 16:9 middle. For floating windows")
                ChipField {
                    icon: "aspect_ratio"
                    Layout.preferredWidth: 160
                    placeholderText: "60% 65%" // An example, in the box while it's empty
                    text: page.form.effects?.size ?? ""
                    onTextChanged: if (text !== (page.form.effects?.size ?? "")) page.setEffect("size", text.replace(/\n/g, "").trim())
                }
            }
            SettingRow {
                visible: editor.more
                text: Translation.tr("Position")
                tooltip: Translation.tr("Left and top, in % of the screen or pixels, like 73% 72%. On a wide screen a left past half keeps its distance from the right edge. For floating windows")
                ChipField {
                    icon: "open_with"
                    Layout.preferredWidth: 160
                    placeholderText: "73% 72%"
                    text: page.form.effects?.move ?? ""
                    onTextChanged: if (text !== (page.form.effects?.move ?? "")) page.setEffect("move", text.replace(/\n/g, "").trim())
                }
            }
            ConfigSwitch {
                visible: editor.more
                text: Translation.tr("On every workspace")
                description: Translation.tr("Follows you to whichever workspace you switch to")
                checked: !!page.form.effects?.pin
                onCheckedChanged: if (checked !== !!page.form.effects?.pin) page.setEffect("pin", checked)
            }
            ConfigSwitch {
                visible: editor.more
                text: Translation.tr("Maximised")
                description: Translation.tr("Fills the screen but keeps the bar")
                checked: !!page.form.effects?.maximize
                onCheckedChanged: if (checked !== !!page.form.effects?.maximize) page.setEffect("maximize", checked)
            }
            ConfigSwitch {
                visible: editor.more
                text: Translation.tr("Fullscreen")
                description: Translation.tr("Covers the whole screen, bar too")
                checked: !!page.form.effects?.fullscreen
                onCheckedChanged: if (checked !== !!page.form.effects?.fullscreen) page.setEffect("fullscreen", checked)
            }
            ConfigComboBox { // A dropdown row, as the rest of Placement (an 11-part bar across the card was wide)
                readonly property string current: String(page.form.effects?.workspace ?? "")
                text: Translation.tr("Workspace")
                description: Translation.tr("Where it opens, or always on one")
                icon: "space_dashboard"
                currentValue: Number(current.split(" ")[0]) || 0
                onSelected: newValue => page.setEffect("workspace", newValue > 0 ? `${newValue}${current === "" || current.includes("silent") ? " silent" : ""}` : "")
                options: [{ displayName: Translation.tr("Where it opens"), value: 0 }]
                    .concat([1, 2, 3, 4, 5, 6, 7, 8, 9, 10].map(n => ({ displayName: Translation.tr("Workspace %1").arg(n), value: n })))
            }
            ConfigSwitch {
                visible: String(page.form.effects?.workspace ?? "") !== ""
                text: Translation.tr("Stay where I am when it opens")
                description: Translation.tr("Opening it doesn't switch you to its workspace")
                checked: String(page.form.effects?.workspace ?? "").includes("silent")
                onCheckedChanged: {
                    const n = String(page.form.effects?.workspace ?? "").split(" ")[0];
                    if (n) page.setEffect("workspace", checked ? `${n} silent` : n);
                }
            }
        }

        ContentSubsection {
            Layout.fillWidth: true
            title: Translation.tr("Look")
            Repeater { // Opacity, focused and not
                model: [{ label: Translation.tr("Opacity when focused"), part: 0 }, { label: Translation.tr("Opacity when not focused"), part: 1 }]
                delegate: ConfigSpinBox { // The settings' slider row, in percent
                    required property var modelData
                    text: modelData.label
                    description: modelData.part === 0 ? Translation.tr("How see-through it is while you use it") : Translation.tr("While another window has the focus")
                    readonly property int level: Math.round(page.opacityParts(page.form.effects?.opacity)[modelData.part] * 100)
                    suffix: "%"
                    from: 30
                    to: 100
                    value: level
                    onValueChanged: {
                        if (Math.round(value) === level) return; // The form's own value coming in
                        const parts = page.opacityParts(page.form.effects?.opacity);
                        parts[modelData.part] = Math.round(Math.max(30, Math.min(100, value))) / 100;
                        page.setEffect("opacity", parts[0] >= 1 && parts[1] >= 1 ? "" : `${parts[0]} override ${parts[1]} override`);
                    }
                }
            }
            ConfigSwitch {
                visible: editor.more
                text: Translation.tr("No blur behind it")
                description: Translation.tr("Its see-through parts show the windows behind sharp")
                checked: !!page.form.effects?.no_blur
                onCheckedChanged: if (checked !== !!page.form.effects?.no_blur) page.setEffect("no_blur", checked)
            }
            ConfigSwitch {
                visible: editor.more
                text: Translation.tr("No shadow")
                description: Translation.tr("Without the drop shadow")
                checked: !!page.form.effects?.no_shadow
                onCheckedChanged: if (checked !== !!page.form.effects?.no_shadow) page.setEffect("no_shadow", checked)
            }
            ConfigSwitch {
                visible: editor.more
                text: Translation.tr("Square corners")
                description: Translation.tr("Without the rounded corners")
                checked: page.form.effects?.rounding === 0
                onCheckedChanged: page.setEffect("rounding", checked ? 0 : undefined)
            }
            ConfigSwitch {
                visible: editor.more
                text: Translation.tr("No animations")
                description: Translation.tr("It appears and closes at once")
                checked: !!page.form.effects?.no_anim
                onCheckedChanged: if (checked !== !!page.form.effects?.no_anim) page.setEffect("no_anim", checked)
            }
            ConfigSwitch {
                visible: editor.more
                text: Translation.tr("Keep its shape when resized")
                description: Translation.tr("Resizing keeps its width to height ratio")
                checked: !!page.form.effects?.keep_aspect_ratio
                onCheckedChanged: if (checked !== !!page.form.effects?.keep_aspect_ratio) page.setEffect("keep_aspect_ratio", checked)
            }
        }

        ContentSubsection {
            visible: editor.more
            Layout.fillWidth: true
            title: Translation.tr("Behaviour")
            ConfigSwitch {
                text: Translation.tr("Don't take focus when it opens")
                description: Translation.tr("Keep typing where you were")
                checked: !!page.form.effects?.no_initial_focus
                onCheckedChanged: if (checked !== !!page.form.effects?.no_initial_focus) page.setEffect("no_initial_focus", checked)
            }
            ConfigSwitch {
                text: Translation.tr("Allow tearing (lower input lag in games)")
                description: Translation.tr("Frames show the moment they're ready, at the cost of the odd tear")
                checked: !!page.form.effects?.immediate
                onCheckedChanged: if (checked !== !!page.form.effects?.immediate) page.setEffect("immediate", checked)
            }
            ContentSubsectionLabel { text: Translation.tr("Keep the screen awake") }
            ConfigSelectionArray {
                currentValue: page.form.effects?.idle_inhibit ?? "none"
                onSelected: newValue => page.setEffect("idle_inhibit", newValue === "none" ? "" : newValue)
                options: [
                    { displayName: Translation.tr("No"), icon: "bedtime", value: "none" },
                    { displayName: Translation.tr("While focused"), icon: "center_focus_strong", value: "focus" },
                    { displayName: Translation.tr("While fullscreen"), icon: "fullscreen", value: "fullscreen" },
                    { displayName: Translation.tr("While open"), icon: "visibility", value: "always" }
                ]
            }
        }

        ContentSubsection {
            visible: editor.more
            Layout.fillWidth: true
            title: Translation.tr("Advanced")
            SettingRow {
                text: Translation.tr("Window class pattern")
                tooltip: Translation.tr("A regular expression. The app search fills it in")
                ChipField {
                    icon: "apps"
                    Layout.preferredWidth: 340
                    text: page.form.match?.class ?? ""
                    onTextChanged: if (text !== (page.form.match?.class ?? "")) page.setMatch("class", text.replace(/\n/g, ""))
                }
            }
            SettingRow {
                text: Translation.tr("Window title pattern")
                tooltip: Translation.tr("A regular expression, like ^(Picture-in-Picture)(.*)$ for titles that start that way")
                ChipField {
                    icon: "title"
                    Layout.preferredWidth: 340
                    text: page.form.match?.title ?? ""
                    onTextChanged: if (text !== (page.form.match?.title ?? "")) page.setMatch("title", text.replace(/\n/g, ""))
                }
            }
            SettingRow {
                text: Translation.tr("Note")
                tooltip: Translation.tr("Why the rule is there, for later")
                ChipField {
                    icon: "sticky_note_2"
                    Layout.preferredWidth: 340
                    text: page.form.note ?? ""
                    onTextChanged: page.form.note = text.replace(/\n/g, " ")
                }
            }
        }

        RowLayout { // Save and the rest, at the rows' ends
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.topMargin: 4
            spacing: 8
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 4 // Under the rows' names
                visible: !page.formValid
                wrapMode: Text.Wrap
                text: Object.keys(page.form.match ?? {}).length === 0 ? Translation.tr("Add an app, or a pattern under More options.")
                                                                      : Translation.tr("Turn on at least one thing for it to do.")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            RippleButtonWithIcon {
                materialIcon: editor.more ? "expand_less" : "expand_more"
                mainText: editor.more ? Translation.tr("Fewer options") : Translation.tr("More options")
                onClicked: editor.more = !editor.more
            }
            Item { Layout.fillWidth: page.formValid }
            Row { // Cancel | Save, joined (4 px where they meet), Save in the accent
                spacing: 3
                RippleButtonWithIcon {
                    buttonRadiusRight: 4
                    materialIcon: "close"
                    mainText: Translation.tr("Cancel")
                    onClicked: page.editing = -2
                }
                RippleButtonWithIcon {
                    buttonRadiusLeft: 4
                    enabled: page.formValid
                    opacity: enabled ? 1 : 0.45
                    toggled: true // The accent: the one that does the thing
                    colBackgroundToggled: Appearance.colors.colPrimary
                    colBackgroundToggledHover: Appearance.colors.colPrimaryHover
                    colRippleToggled: Appearance.colors.colPrimaryActive
                    onClicked: page.saveForm()
                    contentItem: Row {
                        spacing: 6
                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "check"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnPrimary }
                        StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Save"); font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.DemiBold; color: Appearance.colors.colOnPrimary }
                    }
                }
            }
        }
    }

    Loader { // A new rule: at the top, in a section of its own
        Layout.fillWidth: true
        active: page.editing === -1
        visible: active
        sourceComponent: ContentSection {
            title: Translation.tr("New rule")
            icon: "edit_square"
            RuleEditor {}
        }
    }

    // ── Every rule ──
    ContentSection {
        title: page.query.trim() === "" ? Translation.tr("Rules (%1)").arg(page.shownApps.length)
                                        : Translation.tr("Rules matching “%1”").arg(page.query.trim())
        icon: "rule"
        spacing: 4
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 8
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: Translation.tr("How windows open and look, app by app. A change applies to windows opened after you save it. When two rules set the same thing, the lower one wins.")
        }
        Repeater {
            model: page.shownApps
            delegate: RuleRow {}
        }
        RippleButton { // The built-in fixes, folded
            visible: page.shownBuiltin.length > 0
            Layout.fillWidth: true
            implicitHeight: builtinHeader.implicitHeight + 24
            buttonRadius: Appearance.rounding.inWell
            colBackground: "transparent"
            colBackgroundHover: page.glass ? Appearance.colors.colWellRowHover : Appearance.m3colors.m3surfaceContainerHigh
            onClicked: page.builtinOpen = !page.builtinOpen
            contentItem: RowLayout {
                id: builtinHeader
                spacing: 12
                MaterialSymbol {
                    Layout.leftMargin: 4
                    Layout.preferredWidth: 32 // Under the rules' icons
                    horizontalAlignment: Text.AlignHCenter
                    text: page.builtinOpen || page.query.trim() !== "" ? "expand_less" : "expand_more"
                    iconSize: 22
                    color: Appearance.colors.colPrimary
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    StyledText {
                        text: Translation.tr("Built-in fixes (%1)").arg(page.shownBuiltin.length)
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: Translation.tr("Small fixes the setup relies on, like no blur behind XWayland menus. Rarely worth changing.")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
        Repeater { // Open, or while searching
            model: page.builtinOpen || page.query.trim() !== "" ? page.shownBuiltin : []
            delegate: RuleRow {}
        }
        StyledText {
            visible: page.shown.length === 0
            Layout.leftMargin: 16
            Layout.bottomMargin: 8
            text: page.query.trim() === "" ? Translation.tr("No rules yet.") : Translation.tr("No rules match.")
            color: Appearance.colors.colSubtext
        }
    }
}
