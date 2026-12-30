pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * A window rule, opened (Settings → Windows): the apps it's for, a picture of what it does beside how it opens, the
 * small extras as chips, and the patterns folded away. It changes `owner.form`, a copy of the rule, which Save puts
 * back as a whole. Fields there's no control for stay as they are.
 */
ColumnLayout {
    id: editor
    required property var owner // WindowRulesConfig: the form, and names and icons for apps
    readonly property var effects: owner.form.effects ?? {}
    // Found by window title (the shell's windows, dialogs), or by app
    readonly property bool byTitle: ["shell", "dialogs"].includes(owner.form.kind)
    readonly property string matchKey: byTitle ? "title" : "class"
    readonly property var apps: byTitle ? owner.titleList(owner.form.match?.title) : owner.classList(owner.form.match?.class) // null: a pattern, not a list
    function setApps(list) { owner.setMatch(matchKey, byTitle ? owner.titlePattern(list) : owner.classPattern(list)); }
    function nameOf(item) { return byTitle ? owner.titleName(item) : owner.appName(item); }
    function iconOf(item) { return owner.appIcon(byTitle ? (HyprlandData.windowList ?? []).find(w => w.title === item)?.class ?? "" : item); }
    // A rule that finds its windows some other way than by app: apps added to it would only narrow it
    readonly property bool otherwise: apps === null || (owner.editing >= 0 && !owner.form.match?.[matchKey] && Object.keys(owner.form.match ?? {}).length > 0)
    readonly property bool wide: width >= 900
    spacing: 2 // Its parts are boxes of their own, in one stack with the rows round it (GroupCorners)
    readonly property bool joinedAbove: true
    readonly property bool joinedBelow: true

    // ── Apps ──
    property bool adding: false
    property string appQuery: ""
    property bool patterns: false
    Component.onCompleted: {
        editor.adding = owner.editing === -1;
        editor.patterns = !owner.form.builtin && (editor.apps === null || (!byTitle && !!owner.form.match?.title));
    }
    // Open windows and installed apps matching the search, by window class
    readonly property var results: {
        const q = editor.appQuery.trim().toLowerCase();
        if (!editor.adding || editor.copying || (q === "" && !editor.byTitle)) return [];
        if (editor.byTitle) { // The open windows, the shell's own first for its kind. Then what's typed, as part of a title
            const shells = editor.owner.form.kind === "shell";
            const titles = (HyprlandData.windowList ?? []).filter(w => w.title && w.title.toLowerCase().includes(q))
                .sort((a, b) => shells ? (b.class === "org.quickshell") - (a.class === "org.quickshell") : 0).map(w => w.title);
            return [...new Set(titles)].slice(0, 6).concat(q === "" ? [] : [`\u0001${editor.appQuery.trim()}\u0001`]);
        }
        const open = (HyprlandData.windowList ?? []).map(w => w.class).filter(c => c && c !== "org.quickshell");
        const installed = DesktopEntries.applications.values.filter(e => !e.noDisplay).map(e => e.startupClass || e.id).filter(c => c);
        return [...new Set(open.concat(installed))].filter(c => (owner.appName(c) + " " + c).toLowerCase().includes(q)).slice(0, 6);
    }

    // ── Like a window that's open: its app, and where it is ──
    property bool copying: false
    readonly property var windows: !copying ? [] : (HyprlandData.windowList ?? []).filter(w => w.class && w.mapped !== false && w.title !== "Ninomae Settings"
        && (editor.byTitle ? w.title : w.class !== "org.quickshell")) // The shell's have a kind of their own, by title
    function copy(w) {
        const e = Object.assign({}, editor.effects);
        for (const k of ["fullscreen", "maximize", "float", "tile", "size", "center", "move", "pin", "workspace"]) delete e[k];
        editor.setEffects(Object.assign(e, WindowPlacement.effectsOf(w)));
        const item = editor.byTitle ? w.title : w.class;
        if (!(editor.apps ?? []).includes(item)) editor.setApps((editor.apps ?? []).concat([item]));
        editor.ownSize = false;
        editor.copying = false;
        editor.adding = false;
        appField.text = "";
    }
    function startCopying() {
        HyprlandData.updateAll();
        editor.copying = !editor.copying;
    }
    readonly property int openNow: WindowPlacement.matches(owner.form).length // Windows it's for, open already

    // ── How it opens: one of these at a time ──
    readonly property string opens: effects.fullscreen ? "fullscreen" : effects.maximize ? "maximize" : effects.float ? "float" : effects.tile ? "tile" : ""
    // Size and place are for floating windows. A dialog that floats by itself can have them too
    readonly property bool placed: opens === "float" || (opens === "" && !!(effects.size || effects.center || effects.move))
    property var lastPlace: ({ center: true }) // Put back when it floats again
    function setOpens(value) {
        const e = Object.assign({}, editor.effects);
        const floating = ["size", "center", "move", "pin"];
        if (editor.placed) {
            const kept = {};
            for (const k of floating) if (e[k] !== undefined) kept[k] = e[k];
            editor.lastPlace = kept;
        }
        for (const k of ["fullscreen", "maximize", "float", "tile"].concat(floating)) delete e[k];
        if (value !== "") e[value] = true;
        if (value === "float") Object.assign(e, editor.lastPlace);
        if (value === "maximize" || value === "fullscreen") delete e.no_initial_focus; // Hyprland does only one of the two
        editor.setEffects(e);
    }
    function setEffects(e) { owner.form = Object.assign({}, owner.form, { effects: e }); }

    // ── Size ──
    readonly property var sizes: ["45% 50%", "60% 65%", "75% 80%"]
    readonly property string size: String(effects.size ?? "")
    property bool ownSize: false // Other, picked: the sliders stay as they pass a named size
    readonly property bool otherSize: ownSize || (size !== "" && !sizes.includes(size))
    // ── Place ──
    readonly property var corners: ({ topLeft: "20 60", topRight: "monitor_w-window_w-20 60",
        bottomLeft: "20 monitor_h-window_h-20", bottomRight: "monitor_w-window_w-20 monitor_h-window_h-20" })
    readonly property string move: String(effects.move ?? "")
    readonly property string corner: Object.keys(corners).find(k => corners[k] === move) ?? ""
    readonly property string place: effects.center ? "center" : corner !== "" ? "corner" : move !== "" ? "other" : ""
    function setPlace(value) {
        const e = Object.assign({}, editor.effects);
        delete e.center;
        delete e.move;
        if (value === "center") e.center = true;
        else if (value === "corner") e.move = editor.corners.bottomRight;
        else if (value === "other") e.move = "10% 15%";
        editor.setEffects(e);
    }
    // "60% 65%" as [60, 65]. Pixels, or a sum: null, and it's typed instead
    function percents(text) {
        const m = /^(\d+(?:\.\d+)?)% (\d+(?:\.\d+)?)%$/.exec(text);
        return m ? [Number(m[1]), Number(m[2])] : null;
    }

    // Two sliders for a "60% 65%" (or, for one in pixels, the text)
    component PercentRows: ColumnLayout {
        id: rows
        property string effect
        property var names: []
        property string typedName // Both in one, typed
        property int least: 0
        readonly property string current: String(editor.effects[effect] ?? "")
        readonly property var parts: editor.percents(current)
        Layout.fillWidth: true
        spacing: 2
        readonly property bool settingsRow: true
        readonly property bool joinedAbove: true
        readonly property bool joinedBelow: true
        Repeater {
            model: rows.parts ? 2 : 0
            ConfigSpinBox {
                required property int index
                readonly property int level: Math.round(rows.parts?.[index] ?? rows.least)
                text: rows.names[index]
                suffix: "%"
                from: rows.least
                to: 100
                value: level
                onValueChanged: {
                    if (Math.round(value) === level || !rows.parts) return; // The form's own value coming in
                    const next = rows.parts.slice();
                    next[index] = Math.round(value);
                    editor.owner.setEffect(rows.effect, `${next[0]}% ${next[1]}%`);
                }
            }
        }
        SettingRow {
            visible: !rows.parts
            text: rows.typedName
            description: Translation.tr("In pixels, or % of the screen")
            ChipField {
                Layout.preferredWidth: 180
                text: rows.current
                onEditingFinished: if (text.trim() !== "" && text.trim() !== rows.current) editor.owner.setEffect(rows.effect, text.trim().replace(/\s+/g, " "))
            }
        }
    }

    component PickRow: RippleButton { // Something to pick: an app, a window
        id: pick
        property string picture: "" // An icon's path
        property string symbol: "" // In its place
        property string name
        property string about: ""
        property bool added: false
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.rightMargin: 6
        implicitHeight: 44
        buttonRadius: Appearance.rounding.inWell
        colBackground: "transparent"
        colBackgroundHover: editor.owner.glass ? Appearance.colors.colWellRowHover : Appearance.m3colors.m3surfaceContainerHigh
        contentItem: RowLayout {
            spacing: 12
            Item {
                Layout.leftMargin: 10
                Layout.fillWidth: false
                implicitWidth: 28
                implicitHeight: 28
                IconImage { visible: pick.symbol === ""; anchors.centerIn: parent; implicitSize: 28; source: pick.picture }
                MaterialSymbol { visible: pick.symbol !== ""; anchors.centerIn: parent; text: pick.symbol; iconSize: 22; color: Appearance.colors.colPrimary }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: pick.name; color: Appearance.colors.colOnLayer1 }
                StyledText { Layout.fillWidth: true; visible: text !== ""; elide: Text.ElideRight; text: pick.about; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtextGlass }
            }
            MaterialSymbol { Layout.rightMargin: 14; Layout.fillWidth: false; text: pick.added ? "check" : "add"; iconSize: 20; color: Appearance.colors.colPrimary }
        }
    }

    SettingsCard { // The apps it's for, and finding another
        visible: !(editor.otherwise && editor.owner.form.builtin)
        padding: 0
        spacing: 0
        Flow { // The apps: a click takes one off
            Layout.fillWidth: true
            Layout.leftMargin: 16 // Where the rows' names start
            Layout.rightMargin: 14
            Layout.topMargin: 10
            Layout.bottomMargin: 8
            spacing: 6
            visible: !editor.otherwise && (editor.apps.length > 0 || !editor.adding)
            Repeater {
                model: editor.apps ?? []
                delegate: Rectangle {
                    id: chosenChip
                    required property string modelData
                    implicitHeight: 38 // The button's beside it
                    implicitWidth: chosenRow.implicitWidth + 22
                    radius: height / 2
                    color: chipArea.containsMouse ? Appearance.ink(0.11) : Appearance.ink(0.07)
                    Row {
                        id: chosenRow
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        IconImage { anchors.verticalCenter: parent.verticalCenter; implicitSize: 18; source: editor.iconOf(chosenChip.modelData); visible: !editor.byTitle }
                        StyledText { anchors.verticalCenter: parent.verticalCenter; text: editor.nameOf(chosenChip.modelData); width: Math.min(implicitWidth, 360); elide: Text.ElideRight; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "close"; iconSize: 14; color: chipArea.containsMouse ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext }
                    }
                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: editor.setApps(editor.apps.filter(a => a !== chosenChip.modelData))
                    }
                    StyledToolTip { extraVisibleCondition: chipArea.containsMouse; text: editor.byTitle ? Translation.tr("Take off") : Translation.tr("Take off %1 (window class %2)").arg(editor.owner.appName(chosenChip.modelData)).arg(chosenChip.modelData) }
                }
            }
            RippleButtonWithIcon {
                visible: !editor.adding
                materialIcon: "add"
                mainText: editor.byTitle ? Translation.tr("Add a window") : Translation.tr("Add an app")
                onClicked: {
                    editor.adding = true;
                    appField.forceActiveFocus();
                }
            }
            RippleButtonWithIcon {
                visible: !editor.adding
                materialIcon: editor.copying ? "close" : "select_window"
                mainText: Translation.tr("Copy an open window")
                onClicked: editor.startCopying()
            }
        }
        StyledText {
            visible: editor.otherwise && !editor.owner.form.builtin // Those have a name saying it
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.topMargin: 10
            Layout.bottomMargin: 8
            wrapMode: Text.Wrap
            text: editor.owner.form.match?.class || editor.owner.form.match?.title ? Translation.tr("Finds its windows by a pattern")
                : Translation.tr("For: %1").arg(editor.owner.target(editor.owner.form))
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtextGlass
        }
        RowLayout {
            visible: editor.adding && !editor.otherwise
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 14
            Layout.topMargin: (editor.apps ?? []).length > 0 ? 0 : 10 // First, under the section's line
            Layout.bottomMargin: 6
            spacing: 8
            ChipField { // Find an app to add
                id: appField
                Layout.fillWidth: true
                icon: "search"
                pencil: false
                placeholderText: editor.byTitle ? Translation.tr("Pick an open window, or type part of its title") : Translation.tr("Search apps to add")
                onTextChanged: editor.appQuery = text
                Keys.onEscapePressed: {
                    text = "";
                    editor.adding = (editor.apps ?? []).length === 0;
                }
            }
            RippleButtonWithIcon {
                materialIcon: editor.copying ? "close" : "select_window"
                mainText: Translation.tr("Copy an open window")
                onClicked: editor.startCopying()
            }
        }
        Repeater {
            model: editor.results
            PickRow {
                required property string modelData
                readonly property bool typed: modelData.startsWith("\u0001") // Part of a title
                added: (editor.apps ?? []).includes(modelData)
                symbol: typed ? "title" : ""
                picture: typed ? "" : editor.iconOf(modelData)
                name: typed ? Translation.tr("Any window with “%1” in its title").arg(modelData.slice(1, -1)) : editor.nameOf(modelData)
                about: editor.byTitle ? "" : modelData
                onClicked: {
                    if (!added) editor.setApps((editor.apps ?? []).concat([modelData]));
                    editor.adding = false;
                    appField.text = "";
                }
            }
        }
        StyledText {
            visible: editor.copying
            Layout.leftMargin: 16
            Layout.bottomMargin: 2
            text: editor.windows.length > 0 ? Translation.tr("Pick a window. The rule opens its app the way that window is now")
                : Translation.tr("No windows are open")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
        Repeater {
            model: editor.copying ? editor.windows : []
            PickRow {
                required property var modelData
                picture: editor.owner.appIcon(modelData.class)
                name: modelData.title || editor.owner.appName(modelData.class)
                about: WindowPlacement.about(modelData)
                onClicked: editor.copy(modelData)
            }
        }
        StyledText {
            visible: editor.adding && editor.appQuery.trim() !== "" && editor.results.length === 0
            Layout.leftMargin: 16
            Layout.bottomMargin: 6
            text: Translation.tr("No apps match")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtextGlass
        }
    }

    // ── The picture | how it opens ──
    GridLayout {
        readonly property bool settingsRow: true
        readonly property bool joinedAbove: true
        readonly property bool joinedBelow: true
        Layout.fillWidth: true
        columns: editor.wide ? 2 : 1
        columnSpacing: 2
        rowSpacing: 2
        SettingsCard {
            Layout.fillWidth: !editor.wide
            Layout.fillHeight: true
            Layout.preferredWidth: 492
            verticalPadding: 12
            WindowRulePicture {
                Layout.fillWidth: true
                Layout.maximumWidth: 460
                Layout.alignment: Qt.AlignHCenter
                effects: editor.effects
                icon: (editor.apps ?? []).length > 0 ? editor.owner.appIcon(editor.apps[0]) : ""
                caption: editor.owner.summary({ effects: editor.effects }) || Translation.tr("Opens as usual")
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2
            readonly property bool settingsRow: true
            readonly property bool joinedAbove: true
            readonly property bool joinedBelow: true
            ConfigChoiceRow {
                text: Translation.tr("Opens")
                currentValue: editor.opens
                onSelected: newValue => editor.setOpens(newValue)
                options: [
                    { displayName: Translation.tr("As usual"), value: "" },
                    { displayName: Translation.tr("Tiled"), value: "tile" },
                    { displayName: Translation.tr("Floating"), value: "float" },
                    { displayName: Translation.tr("Maximised"), value: "maximize" },
                    { displayName: Translation.tr("Fullscreen"), value: "fullscreen" }
                ]
            }
            ConfigChoiceRow {
                visible: editor.placed
                text: Translation.tr("Size")
                currentValue: editor.otherSize ? "other" : editor.size
                onSelected: newValue => {
                    editor.ownSize = newValue === "other";
                    if (newValue !== "other") editor.owner.setEffect("size", newValue);
                    else if (editor.size === "") editor.owner.setEffect("size", editor.sizes[1]);
                }
                options: [
                    { displayName: Translation.tr("Its own"), value: "" },
                    { displayName: Translation.tr("Small"), value: editor.sizes[0] },
                    { displayName: Translation.tr("Medium"), value: editor.sizes[1] },
                    { displayName: Translation.tr("Large"), value: editor.sizes[2] },
                    { displayName: Translation.tr("Other"), value: "other" }
                ]
            }
            PercentRows {
                visible: editor.placed && editor.otherSize
                effect: "size"
                least: 10
                names: [Translation.tr("Width"), Translation.tr("Height")]
                typedName: Translation.tr("Width and height")
            }
            ConfigChoiceRow {
                visible: editor.placed
                text: Translation.tr("Place")
                currentValue: editor.place
                onSelected: newValue => editor.setPlace(newValue)
                options: [
                    { displayName: Translation.tr("Its own"), value: "" },
                    { displayName: Translation.tr("Centre"), value: "center" },
                    { displayName: Translation.tr("Corner"), value: "corner" },
                    { displayName: Translation.tr("Other"), value: "other" }
                ]
            }
            ConfigChoiceRow {
                visible: editor.placed && editor.place === "corner"
                text: Translation.tr("Which corner")
                currentValue: editor.corner
                onSelected: newValue => editor.owner.setEffect("move", editor.corners[newValue])
                options: [
                    { displayName: Translation.tr("Top left"), value: "topLeft" },
                    { displayName: Translation.tr("Top right"), value: "topRight" },
                    { displayName: Translation.tr("Bottom left"), value: "bottomLeft" },
                    { displayName: Translation.tr("Bottom right"), value: "bottomRight" }
                ]
            }
            PercentRows {
                visible: editor.placed && editor.place === "other"
                effect: "move"
                names: [Translation.tr("From the left"), Translation.tr("From the top")]
                typedName: Translation.tr("From the left and top")
            }
            ConfigComboBox {
                id: workspaceRow
                readonly property string current: String(editor.effects.workspace ?? "")
                readonly property string where: current.replace(/ silent$/, "")
                readonly property bool numbered: where === "" || /^([1-9]|10)$/.test(where)
                text: Translation.tr("Workspace")
                icon: "space_dashboard"
                currentValue: where
                onSelected: newValue => editor.owner.setEffect("workspace", newValue === "" ? "" : `${newValue}${current === "" || current.endsWith(" silent") ? " silent" : ""}`)
                options: [{ displayName: Translation.tr("Where I am"), value: "" }]
                    .concat([1, 2, 3, 4, 5, 6, 7, 8, 9, 10].map(n => ({ displayName: Translation.tr("Workspace %1").arg(n), value: String(n) })))
                    .concat(numbered ? [] : [{ displayName: where, value: where }]) // One written by hand
            }
            ConfigChoiceRow {
                visible: workspaceRow.current !== ""
                text: Translation.tr("When it opens")
                currentValue: workspaceRow.current.endsWith(" silent")
                onSelected: newValue => editor.owner.setEffect("workspace", workspaceRow.where + (newValue ? " silent" : ""))
                options: [{ displayName: Translation.tr("Stay where I am"), value: true }, { displayName: Translation.tr("Go there"), value: false }]
            }
            Repeater { // Opacity, focused and not
                model: [Translation.tr("Opacity"), Translation.tr("When not focused")]
                delegate: ConfigSpinBox {
                    required property string modelData
                    required property int index
                    readonly property int level: Math.round(editor.owner.opacityParts(editor.effects.opacity)[index] * 100)
                    text: modelData
                    suffix: "%"
                    from: 30
                    to: 100
                    value: level
                    onValueChanged: {
                        if (Math.round(value) === level) return; // The form's own value coming in
                        const parts = editor.owner.opacityParts(editor.effects.opacity);
                        parts[index] = Math.round(Math.max(30, Math.min(100, value))) / 100;
                        editor.owner.setEffect("opacity", parts[0] >= 1 && parts[1] >= 1 ? "" : `${parts[0]} override ${parts[1]} override`);
                    }
                }
            }
            SettingsCard { // The small extras, down to the picture's foot
                Layout.fillHeight: true
                verticalPadding: 12
                spacing: 8
                StyledText {
                    text: Translation.tr("Also")
                    color: Appearance.colors.colOnLayer1
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [
                            { key: "pin", name: Translation.tr("On every workspace"), icon: "push_pin", about: Translation.tr("Follows you to whichever workspace you switch to") },
                            { key: "no_initial_focus", name: Translation.tr("Don't take focus"), icon: "do_not_touch", about: Translation.tr("You keep typing where you were when it opens") },
                            { key: "no_blur", name: Translation.tr("No blur"), icon: "blur_off", about: Translation.tr("Its see-through parts show what's behind them sharp") },
                            { key: "no_shadow", name: Translation.tr("No shadow"), icon: "ev_shadow", about: Translation.tr("Without the shadow round it") },
                            { key: "rounding", on: 0, name: Translation.tr("Square corners"), icon: "crop_square", about: Translation.tr("Without the rounded corners") },
                            { key: "no_anim", name: Translation.tr("No animations"), icon: "motion_photos_off", about: Translation.tr("It appears and closes at once") },
                            { key: "keep_aspect_ratio", name: Translation.tr("Keep its shape"), icon: "aspect_ratio", about: Translation.tr("Resizing keeps its width to height") },
                            { key: "immediate", name: Translation.tr("Allow tearing"), icon: "bolt", about: Translation.tr("Less delay in games, at the cost of the odd torn frame") }
                        ]
                        SelectionGroupButton {
                            id: extra
                            required property var modelData
                            readonly property var on: modelData.on ?? true
                            visible: toggled || (modelData.key === "pin" ? editor.placed // Only floating windows can
                                : modelData.key !== "no_initial_focus" || !["maximize", "fullscreen"].includes(editor.opens))
                            segmented: false
                            horizontalPadding: 13
                            buttonText: modelData.name
                            buttonIcon: modelData.icon
                            toggled: editor.effects[modelData.key] === on
                            onClicked: editor.owner.setEffect(modelData.key, toggled ? undefined : on)
                            StyledToolTip { text: extra.modelData.about }
                        }
                    }
                }
            }
        }
    }

    ConfigChoiceRow {
        text: Translation.tr("Keep the screen awake")
        currentValue: editor.effects.idle_inhibit ?? "none"
        onSelected: newValue => editor.owner.setEffect("idle_inhibit", newValue === "none" ? "" : newValue)
        options: [
            { displayName: Translation.tr("No"), value: "none" },
            { displayName: Translation.tr("While focused"), value: "focus" },
            { displayName: Translation.tr("While fullscreen"), value: "fullscreen" },
            { displayName: Translation.tr("While open"), value: "always" }
        ]
    }

    // ── Patterns, folded ──
    Repeater {
        model: !editor.patterns ? [] : [
            { key: "class", name: Translation.tr("App pattern"), about: Translation.tr("A regular expression for the window class. Adding apps fills it in") },
            { key: "title", name: Translation.tr("Title pattern"), about: Translation.tr("A regular expression, like ^Picture-in-Picture for titles that start that way") },
            { key: "note", name: Translation.tr("Note"), about: Translation.tr("Shown under the rule, so you know why it's there") }
        ]
        SettingRow {
            id: patternRow
            required property var modelData
            readonly property string current: (modelData.key === "note" ? editor.owner.form.note : editor.owner.form.match?.[modelData.key]) ?? ""
            text: modelData.name
            description: modelData.about
            ChipField {
                Layout.preferredWidth: editor.wide ? 400 : 260
                text: patternRow.current
                onTextEdited: {
                    if (patternRow.modelData.key === "note") editor.owner.form = Object.assign({}, editor.owner.form, { note: text });
                    else editor.owner.setMatch(patternRow.modelData.key, text);
                }
            }
        }
    }

    SettingsCard {
        padding: 10
        RowLayout { // Save and the rest
            Layout.fillWidth: true
            spacing: 8
            RippleButtonWithIcon {
                materialIcon: editor.patterns ? "expand_less" : "code"
                mainText: editor.patterns ? Translation.tr("Hide patterns") : Translation.tr("Match by pattern")
                onClicked: editor.patterns = !editor.patterns
            }
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                wrapMode: Text.Wrap
                text: Object.keys(editor.owner.form.match ?? {}).length === 0 ? (editor.byTitle ? Translation.tr("Pick a window first") : Translation.tr("Add an app first"))
                    : !editor.owner.formValid ? Translation.tr("Choose something for it to do")
                    : WindowRules.rules.filter(r => !r.builtin).length > 1 ? Translation.tr("For windows opened after you save. Where two rules clash, the lower one wins")
                    : Translation.tr("For windows opened after you save")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
            RippleButtonWithIcon {
                materialIcon: "close"
                mainText: Translation.tr("Cancel")
                onClicked: editor.owner.editing = -2
            }
            RippleButtonWithIcon {
                visible: editor.openNow > 0 && editor.owner.formValid
                materialIcon: "bolt"
                mainText: Translation.tr("Save and use now")
                onClicked: editor.owner.saveForm(true)
                StyledToolTip { text: editor.openNow === 1 ? Translation.tr("The window that's open changes too") : Translation.tr("The %1 windows that are open change too").arg(editor.openNow) }
            }
            LitButton {
                symbol: "check"
                label: Translation.tr("Save")
                ready: editor.owner.formValid
                onClicked: if (ready) editor.owner.saveForm()
            }
        }
    }
}
