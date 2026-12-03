import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * The crosshair overlay (services/Crosshair.qml in the shell). On the left, fixed: a big live preview (on dark,
 * light or the wallpaper, at 1×, 3× or 6×), five styles to start from (a click sets the parts, keeping the
 * colour), the colour as swatches (the accent, six usual crosshair colours, Custom for the full picker) and
 * Show on screen. On the right, scrolling: the full picker while Custom is open, then the parts (outline,
 * inner lines, outer lines, centre dot, circle) as joined rows, each with its switch and what it's set to; the
 * open one shows its settings, two to a row. Under them, saved crosshairs: a click on one uses it, the one in use
 * is lit, and after a change to it, it says so with Save to it, Save as new and Undo. Which games it shows in is set
 * per game, with the crosshair button under Play on a game's page in the launcher.
 */
Item {
    id: page
    // Settings' glass: soft cards on the glass, the parts as rows in a titled well
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    readonly property color soft: Appearance.colors.colWellRowHover
    readonly property color softer: Appearance.colors.colWellRowActive
    readonly property var opts: Config.options.crosshair

    // A number setting: `key` in the crosshair config, in pixels as drawn in games. Two to a row in a part
    component Num: ConfigSpinBox {
        required property string key
        option: "crosshair." + key
        suffix: "px"
        stepSize: 1
        verticalPadding: 10
        Layout.fillWidth: true
        Layout.preferredWidth: 1 // Even columns
        Layout.minimumWidth: 0 // The grid shares the room out: the name and slider fit what they get
        controlWidth: Math.min(260, Math.round(width / 2)) // The name keeps at least half, so it wraps at words
    }
    component OpacityNum: Num {
        text: Translation.tr("Opacity")
        suffix: "%"
        from: 10; to: 100; stepSize: 10
    }

    // ── The games it's on for: names and covers from the launcher's list of games (its cache, not a scan) ──
    property var gameInfo: ({}) // id: { name, boxArt }
    FileView {
        path: `${FileUtils.trimFileProtocol(Directories.cache)}/game-launcher/games_cache.json`
        onLoaded: {
            try {
                const info = {};
                for (const g of JSON.parse(text())) info[g.id] = { name: g.name, boxArt: g.boxArt ?? "" };
                page.gameInfo = info;
            } catch (e) {}
        }
    }

    // ── The colour: the accent, the usual crosshair colours, or any (Custom) ──
    readonly property var swatches: ["#59f5bb", "#3fe0ff", "#ff4b5c", "#ffe14b", "#ffffff", "#ff5cf0"]
    readonly property bool customColour: opts.color !== "accent" && !swatches.includes(String(opts.color).toLowerCase())
    property bool pickerOpen: customColour
    readonly property color shownColour: opts.color === "accent" ? Appearance.colors.colPrimary : opts.color

    // ── Styles: starting points. A click sets the parts (not the colour); one matching what's set is lit ──
    readonly property var styles: [
        { name: Translation.tr("Classic"), set: { lines: true, topLine: true, length: 6, verticalLength: 0, thickness: 2, gap: 3, outerLines: false, dot: false, circle: false } },
        { name: Translation.tr("Dot"), set: { lines: false, outerLines: false, dot: true, dotSize: 3, circle: false } },
        { name: "T", set: { lines: true, topLine: false, length: 6, verticalLength: 0, thickness: 2, gap: 3, outerLines: false, dot: false, circle: false } },
        { name: Translation.tr("Circle"), set: { lines: false, outerLines: false, dot: true, dotSize: 2, circle: true, circleRadius: 8, circleThickness: 1 } },
        { name: Translation.tr("Tight"), set: { lines: true, topLine: true, length: 4, verticalLength: 0, thickness: 2, gap: 1, outerLines: false, dot: true, dotSize: 2, circle: false } }
    ]
    function applyStyle(set) { for (const k in set) Config.options.crosshair[k] = set[k]; }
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
        const p = saved[i];
        for (const k of lookKeys) if (p.look[k] !== undefined) Config.options.crosshair[k] = p.look[k];
        opts.preset = p.name;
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

    // The part whose settings are open
    property string openPart: "lines"
    // Settings search: a result in one of the parts opens it (true: it was a part)
    function openSection(title) {
        const part = { [Translation.tr("Outline")]: "outline", [Translation.tr("Inner lines")]: "lines",
                       [Translation.tr("Outer lines")]: "outerLines", [Translation.tr("Centre dot")]: "dot",
                       [Translation.tr("Circle")]: "circle" }[title];
        if (!part) return false;
        page.openPart = part;
        return true;
    }
    // The preview's backdrop and zoom
    property string backdrop: "dark"
    property int zoom: 3

    // Each part's line: what it's set to, or Off
    function partLine(part) {
        const o = page.opts;
        const on = part === "outline" ? o.outline : part === "lines" ? o.lines : part === "outerLines" ? o.outerLines : part === "dot" ? o.dot : o.circle;
        if (!on) return Translation.tr("Off");
        return part === "outline" ? `${o.outlineThickness} px  ·  ${o.outlineOpacity}%`
            : part === "lines" ? Translation.tr("%1 px  ·  gap %2").arg(o.length).arg(o.gap) + (o.topLine ? "" : "  ·  T")
            : part === "outerLines" ? Translation.tr("%1 px  ·  gap %2").arg(o.outerLength).arg(o.outerGap)
            : part === "dot" ? `${o.dotSize} px`
            : `${o.circleRadius} px`;
    }

    // The same width as the other pages' cards (ContentPage's maxWidth), centred under the header
    RowLayout {
        id: columns
        anchors { top: parent.top; bottom: parent.bottom; topMargin: 20 }
        width: Math.min(parent.width - 40, 1260)
        x: (parent.width - width) / 2
        spacing: 24

        // ── Left: the preview, styles, colour, show on screen ──
        ColumnLayout {
            Layout.fillWidth: false // A layout fills by default: the parts get the room
            // 440, down to 300 in a narrow (tiled) window, so the parts keep 440 for their labels
            Layout.preferredWidth: Math.max(300, Math.min(440, columns.width - columns.spacing - 440))
            Layout.fillHeight: true
            spacing: 8

            Rectangle { // The preview, drawn as in games and scaled up
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(width * 0.8, 360)
                radius: Appearance.rounding.normal
                color: page.backdrop === "light" ? "#d9d6de" : "#0e0d12"
                border.width: page.backdrop === "dark" ? 1 : 0 // An edge: the dark one is near the page's colour
                border.color: Appearance.colors.colLayer4
                clip: true
                Image {
                    anchors.fill: parent
                    visible: page.backdrop === "wallpaper"
                    source: page.backdrop === "wallpaper" && Config.wallpaperPath ? "file://" + Config.wallpaperPath : ""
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
                ConfigSelectionArray { // Its backdrop
                    anchors { left: parent.left; bottom: parent.bottom; margins: 10 }
                    Layout.fillWidth: false
                    currentValue: page.backdrop
                    options: [{ displayName: Translation.tr("Dark"), value: "dark" }, { displayName: Translation.tr("Light"), value: "light" },
                              { displayName: Translation.tr("Wallpaper"), value: "wallpaper" }]
                    onSelected: v => page.backdrop = v
                }
                ConfigSelectionArray { // How big
                    anchors { right: parent.right; bottom: parent.bottom; margins: 10 }
                    Layout.fillWidth: false
                    currentValue: page.zoom
                    options: [{ displayName: "1×", value: 1 }, { displayName: "3×", value: 3 }, { displayName: "6×", value: 6 }]
                    onSelected: v => page.zoom = v
                }
            }

            RowLayout { // Styles: a tile each, its own preview and name
                Layout.fillWidth: true
                spacing: 3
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
                        buttonRadiusTopLeft: index === 0 ? Appearance.rounding.small : Appearance.rounding.joined
                        buttonRadiusBottomLeft: buttonRadiusTopLeft
                        buttonRadiusTopRight: index === page.styles.length - 1 ? Appearance.rounding.small : Appearance.rounding.joined
                        buttonRadiusBottomRight: buttonRadiusTopRight
                        colBackground: active ? Appearance.colors.colLayer3Accent : page.glass ? page.soft : Appearance.colors.colLayer3
                        colBackgroundHover: active ? Appearance.colors.colLayer3AccentHover : page.glass ? page.softer : Appearance.colors.colLayer3Hover
                        colRipple: page.glass ? page.softer : Appearance.colors.colLayer3Active
                        onClicked: page.applyStyle(modelData.set)
                        Rectangle { // The one in use: an accent rim, as a chosen choice's
                            anchors { fill: parent; margins: 2 }
                            visible: styleTile.active
                            radius: Appearance.rounding.small - 2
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

            Rectangle { // Colour: swatches, then Custom
                Layout.fillWidth: true
                implicitHeight: 54
                radius: Appearance.rounding.small
                color: page.glass ? page.soft : Appearance.colors.colLayer3
                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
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
                    Item { // Any colour: the picker, over the parts. A lit chip, brighter while it's open or in use
                        readonly property bool on: page.pickerOpen || page.customColour
                        implicitWidth: customRow.implicitWidth + 22
                        implicitHeight: 30
                        LitCapsule {
                            anchors.fill: parent
                            strength: parent.on ? 1.3 : customHover.hovered ? 1.05 : 0.75
                            Behavior on strength { NumberAnimation { duration: 120 } }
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

            RowLayout { // Show it on screen (solid, as a chosen choice); the key that shows it in games
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 8
                Item {
                    implicitWidth: showRow.implicitWidth + 30
                    implicitHeight: 36
                    Rectangle { // The switch's glow
                        anchors { fill: parent; margins: -3 }
                        radius: height / 2
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: showArea.containsPress ? Appearance.colors.colPrimaryActive : showArea.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                        EdgeLight {
                            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
                            strength: 0.6
                        }
                    }
                    Row {
                        id: showRow
                        anchors.centerIn: parent
                        spacing: 7
                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "visibility"; fill: 1; iconSize: 17; color: Appearance.colors.colOnPrimary }
                        StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Show on screen"); font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.DemiBold; color: Appearance.colors.colOnPrimary }
                    }
                    MouseArea {
                        id: showArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: Quickshell.execDetached(["qs", "-c", "Ninomae", "ipc", "call", "crosshair", "test"])
                    }
                }
                Item { Layout.fillWidth: true }
                Row { // When it shows in games, said on hover
                    spacing: 6
                    HoverHandler { id: gamesHover }
                    Rectangle { // A key cap
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: keyText.implicitWidth + 12
                        implicitHeight: 22
                        radius: 6
                        color: Appearance.ink(0.08)
                        border { width: 1; color: Appearance.ink(0.12) }
                        StyledText { id: keyText; anchors.centerIn: parent; text: "Super+G"; font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.DemiBold; color: Appearance.colors.colOnLayer1 }
                    }
                    StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("in games"); font.pixelSize: Appearance.font.pixelSize.smaller; color: page.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext }
                    StyledToolTip {
                        extraVisibleCondition: gamesHover.hovered
                        text: Translation.tr("Shows or hides it in a game it's on for")
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ── Right, scrolling: the picker while Custom is open, then the parts ──
        ContentPage {
            Layout.fillWidth: true
            Layout.fillHeight: true
            margin: 0
            ContentSection {
                visible: page.pickerOpen
                title: Translation.tr("Custom colour")
                icon: "colorize"
                ColorPicker {
                    Layout.fillWidth: true
                    color: page.shownColour
                    onEdited: c => page.opts.color = c.toString()
                }
            }
            ContentSection {
                title: Translation.tr("Parts")
                icon: "category"
                PartRow {
                    part: "outline"; iconName: "border_outer"; title: Translation.tr("Outline"); first: true
                    Num { key: "outlineThickness"; text: Translation.tr("Thickness"); from: 1; to: 4 }
                    OpacityNum { key: "outlineOpacity" }
                }
                PartRow {
                    part: "lines"; iconName: "add"; title: Translation.tr("Inner lines")
                    Num { key: "length"; text: Translation.tr("Length"); from: 1; to: 30 }
                    Num { key: "verticalLength"; text: Translation.tr("Vertical length"); tooltip: Translation.tr("0 uses the same length"); from: 0; to: 30 }
                    Num { key: "thickness"; text: Translation.tr("Thickness"); from: 1; to: 10 }
                    Num { key: "gap"; text: Translation.tr("Gap from the centre"); from: 0; to: 30 }
                    OpacityNum { key: "lineOpacity" }
                    ConfigSwitch {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: Translation.tr("Top line")
                        tooltip: Translation.tr("Off makes a T shape, for the outer lines too")
                        option: "crosshair.topLine"
                    }
                }
                PartRow {
                    part: "outerLines"; iconName: "open_with"; title: Translation.tr("Outer lines")
                    Num { key: "outerLength"; text: Translation.tr("Length"); from: 1; to: 30 }
                    Num { key: "outerThickness"; text: Translation.tr("Thickness"); from: 1; to: 10 }
                    Num { key: "outerGap"; text: Translation.tr("Gap from the centre"); from: 0; to: 40 }
                    OpacityNum { key: "outerOpacity" }
                    ConfigSwitch { // Also here when the inner lines are off: it shapes these too
                        visible: !page.opts.lines
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: Translation.tr("Top line")
                        tooltip: Translation.tr("Off makes a T shape")
                        option: "crosshair.topLine"
                    }
                }
                PartRow {
                    part: "dot"; iconName: "fiber_manual_record"; title: Translation.tr("Centre dot")
                    Num { key: "dotSize"; text: Translation.tr("Size"); from: 1; to: 10 }
                    OpacityNum { key: "dotOpacity" }
                }
                PartRow {
                    part: "circle"; iconName: "radio_button_unchecked"; title: Translation.tr("Circle"); last: true
                    Num { key: "circleRadius"; text: Translation.tr("Size"); from: 3; to: 40 }
                    Num { key: "circleThickness"; text: Translation.tr("Thickness"); from: 1; to: 6 }
                    OpacityNum { key: "circleOpacity" }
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
            ContentSection { // The games it's on for (the crosshair button under Play turns it on), each with ✕ to turn it off
                title: Translation.tr("Shows in")
                icon: "sports_esports"
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: page.opts.games ?? []
                        GameChip {
                            required property string modelData
                            gameId: modelData
                        }
                    }
                    StyledText {
                        width: Math.min(implicitWidth, parent.width)
                        height: 44
                        verticalAlignment: Text.AlignVCenter
                        wrapMode: Text.Wrap
                        text: (page.opts.games ?? []).length > 0 ? Translation.tr("Add a game with the crosshair button under Play on its page")
                            : Translation.tr("Not on for any game yet. Turn it on with the crosshair button under Play on a game's page")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: page.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                    }
                }
            }
        }
    }

    // A part as a joined row: its icon (the accent while it's on), name, what it's set to, and its switch. A click
    // on the row opens its settings under it (its children, two to a row), closing the one that was open
    component PartRow: Rectangle {
        id: partRow
        required property string part
        property string iconName
        property string title
        property bool first: false
        property bool last: false
        default property alias settings: grid.data
        readonly property bool isOn: page.opts[part] ?? false
        readonly property bool open: page.openPart === part
        Layout.fillWidth: true
        implicitHeight: 52 + (open ? grid.implicitHeight + 6 : 0)
        Behavior on implicitHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        clip: true
        // Glass: straight on the well, a hairline from the part above, the open one lit (soft card, accent bar)
        color: page.glass ? (open ? page.soft : "transparent") : Appearance.colors.colLayer3
        topLeftRadius: page.glass ? Appearance.rounding.inWell : first ? Appearance.rounding.normal : Appearance.rounding.joined
        topRightRadius: topLeftRadius
        bottomLeftRadius: page.glass ? Appearance.rounding.inWell : last ? Appearance.rounding.normal : Appearance.rounding.joined
        bottomRightRadius: bottomLeftRadius
        Rectangle {
            visible: page.glass && !partRow.first
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
            height: 1
            z: 2
            color: Appearance.colors.colWellHairline
        }
        LitBar {
            visible: page.glass
            shown: partRow.open || head.hovered
            length: 20
            anchors.verticalCenter: undefined
            y: 16
            z: 2
            color: Appearance.colors.colPrimary
        }
        RippleButton { // The row's head: opens it
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 52
            padding: 0
            buttonRadiusTopLeft: partRow.topLeftRadius; buttonRadiusTopRight: partRow.topRightRadius
            buttonRadiusBottomLeft: partRow.open || !partRow.last ? Appearance.rounding.joined : partRow.bottomLeftRadius
            buttonRadiusBottomRight: buttonRadiusBottomLeft
            colBackground: page.glass ? "transparent" : partRow.open ? Appearance.colors.colLayer3Accent : Appearance.colors.colLayer3
            colBackgroundHover: page.glass ? (partRow.open ? "transparent" : page.soft) : partRow.open ? Appearance.colors.colLayer3AccentHover : Appearance.colors.colLayer3Hover
            colRipple: page.glass ? page.softer : Appearance.colors.colLayer3Active
            onClicked: page.openPart = partRow.open ? "" : partRow.part
            contentItem: RowLayout {
                anchors { fill: parent; leftMargin: 8; rightMargin: 12 }
                spacing: 12
                Rectangle {
                    implicitWidth: 36; implicitHeight: 36
                    radius: Appearance.rounding.small
                    color: partRow.isOn ? Appearance.colors.colPrimary : page.glass ? ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.9) : Appearance.colors.colLayer4
                    Behavior on color { ColorAnimation { duration: 120 } }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: partRow.iconName
                        iconSize: 18
                        fill: partRow.isOn ? 1 : 0
                        color: partRow.isOn ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                    }
                }
                StyledText {
                    Layout.preferredWidth: 130
                    text: partRow.title
                    font.weight: Font.DemiBold
                    color: partRow.open || (page.glass && head.hovered) ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: page.partLine(partRow.part)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: page.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                }
                MaterialSymbol {
                    text: partRow.open ? "expand_less" : "expand_more"
                    iconSize: 20
                    color: page.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
                }
                StyledSwitch {
                    checked: partRow.isOn
                    onClicked: Config.options.crosshair[partRow.part] = !partRow.isOn
                }
            }
        }
        GridLayout {
            id: grid
            anchors { left: parent.left; right: parent.right; top: head.bottom; margins: 3; topMargin: 3 }
            visible: partRow.open
            // Two to a row while each name gets about 150 px ("Gap from the centre (px)" on two lines), else one
            columns: width >= 680 ? 2 : 1
            columnSpacing: 3
            rowSpacing: 3
        }
    }

    // Choices as joined chips over the preview: the picked one tinted
    // A game the crosshair's on for: its cover, name and ✕ (turns it off). Names and covers from the launcher's list
    component GameChip: Item {
        id: gameChip
        required property string gameId
        readonly property var game: page.gameInfo[gameId] ?? null
        implicitWidth: gameRow.implicitWidth + 18
        implicitHeight: 44
        LitCapsule { anchors.fill: parent; strength: 0.75; radius: 12 }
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
            Item { // Turn it off for this game
                anchors.verticalCenter: parent.verticalCenter
                width: 26; height: 26
                Rectangle { anchors.fill: parent; radius: width / 2; color: Appearance.ink(removeArea.containsMouse ? 0.12 : 0) }
                MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 15; color: removeArea.containsMouse ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext }
                MouseArea {
                    id: removeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.opts.games = (page.opts.games ?? []).filter(id => id !== gameChip.gameId)
                }
                StyledToolTip { text: Translation.tr("Turn it off for this game"); extraVisibleCondition: removeArea.containsMouse }
            }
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
    // A look in a small dark squircle, at 2×
    component LookSquircle: Rectangle {
        property var look
        implicitWidth: 40; implicitHeight: 40
        radius: Appearance.rounding.small
        color: "#0e0d12"
        clip: true
        CrosshairShape { anchors.centerIn: parent; width: implicitWidth; height: implicitHeight; opts: parent.look; scale: 2; smooth: false }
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
    // A capsule button: lit for the one to press
    component CapsuleAction: RippleButton {
        id: capsule
        property string symbol
        property string label
        property bool lit: false
        property color tint: Appearance.colors.colPrimary
        implicitHeight: 32
        implicitWidth: capsuleRow.implicitWidth + 26
        buttonRadius: 16
        colBackground: lit ? "transparent" : page.glass ? page.soft : Appearance.colors.colLayer4
        colBackgroundHover: lit ? ColorUtils.transparentize(tint, 0.85) : page.glass ? page.softer : Appearance.colors.colLayer4Hover
        LitCapsule { anchors.fill: parent; visible: capsule.lit; colour: capsule.tint }
        contentItem: Row {
            id: capsuleRow
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: capsule.symbol; iconSize: 16; fill: capsule.lit ? 1 : 0; color: capsule.lit ? capsule.tint : Appearance.colors.colOnLayer3 }
            StyledText { anchors.verticalCenter: parent.verticalCenter; text: capsule.label; font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: capsule.lit ? Font.DemiBold : Font.Normal; color: capsule.lit ? capsule.tint : Appearance.colors.colOnLayer3 }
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
        implicitHeight: 56 + (changed && mode === "" ? 42 : 0)
        Rectangle { // A hairline from the row above
            visible: savedRow.row > 0
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
            height: 1
            color: Appearance.colors.colWellHairline
        }
        RippleButton {
            id: rowButton
            anchors { fill: parent; margins: 3 }
            buttonRadius: Appearance.rounding.small
            colBackground: "transparent"
            colBackgroundHover: savedRow.inUse || savedRow.changed ? "transparent" : page.glass ? page.soft : Appearance.colors.colLayer3Hover
            colRipple: page.glass ? page.softer : Appearance.colors.colLayer3Active
            enabled: savedRow.mode === ""
            onClicked: page.useSaved(savedRow.row)
            LitCapsule {
                anchors.fill: parent
                visible: savedRow.inUse || savedRow.changed
                radius: Appearance.rounding.small
                strength: savedRow.changed ? 0.55 : 0.75
            }
        }
        RowLayout {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 11; rightMargin: 11 }
            height: 56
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
            anchors { left: parent.left; bottom: parent.bottom; leftMargin: 11 + 40 + 12; bottomMargin: 12 }
            spacing: 4
            CapsuleAction { symbol: "save"; label: Translation.tr("Save to %1").arg(savedRow.preset.name); lit: true; onClicked: page.saveTo(savedRow.row) }
            CapsuleAction { symbol: "bookmark_add"; label: Translation.tr("Save as new"); onClicked: saveNewRow.naming = true }
            CapsuleAction { symbol: "undo"; label: Translation.tr("Undo"); onClicked: page.useSaved(savedRow.row) }
        }
    }
    component Chip: Item { // A lit chip, as the rest of Settings' (a check before In use)
        property alias text: chipText.text
        property string symbol: ""
        implicitWidth: chipRowItems.implicitWidth + 20; implicitHeight: 26
        LitCapsule { anchors.fill: parent; strength: 0.9 }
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
        implicitHeight: 52
        property bool naming: false
        onNamingChanged: if (naming) nameField.begin(Translation.tr("Crosshair %1").arg(page.saved.length + 1))
        function save() { page.saveNew(nameField.text); naming = false; }
        Rectangle {
            visible: page.saved.length > 0
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
            height: 1
            color: Appearance.colors.colWellHairline
        }
        Item { // A lit button
            visible: !newRowItem.naming
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
            implicitWidth: saveRow.implicitWidth + 28
            implicitHeight: 36
            LitCapsule {
                anchors.fill: parent
                strength: saveArea.containsMouse ? 1.3 : 0.75
                Behavior on strength { NumberAnimation { duration: 120 } }
            }
            Row {
                id: saveRow
                anchors.centerIn: parent
                spacing: 7
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "bookmark_add"; iconSize: 17; color: Appearance.colors.colPrimary }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.saved.length > 0 ? Translation.tr("Save as a new crosshair") : Translation.tr("Save this crosshair, to come back to")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }
            }
            MouseArea {
                id: saveArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: newRowItem.naming = true
            }
        }
        RowLayout {
            visible: newRowItem.naming
            anchors { fill: parent; leftMargin: 11; rightMargin: 11 }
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
