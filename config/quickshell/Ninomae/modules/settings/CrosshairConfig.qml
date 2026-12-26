import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * The crosshair overlay (services/Crosshair.qml in the shell). On the left a big live preview (on dark, light or the
 * wallpaper, at 1×, 3× or 6×, or shown on screen), five styles to start from (a click sets the parts, keeping the
 * colour) and the colour as swatches (the accent, six usual crosshair colours, Custom for any). Beside it the parts
 * (inner lines, outer lines, centre dot, circle, outline), one at a time: a round icon each, filled while the part's on,
 * the picked one's settings under them, or the colour picker while Custom is open. Under both, saved crosshairs (a click
 * on one uses it, the one in use is lit, and after a change to it, it says so with Save to it, Save as new and Undo) and
 * the games it shows in, which the crosshair button under Play on a game's page in the launcher sets too.
 */
ContentPage {
    id: page
    readonly property color soft: Appearance.colors.colWellRowHover
    readonly property color softer: Appearance.colors.colWellRowActive
    readonly property var opts: Config.options.crosshair

    // ── The games it's on for: names and covers from the launcher's list of games (its cache, not a scan) ──
    property var gameInfo: ({}) // id: { name, boxArt }
    property var library: [] // The same list, installed ones first, the last played on top
    readonly property var games: opts.games ?? []
    property bool adding: false
    readonly property var found: { // To add: the first of the list, or those by the name that's typed
        const q = gameSearch.text.trim().toLowerCase();
        return library.filter(g => !games.includes(g.id) && (q ? g.name.toLowerCase().includes(q) : g.gameDir)).slice(0, 8);
    }
    function addGame(id) { opts.games = [...games, id]; }
    FileView {
        path: `${FileUtils.trimFileProtocol(Directories.cache)}/game-launcher/games_cache.json`
        onLoaded: {
            try {
                const info = {};
                const list = JSON.parse(text());
                for (const g of list) info[g.id] = { name: g.name, boxArt: g.boxArt ?? "" };
                page.library = list.sort((a, b) => !!b.gameDir - !!a.gameDir || (b.lastPlayed ?? 0) - (a.lastPlayed ?? 0));
                page.gameInfo = info;
            } catch (e) {}
        }
    }

    // The key that shows or hides it, as it's bound (it goes by the keyboard's layout)
    readonly property var toggleKeys: {
        for (const column of HyprlandKeybinds.keybinds.children ?? [])
            for (const section of column.children ?? [])
                for (const bind of section.keybinds ?? [])
                    if (bind.comment === "Show/hide crosshair") return [...bind.mods, bind.key];
        return [];
    }

    // ── The colour: the accent, the usual crosshair colours, or any (Custom) ──
    readonly property var swatches: ["#59f5bb", "#3fe0ff", "#ff4b5c", "#ffe14b", "#ffffff", "#ff5cf0"]
    readonly property bool customColour: opts.color !== "accent" && !swatches.includes(String(opts.color).toLowerCase())
    property bool pickerOpen: false
    readonly property color shownColour: opts.color === "accent" ? Appearance.colors.colPrimary : opts.color

    // ── Styles: starting points. A click sets the parts (not the colour); one matching what's set is lit ──
    readonly property var styles: [
        { name: Translation.tr("Classic"), set: { lines: true, topLine: true, length: 6, verticalLength: 0, thickness: 2, gap: 3, outerLines: false, dot: false, circle: false } },
        { name: Translation.tr("Dot"), set: { lines: false, outerLines: false, dot: true, dotSize: 3, circle: false } },
        { name: "T", set: { lines: true, topLine: false, length: 6, verticalLength: 0, thickness: 2, gap: 3, outerLines: false, dot: false, circle: false } },
        { name: Translation.tr("Circle"), set: { lines: false, outerLines: false, dot: true, dotSize: 2, circle: true, circleRadius: 8, circleThickness: 1 } },
        { name: Translation.tr("Tight"), set: { lines: true, topLine: true, length: 4, verticalLength: 0, thickness: 2, gap: 1, outerLines: false, dot: true, dotSize: 2, circle: false } }
    ]
    function applyStyle(set) {
        const before = beforeSwap();
        for (const k in set) Config.options.crosshair[k] = set[k];
        offerUndo(before);
    }
    // A style or a saved crosshair takes the place of what was set, maybe never saved: Undo, on the preview, brings that
    // back until something else is changed. After several in a row, what there was before the first
    property var swap: null // { before, preset, after }
    readonly property bool canUndo: swap !== null && sameLook(swap.after)
    function beforeSwap() { return canUndo ? swap : { before: currentLook(), preset: opts.preset }; }
    function offerUndo(was) { swap = sameLook(was.before) ? null : { before: was.before, preset: was.preset, after: currentLook() }; }
    function undoSwap() {
        const was = swap;
        swap = null;
        for (const k of lookKeys) opts[k] = was.before[k];
        opts.preset = was.preset;
    }
    function styleMatches(set) { return Object.keys(set).every(k => page.opts[k] === set[k]); }
    function withStyle(set) { // What the crosshair would be with a style: for its tile's own preview
        const o = {};
        for (const k of Object.keys(page.opts)) o[k] = page.opts[k];
        return Object.assign(o, set);
    }

    // ── Saved crosshairs: each a name and its look (every setting but `games` and these). `preset` is the one last
    // used or saved: a change to what's set shows on it as Changed, with Save to it ──
    readonly property var lookKeys: ["color", "outline", "outlineThickness", "outlineOpacity", "dot", "dotSize", "dotOpacity",
        "lines", "topLine", "length", "verticalLength", "thickness", "gap", "lineOpacity", "outerLines", "outerLength",
        "outerThickness", "outerGap", "outerOpacity", "circle", "circleRadius", "circleThickness", "circleOpacity"]
    readonly property var saved: opts.presets ?? []
    readonly property int lastIndex: saved.findIndex(p => p.name === opts.preset)
    readonly property bool lastChanged: lastIndex >= 0 && !sameLook(saved[lastIndex].look)
    // The one lit as in use: the last one while it's unchanged, else the first that looks the same
    readonly property int inUseIndex: lastIndex >= 0 && !lastChanged ? lastIndex : saved.findIndex(p => sameLook(p.look))
    function currentLook() {
        const look = {};
        for (const k of lookKeys) look[k] = opts[k];
        return look;
    }
    function sameLook(look) { return lookKeys.every(k => look[k] === undefined || look[k] === page.opts[k]); }
    function useSaved(i) {
        const p = saved[i], before = beforeSwap();
        for (const k of lookKeys) if (p.look[k] !== undefined) Config.options.crosshair[k] = p.look[k];
        opts.preset = p.name;
        offerUndo(before);
    }
    function freeName(name, except) { // Unique: "Everyday 2" when there's an Everyday
        const taken = n => saved.some((p, j) => j !== except && p.name === n);
        let free = name, n = 2;
        while (taken(free)) free = `${name} ${n++}`;
        return free;
    }
    function saveNew(name) {
        const free = freeName(name.trim() || Translation.tr("Crosshair %1").arg(saved.length + 1), -1);
        opts.presets = [...saved, { name: free, look: currentLook() }];
        opts.preset = free;
    }
    function saveTo(i) {
        const look = currentLook(), name = saved[i].name;
        opts.presets = saved.map((p, j) => j === i ? { name, look } : p);
        opts.preset = name;
    }
    function renameSaved(i, name) {
        const old = saved[i].name, free = freeName(name.trim() || old, i);
        opts.presets = saved.map((p, j) => j === i ? { name: free, look: p.look } : p);
        if (opts.preset === old) opts.preset = free;
    }
    function removeSaved(i) {
        const name = saved[i].name;
        opts.presets = saved.filter((_, j) => j !== i);
        if (opts.preset === name) opts.preset = "";
    }
    // What a saved one is, under its name: its parts and colour ("Cross + dot · mint")
    readonly property var swatchNames: ({ "#59f5bb": Translation.tr("mint"), "#3fe0ff": Translation.tr("cyan"), "#ff4b5c": Translation.tr("red"),
                                          "#ffe14b": Translation.tr("yellow"), "#ffffff": Translation.tr("white"), "#ff5cf0": Translation.tr("pink") })
    function lookLine(look) {
        const parts = [look.lines ? (look.topLine ? Translation.tr("Cross") : "T") : "", look.outerLines ? Translation.tr("outer lines") : "",
                       look.dot ? Translation.tr("dot") : "", look.circle ? Translation.tr("circle") : ""].filter(p => p);
        const shape = parts.length ? parts.join(" + ") : Translation.tr("Nothing");
        const colour = look.color === "accent" ? Translation.tr("accent") : page.swatchNames[String(look.color).toLowerCase()] ?? String(look.color).toUpperCase();
        return `${shape.charAt(0).toUpperCase()}${shape.slice(1)}  ·  ${colour}`;
    }

    // The part whose settings are shown
    property string openPart: "lines"
    // Settings search: a result in one of the parts shows it (true: it was a part)
    function openSection(title) {
        const part = { [Translation.tr("Outline")]: "outline", [Translation.tr("Inner lines")]: "lines",
                       [Translation.tr("Outer lines")]: "outerLines", [Translation.tr("Centre dot")]: "dot",
                       [Translation.tr("Circle")]: "circle" }[title];
        if (!part) return false;
        page.openPart = part;
        page.pickerOpen = false;
        return true;
    }
    // The preview's backdrop and zoom
    property string backdrop: "dark" // "dark", "light", "wallpaper"
    readonly property string picture: backdrop === "wallpaper" ? Config.wallpaperPath ?? "" : ""
    property int zoom: 3

    // Side by side where there's room, else one under the other
    readonly property bool wide: column.width >= 860
    readonly property int boxHeight: 566 // Both boxes', side by side: the inner lines' settings, the most any part has

    // ── The preview, styles and colour, with the parts beside them, one at a time ──
    GridLayout {
        Layout.fillWidth: true
        columns: page.wide ? 2 : 1
        columnSpacing: 24
        rowSpacing: 14
        ContentSection {
            Layout.preferredWidth: 1
            Layout.fillHeight: false
            Layout.alignment: Qt.AlignTop
            title: Translation.tr("Your crosshair")
            icon: "my_location"
            ColumnLayout {
                id: lookCol
                Layout.fillWidth: true
                Layout.margins: 6
                spacing: 10
                ClippingRectangle { // The preview, drawn as in games and scaled up
                    Layout.fillWidth: true
                    Layout.preferredHeight: page.wide ? page.boxHeight - lookCol.spacing * 3 - 1 - stylesRow.implicitHeight - colourRow.implicitHeight - 12 : 280
                    radius: Appearance.rounding.normal - 7
                    color: page.backdrop === "light" ? "#d9d6de" : "#0e0d12"
                    border.width: page.backdrop === "dark" ? 1 : 0 // An edge: the dark one is near the page's colour
                    border.color: Appearance.colors.colLayer4
                    Image {
                        anchors.fill: parent
                        visible: page.picture !== ""
                        source: page.picture ? "file://" + page.picture : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 900
                        asynchronous: true
                    }
                    CrosshairShape {
                        anchors.centerIn: parent
                        width: implicitWidth; height: implicitHeight
                        scale: page.zoom
                        smooth: false // Whole pixels, scaled up: sharp, as in games
                    }
                    Backing { behind: undoButton }
                    Backing { behind: showButton }
                    Backing { behind: backdropChoice }
                    Backing { behind: zoomChoice }
                    ConfigSelectionArray { // Its backdrop
                        id: backdropChoice
                        anchors { left: parent.left; bottom: parent.bottom; margins: 10 }
                        Layout.fillWidth: false
                        currentValue: page.backdrop
                        options: [{ displayName: Translation.tr("Dark"), value: "dark" }, { displayName: Translation.tr("Light"), value: "light" },
                            { displayName: Translation.tr("Wallpaper"), value: "wallpaper" }]
                        onSelected: v => page.backdrop = v
                    }
                    ConfigSelectionArray { // How big
                        id: zoomChoice
                        anchors { right: parent.right; bottom: parent.bottom; margins: 10 }
                        Layout.fillWidth: false
                        currentValue: page.zoom
                        options: [{ displayName: "1×", value: 1 }, { displayName: "3×", value: 3 }, { displayName: "6×", value: 6 }]
                        onSelected: v => page.zoom = v
                    }
                    CapsuleAction { // What there was before a style or a saved one
                        id: undoButton
                        anchors { left: parent.left; top: parent.top; margins: 10 }
                        visible: page.canUndo
                        symbol: "undo"; label: Translation.tr("Undo")
                        onClicked: page.undoSwap()
                    }
                    CapsuleAction { // For 3 s, over everything
                        id: showButton
                        anchors { right: parent.right; top: parent.top; margins: 10 }
                        symbol: "visibility"; label: Translation.tr("Show on screen")
                        onClicked: Quickshell.execDetached(["qs", "-c", "Ninomae", "ipc", "call", "crosshair", "test"])
                    }
                }
                RowLayout { // Styles: a tile each, its own preview and name
                    id: stylesRow
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: page.styles
                        RippleButton {
                            id: styleTile
                            required property var modelData
                            required property int index
                            readonly property bool active: page.styleMatches(modelData.set)
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: 84
                            padding: 0
                            buttonRadius: Appearance.rounding.inWell
                            colBackground: active ? Appearance.colors.colLayer3Accent : ColorUtils.transparentize(page.soft, 1)
                            colBackgroundHover: active ? Appearance.colors.colLayer3AccentHover : page.glass ? page.softer : Appearance.colors.colLayer3Hover
                            colRipple: page.glass ? page.softer : Appearance.colors.colLayer3Active
                            onClicked: page.applyStyle(modelData.set)
                            Rectangle { // The one in use: an accent rim, as a chosen choice's
                                anchors { fill: parent; margins: 2 }
                                visible: styleTile.active
                                radius: Appearance.rounding.inWell - 2
                                color: "transparent"
                                border { width: 1.5; color: Appearance.colors.colPrimary }
                            }
                            contentItem: Item {
                                Item { // Its look at 2×, in the space over the name
                                    anchors { left: parent.left; right: parent.right; top: parent.top; bottom: styleName.top }
                                    clip: true
                                    CrosshairShape {
                                        anchors.centerIn: parent
                                        width: implicitWidth; height: implicitHeight
                                        opts: page.withStyle(styleTile.modelData.set)
                                        scale: 2
                                        smooth: false
                                    }
                                }
                                StyledText {
                                    id: styleName
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                                    text: styleTile.modelData.name
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: styleTile.active ? Font.DemiBold : Font.Normal
                                    color: styleTile.active ? Appearance.colors.colPrimary : page.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                                }
                            }
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; Layout.leftMargin: 4; Layout.rightMargin: 4; implicitHeight: 1; color: Appearance.colors.colWellHairline }
                RowLayout { // Colour: swatches, then Custom
                    id: colourRow
                    Layout.fillWidth: true
                    Layout.leftMargin: 4; Layout.rightMargin: 2
                    spacing: 5
                    Swatch { // The accent: follows the wallpaper
                        fill: Appearance.colors.colPrimary
                        picked: page.opts.color === "accent"
                        glyph: "wallpaper"
                        tip: Translation.tr("Accent colour · follows the wallpaper")
                        onClicked: { page.opts.color = "accent"; page.pickerOpen = false; }
                    }
                    Repeater {
                        model: page.swatches
                        Swatch {
                            required property string modelData
                            fill: modelData
                            picked: String(page.opts.color).toLowerCase() === modelData
                            onClicked: { page.opts.color = modelData; page.pickerOpen = false; }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Item { // Any colour: the picker, in the parts' place. Tinted while it's in use, ringed while it's open
                        readonly property bool on: page.pickerOpen || page.customColour
                        implicitWidth: customRow.implicitWidth + 22
                        implicitHeight: 30
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: parent.on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(customHover.hovered ? 0.11 : 0.07)
                            border { width: page.pickerOpen ? 1.5 : 0; color: Appearance.colors.colPrimary }
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                        Row {
                            id: customRow
                            anchors.centerIn: parent
                            spacing: 6
                            Rectangle { // The custom colour, or every colour while there's none
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14; height: 14; radius: 7
                                color: page.shownColour
                                gradient: page.customColour ? null : rainbow
                                Gradient {
                                    id: rainbow
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: "#ff4b5c" }
                                    GradientStop { position: 0.5; color: "#ffe14b" }
                                    GradientStop { position: 1; color: "#3fe0ff" }
                                }
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Translation.tr("Custom")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: parent.parent.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                            }
                        }
                        HoverHandler { id: customHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: page.pickerOpen = !page.pickerOpen }
                    }
                }
            }
        }
        ContentSection {
            Layout.preferredWidth: 1
            Layout.fillHeight: false
            Layout.alignment: Qt.AlignTop
            title: Translation.tr("Parts")
            icon: "category"
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: page.wide ? page.boxHeight : implicitHeight
                spacing: 14
                RowLayout { // Which part: its icon, filled while the part's on, ringed while its settings are the ones below
                    Layout.fillWidth: true
                    Layout.margins: 6
                    Layout.topMargin: 12
                    Layout.bottomMargin: 0
                    spacing: 0
                    PartButton { part: "lines"; symbol: "add"; name: Translation.tr("Inner lines") }
                    PartButton { part: "outerLines"; symbol: "open_with"; name: Translation.tr("Outer lines") }
                    PartButton { part: "dot"; symbol: "fiber_manual_record"; name: Translation.tr("Centre dot") }
                    PartButton { part: "circle"; symbol: "radio_button_unchecked"; name: Translation.tr("Circle") }
                    PartButton { part: "outline"; symbol: "border_outer"; name: Translation.tr("Outline") }
                }
                PartSettings {
                    part: "lines"; title: Translation.tr("Inner lines")
                    description: Translation.tr("The cross in the middle")
                    Num { key: "length"; text: Translation.tr("Length"); from: 1; to: 30 }
                    Num { key: "verticalLength"; text: Translation.tr("Vertical length"); zeroText: Translation.tr("Same"); from: 0; to: 30 }
                    Num { key: "thickness"; text: Translation.tr("Thickness"); from: 1; to: 10 }
                    Num { key: "gap"; text: Translation.tr("Gap from the centre"); from: 0; to: 30 }
                    OpacityNum { key: "lineOpacity" }
                    PartSwitch { key: "topLine"; text: Translation.tr("Top line"); note: Translation.tr("Off makes a T shape") }
                }
                PartSettings {
                    part: "outerLines"; title: Translation.tr("Outer lines")
                    description: Translation.tr("A second set, further out")
                    Num { key: "outerLength"; text: Translation.tr("Length"); from: 1; to: 30 }
                    Num { key: "outerThickness"; text: Translation.tr("Thickness"); from: 1; to: 10 }
                    Num { key: "outerGap"; text: Translation.tr("Gap from the centre"); from: 0; to: 40 }
                    OpacityNum { key: "outerOpacity" }
                    PartSwitch { // Also here when the inner lines are off: it shapes these too
                        visible: !page.opts.lines
                        key: "topLine"; text: Translation.tr("Top line"); note: Translation.tr("Off makes a T shape")
                    }
                }
                PartSettings {
                    part: "dot"; title: Translation.tr("Centre dot")
                    description: Translation.tr("In the very middle")
                    Num { key: "dotSize"; text: Translation.tr("Size"); from: 1; to: 10 }
                    OpacityNum { key: "dotOpacity" }
                }
                PartSettings {
                    part: "circle"; title: Translation.tr("Circle")
                    description: Translation.tr("A ring round the centre")
                    Num { key: "circleRadius"; text: Translation.tr("Size"); from: 3; to: 40 }
                    Num { key: "circleThickness"; text: Translation.tr("Thickness"); from: 1; to: 6 }
                    OpacityNum { key: "circleOpacity" }
                }
                PartSettings {
                    part: "outline"; title: Translation.tr("Outline")
                    description: Translation.tr("A dark edge round every part, to stand out on anything")
                    Num { key: "outlineThickness"; text: Translation.tr("Thickness"); from: 1; to: 4 }
                    OpacityNum { key: "outlineOpacity" }
                }
                ColumnLayout { // Any colour, while Custom is open
                    visible: page.pickerOpen
                    Layout.fillWidth: true
                    Layout.leftMargin: 14; Layout.rightMargin: 14; Layout.bottomMargin: 12
                    spacing: 14
                    PartHead { title: Translation.tr("Custom colour"); description: Translation.tr("For every part") }
                    ColorPicker {
                        Layout.fillWidth: true
                        color: page.shownColour
                        onEdited: c => page.opts.color = c.toString()
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }

    ContentSection {
        title: Translation.tr("Saved crosshairs")
        icon: "bookmarks"
        Repeater {
            model: page.saved
            SavedRow {
                required property var modelData
                required property int index
                preset: modelData
                row: index
            }
        }
        SaveNewRow { id: saveNewRow }
    }

    // ── The games it's on for: ✕ turns one off, Add a game finds another ──
    ContentSection {
        title: Translation.tr("Shows in")
        icon: "sports_esports"
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 12; Layout.rightMargin: 12; Layout.topMargin: 8; Layout.bottomMargin: 8
            spacing: 12
            Flow {
                Layout.fillWidth: true
                visible: page.games.length > 0
                spacing: 8
                Repeater {
                    model: page.games
                    GameChip {
                        required property string modelData
                        gameId: modelData
                        on: true
                    }
                }
            }
            StyledText {
                visible: page.games.length === 0
                Layout.fillWidth: true
                Layout.leftMargin: 4
                wrapMode: Text.Wrap
                text: Translation.tr("Not on for any game yet")
                color: Appearance.colors.colSubtextGlass
            }
            RippleButtonWithIcon {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 3
                materialIcon: page.adding ? "check" : "add"
                mainText: page.adding ? Translation.tr("Done") : Translation.tr("Add a game")
                onClicked: page.adding = !page.adding
            }
        }
        ColumnLayout { // Add a game: the last played ones, or what's typed
            visible: page.adding
            Layout.fillWidth: true
            Layout.leftMargin: 12; Layout.rightMargin: 12; Layout.topMargin: 10; Layout.bottomMargin: 12
            spacing: 10
            ChipField {
                id: gameSearch
                Layout.fillWidth: true
                well: true
                pencil: false
                icon: "search"
                placeholderText: Translation.tr("Search your games")
                onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                onAccepted: if (page.found.length > 0 && text.trim() !== "") { page.addGame(page.found[0].id); text = ""; }
                Keys.onEscapePressed: page.adding = false
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: page.found
                    GameChip {
                        required property var modelData
                        gameId: modelData.id
                    }
                }
                StyledText {
                    visible: page.found.length === 0
                    height: 44
                    verticalAlignment: Text.AlignVCenter
                    text: Translation.tr("No game by that name")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
        SettingRow {
            text: Translation.tr("Show or hide it by hand")
            visible: page.toggleKeys.length > 0
            description: Translation.tr("In any game, until you close it")
            Row {
                spacing: 4
                Repeater {
                    model: page.toggleKeys
                    KeyChip { required property string modelData; key: modelData }
                }
            }
        }
    }

    // Behind the preview's glass buttons, so they read on a light or busy backdrop
    component Backing: Rectangle {
        required property Item behind
        anchors.fill: behind
        visible: behind.visible && page.backdrop !== "dark"
        radius: height / 2
        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
    }

    // A number in an open part: its name above, the joined capsule slider and figure under
    // it, so names never wrap
    component Num: ColumnLayout {
        id: sn
        required property string key
        property string text
        property string zeroText: ""
        property string suffix: "px"
        property real from: 0
        property real to: 10
        property real stepSize: 1
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        spacing: 7
        StyledText { Layout.leftMargin: 4; text: sn.text; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
        CapsuleSlider {
            zeroText: sn.zeroText
            level: page.opts[sn.key]
            from: sn.from; to: sn.to; stepSize: sn.stepSize; unit: sn.suffix
            onMoved: v => page.opts[sn.key] = v
            onAccepted: f => page.opts[sn.key] = f
        }
    }
    component OpacityNum: Num { text: Translation.tr("Opacity"); suffix: "%"; from: 10; to: 100; stepSize: 10 }
    // A switch in an open part: its name and note, the switch at the end
    component PartSwitch: RowLayout {
        property string text; property string note; property string key
        Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.minimumWidth: 0
        spacing: 10
        ColumnLayout {
            Layout.fillWidth: true; Layout.leftMargin: 4
            spacing: 1
            StyledText { text: parent.parent.text; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
            StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.parent.note; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtextGlass }
        }
        StyledSwitch { checked: page.opts[parent.key]; onClicked: page.opts[parent.key] = !page.opts[parent.key] }
    }

    // A part's button: a round icon, its name under it
    component PartButton: Item {
        id: partButton
        required property string part
        required property string symbol
        required property string name
        readonly property bool on: page.opts[part] ?? false
        readonly property bool current: page.openPart === part && !page.pickerOpen
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 74
        Rectangle { // The ring, a gap inside it
            anchors.horizontalCenter: parent.horizontalCenter
            width: 50; height: 50; radius: 25
            color: "transparent"
            border { width: 2; color: partButton.current ? Appearance.colors.colPrimary : "transparent" }
            Rectangle {
                anchors { fill: parent; margins: 5 }
                radius: width / 2
                color: partButton.on ? Appearance.colors.colPrimary : Appearance.ink(partHover.hovered ? 0.15 : 0.09)
                Behavior on color { ColorAnimation { duration: 120 } }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: partButton.symbol
                    iconSize: 20
                    fill: partButton.on ? 1 : 0
                    color: partButton.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
            }
        }
        StyledText {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            text: partButton.name
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: partButton.current ? Font.DemiBold : Font.Normal
            color: partButton.current ? Appearance.colors.colPrimary : partHover.hovered ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtextGlass
        }
        HoverHandler { id: partHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: { page.openPart = partButton.part; page.pickerOpen = false; } }
    }
    // What the box shows: its name and what it is, and its switch at the end
    component PartHead: RowLayout {
        id: partHead
        property string title
        property string description
        Layout.fillWidth: true
        Layout.leftMargin: 4
        spacing: 10
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            StyledText { Layout.fillWidth: true; text: partHead.title; font.weight: Font.DemiBold; color: Appearance.colors.colOnLayer1 }
            StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: partHead.description; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtextGlass }
        }
    }
    // The settings of the part that's picked: its switch, then its own (Num, OpacityNum, PartSwitch), faded while it's off
    component PartSettings: ColumnLayout {
        id: partSettings
        required property string part
        property string title
        property string description
        default property alias settings: rows.data
        readonly property bool on: page.opts[part] ?? false
        visible: page.openPart === part && !page.pickerOpen
        Layout.fillWidth: true
        Layout.leftMargin: 14; Layout.rightMargin: 14; Layout.bottomMargin: 12
        spacing: 14
        PartHead {
            title: partSettings.title
            description: partSettings.description
            StyledSwitch { checked: partSettings.on; onClicked: Config.options.crosshair[partSettings.part] = !partSettings.on }
        }
        ColumnLayout {
            id: rows
            Layout.fillWidth: true
            enabled: partSettings.on
            opacity: enabled ? 1 : Appearance.fadeOff
            Behavior on opacity { NumberAnimation { duration: 120 } }
            spacing: 12
        }
    }

    // A game: its cover, name and, `on` for it, ✕ to turn it off, else + (or a click anywhere) to add it. Names and covers
    // from the launcher's list
    component GameChip: Item {
        id: gameChip
        required property string gameId
        property bool on: false
        readonly property var game: page.gameInfo[gameId] ?? null
        implicitWidth: gameRow.implicitWidth + 18
        implicitHeight: 44
        Rectangle { anchors.fill: parent; radius: 12; color: Appearance.ink(!gameChip.on && removeArea.containsMouse ? 0.12 : 0.07) }
        Row {
            id: gameRow
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Rectangle { // Its cover
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 33
                radius: 4
                clip: true
                color: Appearance.ink(0.1)
                Image {
                    anchors.fill: parent
                    source: gameChip.game?.boxArt ? "file://" + gameChip.game.boxArt : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 66
                    asynchronous: true
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: gameChip.game?.name ?? gameChip.gameId
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
            }
            Item { // Turn it off for this game, or on
                anchors.verticalCenter: parent.verticalCenter
                width: 26; height: 26
                Rectangle { anchors.fill: parent; radius: width / 2; color: Appearance.ink(gameChip.on && removeArea.containsMouse ? 0.12 : 0) }
                MaterialSymbol { anchors.centerIn: parent; text: gameChip.on ? "close" : "add"; iconSize: 15; color: removeArea.containsMouse ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext }
                StyledToolTip { text: Translation.tr("Turn it off for this game"); extraVisibleCondition: gameChip.on && removeArea.containsMouse }
            }
        }
        MouseArea { // The ✕, or all of one to add
            id: removeArea
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: gameChip.on ? 38 : parent.width
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: gameChip.on ? page.opts.games = page.games.filter(id => id !== gameChip.gameId) : page.addGame(gameChip.gameId)
        }
    }

    // A colour to pick, round: ringed (with a gap) while it's the one in use
    component Swatch: RippleButton {
        id: swatch
        property color fill
        property bool picked: false
        property string glyph: ""
        property string tip: ""
        implicitWidth: 32; implicitHeight: 32
        padding: 0
        buttonRadius: height / 2
        colBackground: fill
        colBackgroundHover: fill
        colRipple: ColorUtils.transparentize("black", 0.7)
        contentItem: Item {
            Rectangle { // The ring, in the page's text colour, a gap of the card's inside it
                anchors.fill: parent
                visible: swatch.picked
                radius: height / 2
                color: "transparent"
                border { width: 2; color: Appearance.colors.colOnLayer0 }
                Rectangle {
                    anchors { fill: parent; margins: 2 }
                    radius: height / 2
                    color: "transparent"
                    border { width: 2; color: page.glass ? Appearance.colors.colLayer0 : Appearance.colors.colLayer3 }
                }
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: swatch.glyph !== ""
                text: swatch.glyph
                iconSize: 16
                color: Appearance.colors.colOnPrimary
            }
        }
        StyledToolTip { text: swatch.tip; extraVisibleCondition: swatch.tip !== "" }
    }

    // ── Saved crosshairs' rows ──
    // A look in a small dark squircle, at 2× (1× for a big one, which wouldn't fit)
    component LookSquircle: Rectangle {
        property var look
        implicitWidth: 40; implicitHeight: 40
        radius: Appearance.rounding.small
        color: "#0e0d12"
        clip: true
        CrosshairShape { anchors.centerIn: parent; width: implicitWidth; height: implicitHeight; opts: parent.look; scale: implicitWidth * 2 > 38 ? 1 : 2; smooth: false }
    }
    // A round icon button, named on hover
    component IconAction: RippleButton {
        id: iconAction
        property string symbol
        property string tip
        implicitWidth: 32; implicitHeight: 32
        buttonRadius: 16
        colBackground: "transparent"
        colBackgroundHover: page.glass ? page.softer : Appearance.colors.colLayer3Hover
        contentItem: MaterialSymbol { anchors.centerIn: parent; text: iconAction.symbol; iconSize: 18; color: Appearance.colors.colOnLayer3 }
        StyledToolTip { text: iconAction.tip }
    }
    // A capsule button, as the settings' (glass, the icon in the accent); `lit` fills it for the one that does the
    // thing (the accent, or red to delete)
    component CapsuleAction: RippleButton {
        id: capsule
        property string symbol
        property string label
        property bool lit: false
        property color tint: Appearance.colors.colPrimary
        readonly property color inkOnTint: tint === Appearance.colors.colError ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
        implicitHeight: 34
        implicitWidth: capsuleRow.implicitWidth + 28
        buttonRadius: height / 2
        colBackground: lit ? tint : Appearance.ink(0.04)
        colBackgroundHover: lit ? ColorUtils.mix(tint, Appearance.colors.colOnLayer1, 0.88) : Appearance.ink(0.09)
        colRipple: lit ? ColorUtils.mix(tint, Appearance.colors.colOnLayer1, 0.75) : Appearance.colors.colWellRowActive
        GlassFinish { visible: !capsule.lit; radius: capsule.buttonRadius; hovered: capsule.hovered }
        contentItem: Row {
            id: capsuleRow
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: capsule.symbol; iconSize: 17; color: capsule.lit ? capsule.inkOnTint : Appearance.colors.colPrimary }
            StyledText { anchors.verticalCenter: parent.verticalCenter; text: capsule.label; font.pixelSize: Appearance.font.pixelSize.small; font.weight: capsule.lit ? Font.DemiBold : Font.Normal; color: capsule.lit ? capsule.inkOnTint : Appearance.colors.colOnLayer1 }
        }
    }
    component NameField: TextField {
        Layout.fillWidth: true
        implicitHeight: 34
        leftPadding: 14; rightPadding: 14
        background: Rectangle {
            radius: 17
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.93)
            border { width: 1; color: Appearance.colors.colPrimary }
        }
        color: Appearance.colors.colOnLayer1
        placeholderTextColor: Appearance.colors.colSubtext
        font.family: Appearance.font.family.main
        font.pixelSize: Appearance.font.pixelSize.small
        selectionColor: Appearance.colors.colSecondaryContainer
        function begin(name) { text = name; forceActiveFocus(); selectAll(); } // Opened: the name, ready to type over
    }
    // A saved crosshair: a click uses it. Rename and delete show bright on the one pointed at or in use. The one in use
    // is lit; after a change to the last one used it says Changed, with Save to it, Save as new and Undo under it
    component SavedRow: Item {
        id: savedRow
        property var preset
        property int row
        property string mode: "" // "rename", "delete": asking
        onModeChanged: if (mode === "rename") renameField.begin(preset.name)
        readonly property bool inUse: page.inUseIndex === row
        readonly property bool changed: page.lastChanged && page.lastIndex === row
        readonly property bool bright: inUse || changed || rowButton.hovered || mode !== ""
        Layout.fillWidth: true
        implicitHeight: 64 + (changed && mode === "" ? 46 : 0)
        RippleButton { // Flat on the card (its hairlines part the rows); in use or changed, the soft wash
            id: rowButton
            anchors { fill: parent; topMargin: 2; bottomMargin: 2 }
            buttonRadius: Appearance.rounding.inWell
            colBackground: savedRow.inUse || savedRow.changed ? page.soft : "transparent"
            colBackgroundHover: page.soft
            colRipple: page.softer
            enabled: savedRow.mode === ""
            onClicked: page.useSaved(savedRow.row)
        }
        RowLayout {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 12 }
            height: 64
            spacing: 12
            LookSquircle { look: savedRow.preset.look }
            ColumnLayout { // Its name and what it is
                visible: savedRow.mode !== "rename"
                Layout.fillWidth: true
                spacing: 1
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    StyledText {
                        Layout.maximumWidth: 280 // A long name ends in … rather than pushing the chip off
                        elide: Text.ElideRight
                        text: savedRow.mode === "delete" ? Translation.tr("Delete %1?").arg(savedRow.preset.name) : savedRow.preset.name
                        font.weight: Font.DemiBold
                        color: savedRow.mode === "delete" ? Appearance.colors.colError
                            : savedRow.inUse || savedRow.changed ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
                    }
                    Chip { visible: savedRow.changed && savedRow.mode === ""; text: Translation.tr("Changed") }
                    Item { Layout.fillWidth: true }
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: page.lookLine(savedRow.preset.look)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: page.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                }
            }
            NameField { // Renaming
                id: renameField
                visible: savedRow.mode === "rename"
                onAccepted: { page.renameSaved(savedRow.row, text); savedRow.mode = ""; }
                Keys.onEscapePressed: savedRow.mode = ""
            }
            Chip { visible: savedRow.inUse && savedRow.mode === ""; symbol: "check_circle"; text: Translation.tr("In use") }
            // What to do: rename and delete, or the question's answers
            IconAction {
                visible: savedRow.mode === ""
                opacity: savedRow.bright ? 1 : 0.35
                symbol: "edit"; tip: Translation.tr("Rename")
                onClicked: savedRow.mode = "rename"
            }
            IconAction {
                visible: savedRow.mode === ""
                opacity: savedRow.bright ? 1 : 0.35
                symbol: "delete"; tip: Translation.tr("Delete")
                onClicked: savedRow.mode = "delete"
            }
            CapsuleAction {
                visible: savedRow.mode === "rename"
                symbol: "check"; label: Translation.tr("Rename"); lit: true
                onClicked: { page.renameSaved(savedRow.row, renameField.text); savedRow.mode = ""; }
            }
            CapsuleAction {
                visible: savedRow.mode === "delete"
                symbol: "delete"; label: Translation.tr("Delete"); lit: true; tint: Appearance.colors.colError
                onClicked: { savedRow.mode = ""; page.removeSaved(savedRow.row); }
            }
            CapsuleAction {
                visible: savedRow.mode !== ""
                symbol: "close"; label: savedRow.mode === "delete" ? Translation.tr("Keep") : Translation.tr("Cancel")
                onClicked: savedRow.mode = ""
            }
        }
        Row { // Changed: keep it, as this one or a new one, or go back
            visible: savedRow.changed && savedRow.mode === ""
            anchors { left: parent.left; bottom: parent.bottom; leftMargin: 12 + 40 + 12; bottomMargin: 14 }
            spacing: 6
            CapsuleAction { symbol: "save"; label: Translation.tr("Save to %1").arg(savedRow.preset.name); lit: true; onClicked: page.saveTo(savedRow.row) }
            CapsuleAction { symbol: "bookmark_add"; label: Translation.tr("Save as new"); onClicked: saveNewRow.naming = true }
            CapsuleAction { symbol: "undo"; label: Translation.tr("Undo"); onClicked: page.useSaved(savedRow.row) }
        }
    }
    component Chip: Item { // A small glass chip, as the rest of Settings' (a check before In use)
        property alias text: chipText.text
        property string symbol: ""
        implicitWidth: chipRowItems.implicitWidth + 20; implicitHeight: 26
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Appearance.ink(0.05)
            GlassFinish { radius: parent.radius }
        }
        Row {
            id: chipRowItems
            anchors.centerIn: parent
            spacing: 4
            MaterialSymbol { visible: parent.parent.symbol !== ""; anchors.verticalCenter: parent.verticalCenter; text: parent.parent.symbol; fill: 1; iconSize: 14; color: Appearance.colors.colPrimary }
            StyledText { id: chipText; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: Font.DemiBold; color: Appearance.colors.colOnLayer1 }
        }
    }
    // The last row: save what's set as a new one, under a name
    component SaveNewRow: Item {
        id: newRowItem
        Layout.fillWidth: true
        implicitHeight: 60
        property bool naming: false
        onNamingChanged: if (naming) nameField.begin(Translation.tr("Crosshair %1").arg(page.saved.length + 1))
        function save() { page.saveNew(nameField.text); naming = false; }
        RippleButtonWithIcon { // The settings' capsule
            visible: !newRowItem.naming
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
            materialIcon: "bookmark_add"
            mainText: page.saved.length > 0 ? Translation.tr("Save as a new crosshair") : Translation.tr("Save this crosshair, to come back to")
            onClicked: newRowItem.naming = true
        }
        RowLayout {
            visible: newRowItem.naming
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 8
            MaterialSymbol { text: "bookmark_add"; iconSize: 20; color: Appearance.colors.colPrimary }
            NameField {
                id: nameField
                onAccepted: newRowItem.save()
                Keys.onEscapePressed: newRowItem.naming = false
            }
            CapsuleAction { symbol: "bookmark_add"; label: Translation.tr("Save"); lit: true; onClicked: newRowItem.save() }
            CapsuleAction { symbol: "close"; label: Translation.tr("Cancel"); onClicked: newRowItem.naming = false }
        }
    }
}