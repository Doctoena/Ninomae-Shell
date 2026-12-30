pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Settings → Display. Your screens drawn to scale: drag them to match your desk (they snap edge to
// edge), click one to change its resolution, refresh rate, scale, rotation, VRR, turn it off or make it
// mirror another. Saved by monitor description in displays.json (Directories.displaysPath), so a monitor
// keeps its settings on any machine, and applied live by services/DeviceSettings.qml over
// hypr/hyprland/monitors.lua (one rule for every screen). Changes that could leave a screen unusable
// ask to be kept and go back on their own after 15 seconds, like GNOME and KDE.
// What a screen can do (variable refresh rate, HDR, brightness) is what Hyprland and the screen report, never
// guessed from the graphics card, so the page is the same on AMD, NVIDIA and Intel.
ContentPage {
    id: page
    // Saved settings: { "<monitor description>": { mode, scale, transform, vrr, position, disabled, mirror } }
    property var saved: ({})
    FileView {
        id: displaysFile
        path: Qt.resolvedUrl(Directories.displaysPath)
        onLoaded: {
            try { page.saved = JSON.parse(displaysFile.text()) ?? {}; } catch (e) { page.saved = {}; }
        }
    }

    // Live monitor state ("all": the ones that are off too), re-read after changes and when Hyprland's monitors change
    property var monitors: []
    function refresh() { monitorsProc.running = true; }
    Process {
        id: monitorsProc
        running: true
        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.monitors = JSON.parse(text); } catch (e) { return; }
                page.placed = ({}); // Hyprland has the new layout now: draw that
            }
        }
    }
    Timer { id: refreshLater; interval: 1200; onTriggered: page.refresh() }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name.startsWith("monitor") || event.name === "configreloaded") refreshLater.restart();
        }
    }

    // Brightness and the night light: { brightness: { "<port>": 0–1 }, night: { active, due } } (services/DeviceSettings.qml)
    ShellState { id: shell; target: "display" }

    function isMirror(m) { return !!m.mirrorOf && m.mirrorOf !== "none"; }
    function label(m) { return m.name.startsWith("eDP") ? Translation.tr("Built-in display") : (m.model || m.description || m.name); }
    function byName(name) { return page.monitors.find(o => o.name === name); }
    // The screens in the layout: on, and not showing another's picture
    readonly property var arranged: monitors.filter(m => !m.disabled && !isMirror(m))
    readonly property int onCount: monitors.filter(m => !m.disabled).length
    property string selectedDescription: ""
    readonly property var selected: monitors.find(m => m.description === selectedDescription)
        ?? monitors.find(m => m.focused) ?? monitors[0]

    // ── Layout ──
    // Positions just dropped, until Hyprland reports them: { "<description>": { x, y } }
    property var placed: ({})
    // Each arranged screen as Hyprland lays it out: logical pixels (scaled, rotated)
    readonly property var layoutRects: arranged.map(m => {
        const turned = m.transform % 2 === 1;
        const p = placed[m.description];
        return {
            desc: m.description, monitor: m,
            x: p ? p.x : m.x, y: p ? p.y : m.y,
            w: Math.round((turned ? m.height : m.width) / m.scale),
            h: Math.round((turned ? m.width : m.height) / m.scale),
        };
    })
    // A screen dropped at (x, y): put it against the nearest edge of another (overlapping none),
    // lined up with that one's side or middle when close, then save every screen's position
    function placeMonitor(desc, x, y, snap) {
        const rects = page.layoutRects;
        const d = rects.find(r => r.desc === desc);
        const others = rects.filter(r => r.desc !== desc);
        if (!d || others.length === 0) return;
        const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
        const lineUp = (v, targets) => { // The closest target within `snap`, or v as it is
            let best = v, bestDistance = snap;
            for (const t of targets) if (Math.abs(v - t) < bestDistance) { best = t; bestDistance = Math.abs(v - t); }
            return best;
        };
        const overlaps = c => others.some(o => c.x < o.x + o.w && o.x < c.x + d.w && c.y < o.y + o.h && o.y < c.y + d.h);
        let best = null;
        for (const o of others) {
            const alongY = () => lineUp(clamp(y, o.y - d.h + 1, o.y + o.h - 1), [o.y, o.y + o.h - d.h, o.y + (o.h - d.h) / 2]);
            const alongX = () => lineUp(clamp(x, o.x - d.w + 1, o.x + o.w - 1), [o.x, o.x + o.w - d.w, o.x + (o.w - d.w) / 2]);
            const candidates = [
                { x: o.x + o.w, y: alongY() }, // Right of it
                { x: o.x - d.w, y: alongY() }, // Left
                { x: alongX(), y: o.y + o.h }, // Below
                { x: alongX(), y: o.y - d.h }, // Above
            ];
            for (const c of candidates) {
                if (overlaps(c)) continue;
                const distance = Math.hypot(c.x - x, c.y - y);
                if (!best || distance < best.distance) best = { x: c.x, y: c.y, distance };
            }
        }
        if (!best) return;
        // Everyone's new place, moved so the layout starts at 0,0
        const next = rects.map(r => r.desc === desc ? { desc: r.desc, x: best.x, y: best.y } : { desc: r.desc, x: r.x, y: r.y });
        const minX = Math.min(...next.map(r => r.x)), minY = Math.min(...next.map(r => r.y));
        const changes = {}, placedNow = {};
        let moved = false;
        for (const r of next) {
            const px = Math.round(r.x - minX), py = Math.round(r.y - minY);
            const old = rects.find(o => o.desc === r.desc);
            if (px !== old.x || py !== old.y) moved = true;
            placedNow[r.desc] = { x: px, y: py };
            changes[r.desc] = { position: `${px}x${py}` };
        }
        page.placed = placedNow;
        if (moved) page.changeMany(changes, true);
    }

    // ── Changing, confirming, reverting ──
    property bool pending: false // A change waiting for "Keep"
    property var previousSaved: ({}) // Everything saved before it
    property int countdown: 0
    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: if (--page.countdown <= 0) page.revert()
    }
    // fields: { field: value }, undefined to forget one. Forgetting needs a Hyprland reload, so the
    // field returns to monitors.lua's value (the shell re-applies the saved ones after it)
    function change(description, fields, needsConfirm) { page.changeMany({ [description]: fields }, needsConfirm); }
    function changeMany(byDescription, needsConfirm) {
        if (needsConfirm) {
            if (!page.pending) {
                page.previousSaved = JSON.parse(JSON.stringify(page.saved));
                page.pending = true;
            }
            page.countdown = 15;
            countdownTimer.restart();
        }
        const all = JSON.parse(JSON.stringify(page.saved));
        let forgot = false;
        for (const [description, fields] of Object.entries(byDescription)) {
            const entry = Object.assign({}, all[description] ?? {});
            for (const [field, value] of Object.entries(fields)) {
                if (value === undefined) { if (field in entry) forgot = true; delete entry[field]; }
                else entry[field] = value;
            }
            if (Object.keys(entry).length > 0) all[description] = entry;
            else delete all[description];
        }
        page.writeSaved(all, forgot);
    }
    // Written (and reloaded) by a detached shell, so it still completes when Settings is closing
    function writeSaved(all, reload) {
        page.saved = all;
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" > "$2.tmp" && mv -f "$2.tmp" "$2"' + (reload ? " && sleep 0.3 && hyprctl reload" : ""),
            "save-displays", JSON.stringify(all, null, 2), Directories.displaysPath]);
        refreshLater.restart();
    }
    function keep() {
        countdownTimer.stop();
        page.pending = false;
    }
    function revert() {
        countdownTimer.stop();
        page.pending = false;
        page.placed = ({});
        page.writeSaved(page.previousSaved, true);
    }
    function forget(description) {
        page.keep(); // What else was waiting counts as kept
        const all = JSON.parse(JSON.stringify(page.saved));
        delete all[description];
        page.writeSaved(all, true);
    }
    // Closing Settings (or leaving the page) while a change waits counts as "Revert", as in GNOME and KDE:
    // the screen may be unreadable, which is why it asked
    Component.onDestruction: if (page.pending) page.revert()

    // ── Confirmation bar ──
    Rectangle {
        visible: page.pending
        Layout.fillWidth: true
        implicitHeight: confirmRow.implicitHeight + 24
        radius: Appearance.rounding.normal
        color: page.glass ? Appearance.colors.colWellRowHover : Appearance.colors.colLayer2
        RowLayout {
            id: confirmRow
            anchors { fill: parent; margins: 12 }
            spacing: 10
            QuickDialogIcon {
                icon: "timer"
                active: true
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Translation.tr("Keep these display settings? Going back in %1 s").arg(page.countdown)
                color: Appearance.colors.colOnLayer2
            }
            RippleButtonWithIcon {
                materialIcon: "undo"
                mainText: Translation.tr("Revert")
                onClicked: page.revert()
            }
            RippleButtonWithIcon {
                materialIcon: "check"
                mainText: Translation.tr("Keep")
                onClicked: page.keep()
            }
        }
    }

    // A screen: the wallpaper in a frame
    readonly property string picture: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.wallpaperPath) ? Config.thumbnailPath : Config.wallpaperPath
    component ScreenPicture: Rectangle {
        id: frame
        property bool chosen: true
        radius: Appearance.rounding.small
        color: page.glass ? Appearance.colors.colWellRowActive : Appearance.colors.colLayer4
        border.width: chosen ? 2 : 0
        border.color: Appearance.colors.colPrimary
        ClippingRectangle {
            anchors { fill: parent; margins: 3 }
            radius: Math.max(2, frame.radius - 3)
            color: Appearance.colors.colLayer1
            StyledImage {
                anchors.fill: parent
                source: page.picture
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 600
                asynchronous: true
                opacity: frame.chosen ? 1 : 0.5
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
        }
    }

    // ── The screens, to scale: with more than one ──
    ContentSection {
        visible: page.monitors.length > 1
        title: Translation.tr("Arrangement")
        icon: "monitor"

        Item {
            id: arrangement
            readonly property bool settingsRow: true
            Layout.fillWidth: true
            implicitHeight: canDrag ? 240 : 212
            readonly property bool canDrag: page.layoutRects.length > 1
            readonly property real minX: Math.min(...page.layoutRects.map(r => r.x))
            readonly property real minY: Math.min(...page.layoutRects.map(r => r.y))
            readonly property real spanX: Math.max(1, Math.max(...page.layoutRects.map(r => r.x + r.w)) - minX)
            readonly property real spanY: Math.max(1, Math.max(...page.layoutRects.map(r => r.y + r.h)) - minY)
            // Room around the layout to drag a screen to any side of the others
            readonly property real margin: canDrag ? 40 : 24
            readonly property real factor: Math.min((width - margin * 2) / spanX, (height - margin * 2) / spanY)
            readonly property real offsetX: (width - spanX * factor) / 2
            readonly property real offsetY: (height - spanY * factor) / 2

            RowPiece {}
            Repeater {
                model: page.layoutRects
                delegate: Item {
                    id: tile
                    required property var modelData
                    readonly property var r: modelData
                    readonly property bool chosen: page.selected !== undefined && page.selected.description === r.desc
                    readonly property bool dragging: tileMouse.drag.active
                    function homeX() { return arrangement.offsetX + (r.x - arrangement.minX) * arrangement.factor; }
                    function homeY() { return arrangement.offsetY + (r.y - arrangement.minY) * arrangement.factor; }
                    x: homeX()
                    y: homeY()
                    width: r.w * arrangement.factor
                    height: r.h * arrangement.factor
                    z: dragging ? 10 : chosen ? 2 : 1
                    Behavior on x { enabled: !tile.dragging; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: !tile.dragging; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                    ScreenPicture {
                        anchors.fill: parent
                        chosen: tile.chosen
                        scale: tileMouse.pressed ? 0.98 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        Rectangle { // Its name
                            anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
                            width: Math.min(tileLabel.implicitWidth + 16, parent.width - 16)
                            height: tileLabel.implicitHeight + 8
                            radius: Appearance.rounding.segment
                            color: tile.chosen ? Appearance.colors.colPrimary : Appearance.colors.colLayer1
                            visible: tile.height > 40
                            RowLayout {
                                id: tileLabel
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 16)
                                spacing: 4
                                MaterialSymbol {
                                    text: tile.r.monitor.name.startsWith("eDP") ? "laptop" : "monitor"
                                    iconSize: 14
                                    color: tile.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: page.label(tile.r.monitor)
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: Font.Medium
                                    color: tile.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        cursorShape: arrangement.canDrag ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
                        drag.target: arrangement.canDrag ? tile : null
                        drag.threshold: 4
                        drag.minimumX: 0
                        drag.minimumY: 0
                        drag.maximumX: arrangement.width - tile.width
                        drag.maximumY: arrangement.height - tile.height
                        property bool moved: false
                        onPressed: { moved = false; page.selectedDescription = tile.r.desc; }
                        onPositionChanged: if (drag.active) moved = true
                        onReleased: {
                            if (!moved) return;
                            const f = arrangement.factor;
                            page.placeMonitor(tile.r.desc,
                                arrangement.minX + (tile.x - arrangement.offsetX) / f,
                                arrangement.minY + (tile.y - arrangement.offsetY) / f,
                                24 / f); // Lines up within 24 px on screen
                            // Back to following the layout: it glides to where it snapped
                            tile.x = Qt.binding(() => tile.homeX());
                            tile.y = Qt.binding(() => tile.homeY());
                        }
                    }
                }
            }
        }

        // Screens that aren't in the layout: off, or mirroring another
        SettingsCard {
            visible: page.monitors.length > page.layoutRects.length
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: page.monitors.filter(m => m.disabled || page.isMirror(m))
                    delegate: RippleButtonWithIcon {
                        required property var modelData
                        materialIcon: modelData.disabled ? "desktop_access_disabled" : "screen_share"
                        mainText: modelData.disabled ? Translation.tr("%1 (off)").arg(page.label(modelData))
                            : Translation.tr("%1 (mirroring %2)").arg(page.label(modelData)).arg(page.label(page.byName(modelData.mirrorOf) ?? modelData))
                        toggled: page.selected !== undefined && page.selected.description === modelData.description
                        onClicked: page.selectedDescription = modelData.description
                    }
                }
            }
        }

        SettingsCard {
            visible: arrangement.canDrag
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Translation.tr("Drag the screens to match your desk. Click one to change it.")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }

    // ── The chosen screen's settings ──
    Repeater {
        model: page.selected ? [page.selected] : []
        delegate: ContentSection {
            id: section
            required property var modelData
            readonly property var m: modelData
            readonly property string description: m.description
            readonly property var entry: page.saved[description] ?? {}
            readonly property bool isOn: !m.disabled
            readonly property bool mirroring: page.isMirror(m)
            readonly property bool ownPicture: isOn && !mirroring // Else its resolution and the like aren't its own
            readonly property bool builtIn: m.name.startsWith("eDP")
            // "1920x1080@240.00Hz" → { res: "1920x1080", rate: "240.00" }
            readonly property var modes: (m.availableModes ?? []).map(s => {
                const match = s.match(/^(\d+x\d+)@([\d.]+)Hz$/);
                return match ? { res: match[1], rate: match[2] } : null;
            }).filter(x => x)
            readonly property string currentRes: `${m.width}x${m.height}`
            readonly property string currentRate: m.refreshRate.toFixed(2)
            readonly property var resolutions: [...new Set(modes.map(x => x.res))]
                .sort((a, b) => b.split("x").reduce((p, v) => p * v, 1) - a.split("x").reduce((p, v) => p * v, 1))
            readonly property var rates: [...new Set(modes.filter(x => x.res === currentRes).map(x => x.rate))]
                .sort((a, b) => parseFloat(b) - parseFloat(a))
            // Whole numbers (143.99 → 144 Hz); two rates that round alike (59.94 and 60) keep their decimals
            function rateLabel(rate) {
                const rounded = Math.round(parseFloat(rate));
                const clash = rates.filter(r => Math.round(parseFloat(r)) === rounded).length > 1;
                return clash ? `${parseFloat(rate).toFixed(2)} Hz` : `${rounded} Hz`;
            }
            // Other screens it can show: on, and not mirroring something themselves
            readonly property var mirrorSources: page.monitors.filter(o => o.description !== description && !o.disabled && !page.isMirror(o))

            title: page.label(m)

            Item { // The only screen: its picture, on top of its settings
                visible: page.monitors.length === 1
                Layout.fillWidth: true
                implicitHeight: 188
                readonly property bool settingsRow: true
                RowPiece {}
                ScreenPicture {
                    readonly property bool turned: section.m.transform % 2 === 1
                    readonly property real ratio: turned ? section.m.height / section.m.width : section.m.width / section.m.height
                    anchors.centerIn: parent
                    height: Math.min(148, 500 / ratio)
                    width: height * ratio
                }
            }

            ConfigSwitch {
                visible: page.monitors.length > 1
                text: Translation.tr("Use this screen")
                tooltip: section.isOn && page.onCount <= 1 ? Translation.tr("It's the only screen that's on") : ""
                enabled: !(section.isOn && page.onCount <= 1)
                checked: section.isOn
                onClicked: {
                    page.change(section.description, { disabled: section.isOn ? true : undefined }, true);
                    checked = Qt.binding(() => section.isOn);
                }
            }
            ConfigComboBox {
                visible: section.isOn && section.mirrorSources.length > 0
                text: Translation.tr("Mirror")
                icon: "screen_share"
                tooltip: Translation.tr("Show the same picture as another screen")
                currentValue: section.entry.mirror ?? (section.mirroring ? (page.byName(section.m.mirrorOf)?.description ?? "") : "")
                options: [{ displayName: Translation.tr("Off"), value: "" }]
                    .concat(section.mirrorSources.map(o => ({ displayName: page.label(o), value: o.description })))
                onSelected: v => page.change(section.description, { mirror: v === "" ? undefined : v }, true)
            }
            SettingRow { // Only for a screen that lets it be set
                id: brightnessRow
                visible: section.isOn && saved !== undefined
                text: Translation.tr("Brightness")
                description: section.builtIn ? Translation.tr("How bright the screen is") : Translation.tr("The same as the screen's own buttons")
                readonly property var saved: shell.value.brightness?.[section.m.name]
                property real dragged: -1 // While dragging, and until the shell has it
                onSavedChanged: if (!brightnessSlider.pressed) dragged = -1
                function send() { if (dragged >= 0) shell.tell("setBrightness", section.m.name, dragged.toFixed(2)); }
                Timer { id: brightnessLater; interval: 100; onTriggered: brightnessRow.send() }
                CapsuleSlider {
                    id: brightnessSlider
                    Layout.fillWidth: false
                    Layout.preferredWidth: 260 // The controls' column
                    level: brightnessRow.dragged >= 0 ? brightnessRow.dragged : brightnessRow.saved ?? 0
                    stepSize: 0.01
                    figureScale: 100
                    unit: "%"
                    onMoved: value => {
                        brightnessRow.dragged = value;
                        if (!brightnessLater.running) brightnessLater.start();
                    }
                    onAccepted: figure => { brightnessRow.dragged = figure / 100; brightnessRow.send(); }
                }
            }
            ConfigComboBox {
                visible: section.ownPicture
                text: Translation.tr("Resolution")
                icon: "aspect_ratio"
                description: Translation.tr("How many pixels the screen shows")
                currentValue: section.currentRes
                fallbackText: section.currentRes.replace("x", " × ")
                options: section.resolutions.map(r => ({ displayName: r.replace("x", " × "), value: r }))
                // The new resolution at its highest refresh rate
                onSelected: res => page.change(section.description, { mode:
                    `${res}@${section.modes.filter(x => x.res === res).map(x => x.rate).sort((a, b) => parseFloat(b) - parseFloat(a))[0]}` }, true)
            }
            ConfigComboBox {
                visible: section.ownPicture && section.rates.length > 1
                text: Translation.tr("Refresh rate")
                icon: "speed"
                description: Translation.tr("How many times a second the picture updates")
                currentValue: section.currentRate
                fallbackText: section.rateLabel(section.currentRate)
                options: section.rates.map(r => ({ displayName: section.rateLabel(r), value: r }))
                onSelected: rate => page.change(section.description, { mode: `${section.currentRes}@${rate}` }, true)
            }
            ConfigComboBox {
                visible: section.ownPicture
                text: Translation.tr("Variable refresh rate")
                icon: "animation"
                available: section.m.vrr || (section.m.hardwareDetails?.vrrCapable ?? true)
                description: available ? Translation.tr("Smoother games and video")
                    : section.builtIn ? Translation.tr("This screen doesn't have it")
                    : Translation.tr("Not available. Look for Adaptive Sync, FreeSync or G-Sync in the screen's own menu")
                tooltip: available ? Translation.tr("Matches the refresh rate to what's drawn. Fullscreen only avoids the flicker some screens show on the desktop") : ""
                currentValue: available ? section.entry.vrr ?? (section.m.vrr ? 1 : 0) : 0
                options: [
                    { displayName: Translation.tr("Off"), value: 0 },
                    { displayName: Translation.tr("On"), value: 1 },
                    { displayName: Translation.tr("Fullscreen only"), value: 2 }
                ]
                onSelected: v => page.change(section.description, { vrr: v }, false)
            }
            ConfigComboBox {
                visible: section.ownPicture
                text: Translation.tr("Scale")
                icon: "zoom_in"
                description: Translation.tr("How big text and windows are")
                // Hyprland only takes scales that divide the resolution evenly: it picks the nearest one that does
                tooltip: Translation.tr("If a scale doesn't divide the resolution evenly, Hyprland uses the nearest one that does")
                currentValue: section.m.scale
                fallbackText: `${Math.round(section.m.scale * 100)} %`
                options: [1, 1.25, 1.5, 1.75, 2].map(s => ({ displayName: `${Math.round(s * 100)} %`, value: s }))
                onSelected: s => page.change(section.description, { scale: s }, true)
            }
            ConfigComboBox {
                visible: section.ownPicture
                text: Translation.tr("Rotation")
                icon: "rotate_90_degrees_cw"
                description: Translation.tr("For a screen on its side")
                currentValue: section.m.transform
                options: [
                    { displayName: Translation.tr("Normal"), value: 0 },
                    { displayName: "90°", value: 1 },
                    { displayName: "180°", value: 2 },
                    { displayName: "270°", value: 3 }
                ]
                onSelected: t => page.change(section.description, { transform: t }, true)
            }
            ConfigSwitch {
                visible: section.ownPicture && (section.m.hardwareDetails?.hdr ?? false)
                text: Translation.tr("HDR in games")
                description: Translation.tr("For fullscreen games with HDR on in their launch options")
                option: "display.hdrInGames"
            }
            SettingRow { // The way out of what was changed here, as a row like the others
                visible: ["mode", "scale", "transform", "vrr", "position", "disabled", "mirror"].some(field => field in section.entry)
                text: Translation.tr("Back to defaults")
                description: page.monitors.length > 1 ? Translation.tr("Its best resolution, next to the others, at 100 %")
                    : Translation.tr("Its best resolution, at 100 %")
                RippleButtonWithIcon {
                    materialIcon: "restart_alt"
                    mainText: Translation.tr("Reset")
                    onClicked: page.forget(section.description)
                }
            }
        }
    }
    // A schedule time ("19:00"): `key` in light.night. A lit chip like the text boxes, typed as hours:minutes, saved
    // when you're done
    component TimeChip: ChipField {
        required property string key
        pencil: false
        implicitWidth: 104
        Layout.preferredWidth: 104
        horizontalAlignment: Text.AlignHCenter
        font.family: Appearance.font.family.numbers
        font.weight: Font.Bold
        text: Config.options.light.night[key]
        validator: RegularExpressionValidator { regularExpression: /^([01]?\d|2[0-3]):[0-5]\d$/ }
        // "7:30" → "07:30"; anything that isn't a time goes back to the saved one
        onEditingFinished: {
            if (!acceptableInput) { text = Config.options.light.night[key]; return; }
            const [h, m] = text.split(":");
            const value = `${h.padStart(2, "0")}:${m}`;
            text = value;
            Config.options.light.night[key] = value;
        }
    }
    ContentSection {
        title: Translation.tr("Easier on the eyes")
        icon: "nightlight"
        ConfigSwitch {
            id: nightSwitch
            readonly property var night: shell.value.night
            readonly property var plan: Config.options.light.night
            visible: night !== undefined
            text: Translation.tr("Night light")
            description: night?.active ? (night.due ? Translation.tr("On until %1").arg(plan.to) : Translation.tr("On"))
                : plan.automatic && !night?.due ? Translation.tr("Off. Comes on at %1").arg(plan.from) : Translation.tr("Warmer colours for the evening")
            checked: night?.active ?? false
            onClicked: {
                shell.tell("setNightLight", !(night?.active ?? false));
                checked = Qt.binding(() => nightSwitch.night?.active ?? false);
            }
        }
        SettingRow { // Warmth: the colours it goes through, the value beside them
            id: warmthRow
            text: Translation.tr("Warmth")
            description: Translation.tr("How orange night light gets")
            property real dragged: -1 // While dragging: where it is (saved when let go)
            readonly property real shown: dragged >= 0 ? dragged : Config.options.light.night.colorTemperature
            // On screen as it's picked, night light on or off, and back a moment after it's let go
            function preview(last) { shell.tell("previewWarmth", Math.round(shown), last); }
            Timer { id: warmthPreview; interval: 100; onTriggered: warmthRow.preview(false) }
            Timer { id: warmthPicked; interval: 150; onTriggered: warmthRow.preview(true) } // After the last of those
            CapsuleSlider { // As the other sliders, its track in night light's colours: right is warmer, 6500 K down to 1200 K
                Layout.fillWidth: false
                Layout.preferredWidth: 260 // The controls' column
                level: (6500 - warmthRow.shown) / 5300
                stepSize: 100 / 5300
                trackGradient: WarmthGradient { id: warmthColours }
                knobRing: warmthColours.colourAt(level)
                unit: "K"
                figureValue: Math.round(warmthRow.shown / 100) * 100
                figureFrom: 1200
                figureTo: 6500
                figureStep: 100
                onMoved: value => {
                    const picked = Math.round((6500 - value * 5300) / 100) * 100;
                    if (picked === warmthRow.dragged) return;
                    warmthRow.dragged = picked;
                    if (!warmthPreview.running) warmthPreview.start();
                }
                onPressedChanged: if (!pressed) { // Saved when let go
                    if (warmthRow.dragged >= 0) Config.options.light.night.colorTemperature = warmthRow.dragged;
                    warmthRow.dragged = -1;
                    warmthPreview.stop();
                    warmthPicked.restart();
                }
                onAccepted: figure => {
                    Config.options.light.night.colorTemperature = Math.round(figure / 100) * 100;
                    warmthPicked.restart();
                }
            }
        }
        ConfigSwitch {
            text: Translation.tr("On a schedule")
            option: "light.night.automatic"
            description: Translation.tr("Comes on and goes off by itself")
        }
        SettingRow { // From and to, side by side
            visible: Config.options.light.night.automatic
            text: Translation.tr("When")
            description: Translation.tr("On, then off again")
            RowLayout {
                spacing: 8
                TimeChip { key: "from"; icon: "bedtime" }
                MaterialSymbol { text: "arrow_forward"; iconSize: 16; color: Appearance.colors.colSubtext }
                TimeChip { key: "to"; icon: "wb_sunny" }
            }
        }
        ConfigSwitch {
            text: Translation.tr("Dim for bright windows")
            option: "light.antiFlashbang.enable"
            description: Translation.tr("Turns the screen down when something very bright is up, in dark mode")
        }
    }
}
