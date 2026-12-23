pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Hyprland

/**
 * The screen recorder's window (services/ScreenRecorder.qml records), opened by Super+Shift+R or app search. On the left,
 * what to record as three lit round cards, the sound as rows in a well (each with its device and live level), the options
 * as a section, and Start in the game page's Play style saying what it'll do. On the right, your recordings: the newest
 * big with its buttons over it, the rest as rows with Play, Edit, Copy, Show and Trash, how many and their space at the foot.
 * Editing one fills the window with the editor (RecordingEditor). A window or an area is then picked on the live screen (PickWindow).
 * It floats (a built-in window rule matches its title), dragged by any empty part or with Super. Esc, the ✕ or closing
 * the window shuts it; Super+Shift+R again stops a recording. The bar's capsule (modules/bar/RecordingIndicator) shows the rest.
 */
Scope {
    id: root
    readonly property var options: Config.options.recorder

    IpcHandler {
        target: "recorder"
        function open(): void { ScreenRecorder.open(); }
        function toggle(): void { ScreenRecorder.toggle(); }
        function stop(): void { ScreenRecorder.stop(); }
        function pause(): void { ScreenRecorder.togglePause(); }
        function screen(): void { ScreenRecorder.recordScreen(); }
        function dismiss(): void { ScreenRecorder.dismiss(); }
        function edit(path: string): void { ScreenRecorder.openEdit(path); }
    }
    GlobalShortcut {
        name: "screenRecord"
        description: "Opens the screen recorder, or stops a recording"
        onPressed: ScreenRecorder.toggle()
    }

    // A short name for a sound device: "Speakers", "Built-in mic", "HDMI" for the laptop's own, else its own (as the
    // control centre's Sound page)
    function deviceName(node) {
        const name = node?.description || node?.nickname || node?.name || "";
        if (/^Built-in Audio/i.test(name))
            return /hdmi|displayport/i.test(name) ? "HDMI" : node?.isSink ? Translation.tr("Speakers") : Translation.tr("Built-in mic");
        return StringUtils.quietCaps(name.replace(/\s+((Analog|Digital)\s+)?(Stereo|Mono)\b.*$/i, "")
            .replace(/(\s+(Wireless|Gaming|USB|Receiver|Dongle|Adapter|Audio))+\s*$/i, ""));
    }
    // "Today 21:09", "Yesterday", "Dec 13"
    function when(ms) {
        const d = new Date(ms), now = new Date();
        const days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000);
        return days === 0 ? Translation.tr("Today %1").arg(Qt.formatTime(d, "HH:mm")) : days === 1 ? Translation.tr("Yesterday")
            : Qt.formatDate(d, days < 300 ? "MMM d" : "MMM d yyyy");
    }

    Loader {
        active: ScreenRecorder.cardOpen
        sourceComponent: FloatingWindow {
            id: win
            title: ScreenRecorder.windowTitle
            // Shown once laid out: Hyprland centres a window by the size it first maps at
            visible: false
            Component.onCompleted: { ScreenRecorder.listApps(); Qt.callLater(() => { win.visible = true; }); }
            // Its own size at the least (the left column sets the height: the recordings fit beside it), larger by its
            // corners or Hyprland's border, the recordings well taking the room
            readonly property size fit: Qt.size(880, head.implicitHeight + content.spacing + left.implicitHeight + 36)
            implicitWidth: fit.width
            implicitHeight: fit.height
            minimumSize: fit
            readonly property bool glass: true // The rows' look in a glass window (RippleButtonWithIcon…)
            color: Appearance.colors.colWindowGlass
            onClosed: ScreenRecorder.cardOpen = false // Closed by Hyprland (Super+Q…)

            readonly property var monitor: Hyprland.focusedMonitor
            readonly property var kinds: [
                { id: "area", icon: "crop_free", name: Translation.tr("Area"), line: Translation.tr("Draw a box") },
                { id: "window", icon: "select_window", name: Translation.tr("Window"), line: Translation.tr("Click one") },
                { id: "screen", icon: "desktop_windows", name: Translation.tr("Screen"),
                  line: Quickshell.screens.length > 1 ? Translation.tr("All of %1").arg(monitor?.name ?? "") : Translation.tr("All of it") }
            ]
            // Fixed: a row's device line and live level are read by the row, so the 10 Hz level doesn't rebuild the rows
            // (which dropped hover and clicks)
            readonly property var sounds: [
                { id: "none", icon: "volume_off", name: Translation.tr("None") },
                { id: "output", icon: "volume_up", name: Translation.tr("This computer") },
                { id: "both", icon: "mic", name: Translation.tr("Computer and mic") },
                { id: "app", icon: "graphic_eq", name: Translation.tr("One app") }
            ]
            function step(list, current, by) {
                const i = list.findIndex(k => k.id === current);
                return list[Math.max(0, Math.min(list.length - 1, i + by))].id;
            }
            readonly property bool appMissing: root.options.sound === "app" && root.options.app === ""
            // What Start will do, on its line
            readonly property string plan: {
                const sound = { none: Translation.tr("no sound"), output: Translation.tr("this computer's sound"), both: Translation.tr("your sound and mic"),
                    app: Translation.tr("%1's sound").arg(root.options.app) }[root.options.sound] ?? "";
                const count = root.options.countdown > 0 ? Translation.tr("in %1 s").arg(root.options.countdown) : Translation.tr("at once");
                return root.options.kind === "screen" ? [Translation.tr("Screen"), sound, count].join(" · ")
                    : [root.options.countdown > 0 ? Translation.tr("Then %1 s").arg(root.options.countdown) : Translation.tr("Then at once"), sound].join(" · ");
            }
            // The recording being edited, the editor filling the window (ScreenRecorder.editFile: the notification's Edit opens it too)
            readonly property var edited: ScreenRecorder.recordings.find(r => r.file === ScreenRecorder.editFile) ?? null
            function trash(file) { // To the Trash (gio trash: it can be put back from there)
                if (ScreenRecorder.editFile === file) ScreenRecorder.editFile = "";
                ScreenRecorder.trash(file);
            }

            Item {
                id: card
                anchors.fill: parent
                focus: true
                MouseArea { // Its empty parts move the window
                    anchors.fill: parent
                    onPressed: card.Window.window?.startSystemMove()
                }
                EdgeLight { anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 120; rightMargin: 120 } strength: 0.4 }
                Keys.onPressed: event => {
                    const o = root.options;
                    if (event.key === Qt.Key_Escape) { if (ScreenRecorder.editFile !== "") ScreenRecorder.editFile = ""; else ScreenRecorder.cardOpen = false; }
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { if (!win.appMissing) ScreenRecorder.choose(); }
                    else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) o.kind = win.step(win.kinds, o.kind, event.key === Qt.Key_Left ? -1 : 1);
                    else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) o.sound = win.step(win.sounds, o.sound, event.key === Qt.Key_Up ? -1 : 1);
                    else return;
                    event.accepted = true;
                }

                ColumnLayout {
                    id: content
                    anchors { fill: parent; margins: 18 }
                    spacing: 8

                    RowLayout {
                        id: head
                        Layout.fillWidth: true
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: win.edited ? Translation.tr("Edit · %1").arg(win.edited.name.replace(/^Recording \d{4}-\d\d-\d\d \d\d-\d\d-\d\d/, root.when(win.edited.modified)))
                                : Translation.tr("Record")
                            font.pixelSize: Appearance.font.pixelSize.larger
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        RippleButton {
                            implicitWidth: 30
                            implicitHeight: 30
                            buttonRadius: 15
                            padding: 0
                            horizontalPadding: 0
                            colBackground: Appearance.ink(0.07)
                            colBackgroundHover: Appearance.ink(0.12)
                            onClicked: ScreenRecorder.cardOpen = false
                            contentItem: Item { // Two crossed bars: exactly centred, which the icon font's glyph isn't
                                Repeater {
                                    model: [45, -45]
                                    Rectangle {
                                        required property real modelData
                                        anchors.centerIn: parent
                                        width: 14
                                        height: 2
                                        radius: 1
                                        rotation: modelData
                                        antialiasing: true
                                        color: Appearance.colors.colSubtextGlass
                                    }
                                }
                            }
                        }
                    }

                    Loader { // Only while editing: its video stops with it
                        active: !!win.edited
                        visible: active
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 4
                        sourceComponent: RecordingEditor {
                            file: win.edited?.file ?? ""
                            focus: true
                            onFinished: ScreenRecorder.editFile = ""
                        }
                    }

                    RowLayout {
                        visible: !win.edited
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 18

                        // ── Left: what, sound, options, Start ──
                        ColumnLayout {
                            id: left
                            Layout.preferredWidth: 420
                            Layout.maximumWidth: 420
                            Layout.fillHeight: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Repeater {
                                    model: win.kinds
                                    KindCard {}
                                }
                            }

                            Heading { text: Translation.tr("Sound") }
                            Item {
                                Layout.fillWidth: true
                                implicitHeight: soundCol.implicitHeight + 8
                                GlassWell { anchors.fill: parent; radius: 22 }
                                ColumnLayout {
                                    id: soundCol
                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                                    spacing: 0
                                    Repeater {
                                        model: win.sounds
                                        SoundRow {}
                                    }
                                    Flow { // One app: the apps playing now, as chips
                                        visible: root.options.sound === "app" && ScreenRecorder.apps.length > 0
                                        Layout.fillWidth: true
                                        Layout.margins: 8
                                        Layout.topMargin: 2
                                        spacing: 6
                                        Repeater {
                                            model: ScreenRecorder.apps
                                            RippleButton {
                                                id: appChip
                                                required property string modelData
                                                readonly property bool chosen: root.options.app === modelData
                                                implicitHeight: 32
                                                implicitWidth: appName.implicitWidth + 28
                                                buttonRadius: 16
                                                padding: 0
                                                horizontalPadding: 0
                                                colBackground: chosen ? Appearance.colors.colPrimary : Appearance.ink(0.07)
                                                colBackgroundHover: chosen ? Appearance.colors.colPrimaryHover : Appearance.ink(0.12)
                                                onClicked: root.options.app = modelData
                                                contentItem: StyledText {
                                                    id: appName
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                    text: appChip.modelData
                                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                                    font.weight: appChip.chosen ? Font.DemiBold : Font.Normal
                                                    color: appChip.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Heading { text: Translation.tr("Options") }
                            Item {
                                Layout.fillWidth: true
                                implicitHeight: optionCol.implicitHeight + 8
                                GlassWell { anchors.fill: parent; radius: 22 }
                                ColumnLayout {
                                    id: optionCol
                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                                    spacing: 0
                                    OptionRow {
                                        symbol: "timer"
                                        name: Translation.tr("Count first")
                                        first: true
                                        line: root.options.countdown > 0 ? Translation.tr("Seconds before it starts") : Translation.tr("Starts at once")
                                        Row { // The seconds, typed, or a step down or up
                                            spacing: 4
                                            RecDisc {
                                                anchors.verticalCenter: parent.verticalCenter
                                                symbol: "remove"
                                                tip: Translation.tr("A second less")
                                                enabled: root.options.countdown > 0
                                                onClicked: root.options.countdown = Math.max(0, root.options.countdown - 1)
                                            }
                                            NumberField {
                                                anchors.verticalCenter: parent.verticalCenter
                                                implicitWidth: 52
                                                value: root.options.countdown
                                                from: 0
                                                to: 60
                                                onAccepted: newValue => { root.options.countdown = newValue; card.forceActiveFocus(); }
                                            }
                                            StyledText {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: Translation.tr("s")
                                                font.pixelSize: Appearance.font.pixelSize.small
                                                color: Appearance.colors.colSubtextGlass
                                            }
                                            RecDisc {
                                                anchors.verticalCenter: parent.verticalCenter
                                                symbol: "add"
                                                tip: Translation.tr("A second more")
                                                enabled: root.options.countdown < 60
                                                onClicked: root.options.countdown = Math.min(60, root.options.countdown + 1)
                                            }
                                        }
                                    }
                                    OptionRow {
                                        symbol: "arrow_selector_tool"
                                        name: Translation.tr("Show the pointer")
                                        StyledSwitch { checked: root.options.cursor; onToggled: root.options.cursor = checked }
                                    }
                                    OptionRow {
                                        symbol: "speed"
                                        name: Translation.tr("Frame rate")
                                        line: ScreenRecorder.fpsLine(root.options.fps)
                                        StyledComboBox {
                                            implicitHeight: 30 // As the switches beside it
                                            options: ScreenRecorder.frameRates
                                            value: root.options.fps
                                            fallbackText: Translation.tr("%1 fps").arg(root.options.fps)
                                            onSelected: v => root.options.fps = v
                                        }
                                    }
                                    OptionRow {
                                        symbol: "do_not_disturb_on"
                                        name: Translation.tr("Hold notifications")
                                        line: Translation.tr("So they're not in the video")
                                        StyledSwitch { checked: root.options.holdNotifications; onToggled: root.options.holdNotifications = checked }
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true } // Start stays at the foot, level with the well's, as the window grows
                            StartButton {
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                            }
                        }

                        // ── Right: the recordings ──
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8
                            RowLayout {
                                Layout.fillWidth: true
                                Heading { text: Translation.tr("Recordings"); Layout.fillWidth: true; Layout.topMargin: 0 }
                                StyledText {
                                    text: Translation.tr("Open folder")
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: folderLink.containsMouse ? Appearance.colors.colOnLayer0 : Appearance.colors.colPrimary
                                    MouseArea {
                                        id: folderLink
                                        anchors { fill: parent; margins: -4 }
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ScreenRecorder.openFolder()
                                    }
                                }
                            }
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                GlassWell { anchors.fill: parent; radius: 22 }

                                // None yet
                                ColumnLayout {
                                    visible: ScreenRecorder.recordings.length === 0
                                    anchors.centerIn: parent
                                    width: parent.width - 60
                                    spacing: 6
                                    MaterialSymbol {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "videocam"
                                        iconSize: 36
                                        color: Appearance.colors.colSubtextGlass
                                    }
                                    StyledText {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: Translation.tr("No recordings yet")
                                        font.pixelSize: Appearance.font.pixelSize.normal
                                        font.weight: Font.DemiBold
                                        color: Appearance.colors.colOnLayer0
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.Wrap
                                        text: Translation.tr("They show here once you've made one, and in %1").arg(root.options.folder.replace(/\//g, "/\u2060"))
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtextGlass
                                    }
                                }

                                ColumnLayout {
                                    visible: ScreenRecorder.recordings.length > 0
                                    anchors { fill: parent; margins: 6 }
                                    spacing: 0
                                    Newest {
                                        recording: ScreenRecorder.recordings[0] ?? null
                                    }
                                    ListView { // The rest
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.topMargin: 4
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds
                                        model: ScreenRecorder.recordings.slice(1)
                                        delegate: RecordingRow {}
                                    }
                                    StyledText {
                                        Layout.leftMargin: 8
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 6
                                        text: (ScreenRecorder.recordings.length === 1 ? Translation.tr("1 recording") : Translation.tr("%1 recordings").arg(ScreenRecorder.recordings.length))
                                            + " · " + ScreenRecorder.size(ScreenRecorder.recordingsBytes)
                                            + (ScreenRecorder.saveProgress >= 0 ? " · " + Translation.tr("Saving %1 %").arg(Math.round(ScreenRecorder.saveProgress * 100)) : "")
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtextGlass
                                    }
                                }
                            }
                        }
                    }
                }
                // Its corners resize it (on top of the content; the border past them is Hyprland's)
                Repeater {
                    model: [Qt.TopEdge | Qt.LeftEdge, Qt.TopEdge | Qt.RightEdge, Qt.BottomEdge | Qt.LeftEdge, Qt.BottomEdge | Qt.RightEdge]
                    MouseArea {
                        required property int modelData
                        readonly property bool atRight: modelData & Qt.RightEdge
                        readonly property bool atBottom: modelData & Qt.BottomEdge
                        x: atRight ? card.width - width : 0
                        y: atBottom ? card.height - height : 0
                        width: 18
                        height: 18
                        cursorShape: atRight === atBottom ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                        onPressed: card.Window.window?.startSystemResize(modelData)
                    }
                }
            }

            // ── Its pieces ──
            component Heading: StyledText { // A section's name above its well
                Layout.topMargin: 4
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
            component Hairline: Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 44; rightMargin: 14 }
                height: 1
                color: Appearance.ink(0.07)
            }
            component Levels: Row { // The last few moments' level, the newest on the right
                id: levels
                property var values: []
                property color tint
                spacing: 2
                height: 16
                Repeater {
                    model: 5 // Fixed bars that read their value, not rebuilt with each new level
                    Rectangle {
                        required property int index
                        y: (16 - height) / 2
                        width: 3
                        height: 3 + (levels.values[index] ?? 0) * 13
                        radius: 1.5
                        color: levels.tint
                    }
                }
            }
            // What: a lit round card, its icon on a disc, a line under its name
            component KindCard: RippleButton {
                id: kindCard
                required property var modelData
                readonly property bool chosen: root.options.kind === modelData.id
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 92
                buttonRadius: 26
                padding: 0
                horizontalPadding: 0
                colBackground: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82) : Appearance.ink(0.05)
                colBackgroundHover: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) : Appearance.ink(0.1)
                onClicked: root.options.kind = modelData.id
                Rectangle {
                    anchors.fill: parent
                    radius: 26
                    color: "transparent"
                    border { width: 1; color: kindCard.chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4) : Appearance.colors.colGlassFieldRim }
                }
                contentItem: Item {
                    Column {
                        anchors.centerIn: parent
                        spacing: 3
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 36
                            height: 36
                            radius: 18
                            color: kindCard.chosen ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: kindCard.modelData.icon
                                iconSize: 19
                                fill: 1
                                color: kindCard.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                            }
                        }
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: kindCard.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: kindCard.modelData.line
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                }
            }
            // The sound: its icon, name over its device, the live level, a dot choice
            component SoundRow: RippleButton {
                id: soundRow
                required property var modelData
                required property int index
                readonly property bool chosen: root.options.sound === modelData.id
                readonly property bool afterChosen: index > 0 && win.sounds[index - 1].id === root.options.sound
                readonly property string line: modelData.id === "output" ? root.deviceName(Audio.sink)
                    : modelData.id === "both" ? `${root.deviceName(Audio.sink)} + ${root.deviceName(Audio.source)}`
                    : modelData.id === "app" ? (ScreenRecorder.apps.length > 0 ? Translation.tr("%1 playing").arg(ScreenRecorder.apps.join(", ")) : Translation.tr("Nothing playing right now"))
                    : ""
                readonly property var levels: modelData.id === "output" ? ScreenRecorder.outLevels : modelData.id === "both" ? ScreenRecorder.micLevels : null
                Layout.fillWidth: true
                implicitHeight: 48
                buttonRadius: 22
                padding: 0
                horizontalPadding: 0
                colBackground: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.85) : "transparent"
                colBackgroundHover: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.06)
                onClicked: {
                    root.options.sound = modelData.id;
                    if (modelData.id === "app") ScreenRecorder.listApps();
                }
                Hairline { visible: soundRow.index > 0 && !soundRow.chosen && !soundRow.afterChosen }
                contentItem: RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 12
                    MaterialSymbol {
                        text: soundRow.modelData.icon
                        iconSize: 19
                        fill: 1
                        color: soundRow.chosen ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            Layout.fillWidth: true
                            text: soundRow.modelData.id === "app" && root.options.app !== "" && soundRow.chosen
                                ? Translation.tr("One app: %1").arg(root.options.app) : soundRow.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: soundRow.chosen ? Font.DemiBold : Font.Normal
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            visible: text !== ""
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: soundRow.line
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                    Levels {
                        visible: !!soundRow.levels
                        values: soundRow.levels ?? []
                        tint: soundRow.chosen ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                    }
                    Rectangle { // The dot choice
                        implicitWidth: 18
                        implicitHeight: 18
                        radius: 9
                        color: "transparent"
                        border { width: 2; color: soundRow.chosen ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass }
                        Rectangle {
                            visible: soundRow.chosen
                            anchors.centerIn: parent
                            width: 8
                            height: 8
                            radius: 4
                            color: Appearance.colors.colPrimary
                        }
                    }
                }
            }
            // An option: its icon, name (a line under it if it has one), its control at the end
            component OptionRow: Item {
                id: optionRow
                property string symbol
                property string name
                property string line: ""
                property bool first: false
                default property alias control: end.data
                Layout.fillWidth: true
                implicitHeight: Math.max(46, words.implicitHeight + 14)
                Hairline { visible: !optionRow.first }
                MaterialSymbol {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: optionRow.symbol
                    iconSize: 19
                    fill: 1
                    color: Appearance.colors.colSubtextGlass
                }
                Column {
                    id: words
                    anchors { left: parent.left; leftMargin: 44; right: end.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: optionRow.name
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        visible: text !== ""
                        width: parent.width
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: optionRow.line
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtextGlass
                    }
                }
                Item {
                    id: end
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    width: childrenRect.width
                    height: childrenRect.height
                }
            }
            // Start, as the game page's Play in red: a tinted pill, a solid disc with a glow ring, its name over what it'll do
            component StartButton: RippleButton {
                id: start
                implicitHeight: 56
                buttonRadius: height / 2
                padding: 0
                horizontalPadding: 0
                enabled: !win.appMissing
                opacity: enabled ? 1 : 0.55
                colBackground: ColorUtils.transparentize(Appearance.colors.colError, 0.8)
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colError, 0.72)
                colRipple: ColorUtils.transparentize(Appearance.colors.colError, 0.6)
                onClicked: ScreenRecorder.choose()
                contentItem: Item {
                    Rectangle {
                        id: disc
                        anchors { left: parent.left; leftMargin: 7; verticalCenter: parent.verticalCenter }
                        width: 42
                        height: 42
                        radius: 21
                        color: Appearance.colors.colError
                        scale: start.pressed ? 0.92 : start.hovered ? 1.06 : 1
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        Rectangle { // The glow ring, brighter pointed at
                            anchors { fill: parent; margins: -4 }
                            radius: width / 2
                            z: -1
                            color: ColorUtils.transparentize(Appearance.colors.colError, start.hovered ? 0.62 : 0.8)
                            Behavior on color { ColorAnimation { duration: 150 } }
                        }
                        Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: Appearance.colors.colOnError }
                    }
                    Column {
                        anchors { left: disc.right; leftMargin: 14; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        StyledText {
                            text: root.options.kind === "screen" ? Translation.tr("Start recording")
                                : root.options.kind === "window" ? Translation.tr("Pick a window") : Translation.tr("Pick an area")
                            font.pixelSize: Appearance.font.pixelSize.large
                            font.weight: Font.Bold
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: win.appMissing ? Translation.tr("Pick the app to record first") : win.plan
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtextGlass
                        }
                    }
                }
            }
            // A round button on a recording (Play tinted in the accent, white on dark over a picture)
            component RecDisc: RippleButton {
                id: recDisc
                property string symbol
                property string tip
                property bool lead: false
                property bool overArt: false
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: 15
                padding: 0
                horizontalPadding: 0
                colBackground: overArt ? Qt.rgba(0, 0, 0, 0.5) : lead ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : "transparent"
                colBackgroundHover: overArt ? Qt.rgba(0, 0, 0, 0.65) : lead ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Appearance.ink(0.1)
                contentItem: MaterialSymbol {
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: recDisc.symbol
                    iconSize: 17
                    fill: 1
                    color: recDisc.overArt ? "white" : recDisc.lead ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                }
                StyledToolTip { text: recDisc.tip }
            }
            // The newest: big, Play on it, when and how long on a chip, Edit and Show in its corner
            component Newest: ClippingRectangle {
                id: newest
                property var recording
                property bool copied: false
                Timer { id: newestCopied; interval: 1500; onTriggered: newest.copied = false }
                Layout.fillWidth: true
                implicitHeight: width * 9 / 16
                Layout.maximumHeight: Math.max(120, (parent?.height ?? 0) - 110) // In a wide, short window the rows keep some room
                radius: 16
                color: Appearance.recess(0.3)
                Image {
                    anchors.fill: parent
                    source: newest.recording?.thumb ? `file://${newest.recording.thumb}` : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 512
                    asynchronous: true
                }
                RippleButton {
                    anchors.centerIn: parent
                    implicitWidth: 48
                    implicitHeight: 48
                    buttonRadius: 24
                    padding: 0
                    horizontalPadding: 0
                    colBackground: Qt.rgba(0, 0, 0, 0.5)
                    colBackgroundHover: Qt.rgba(0, 0, 0, 0.65)
                    onClicked: ScreenRecorder.play(newest.recording.file)
                    contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "play_arrow"; iconSize: 28; fill: 1; color: "white" }
                }
                Rectangle {
                    anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
                    width: newestWhen.implicitWidth + 16
                    height: 24
                    radius: 12
                    color: Qt.rgba(0, 0, 0, 0.55)
                    StyledText {
                        id: newestWhen
                        anchors.centerIn: parent
                        text: newest.recording ? `${root.when(newest.recording.modified)} · ${ScreenRecorder.clock(newest.recording.seconds)}` : ""
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: "white"
                    }
                }
                Row {
                    anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                    spacing: 4
                    RecDisc {
                        overArt: true
                        symbol: "movie_edit"
                        tip: Translation.tr("Edit")
                        enabled: ScreenRecorder.saveProgress < 0 && (newest.recording?.seconds ?? 0) >= 2
                        onClicked: ScreenRecorder.editFile = newest.recording.file
                    }
                    RecDisc {
                        overArt: true
                        symbol: newest.copied ? "check" : "content_copy"
                        tip: Translation.tr("Copy, to paste in a chat")
                        onClicked: { ScreenRecorder.copy(newest.recording.file); newest.copied = true; newestCopied.restart(); }
                    }
                    RecDisc { // A link to it through Immich, copied (while it goes up, the cloud, then a tick). With Immich set up
                        overArt: true
                        readonly property string file: newest.recording?.file ?? ""
                        readonly property bool going: ScreenRecorder.sharing === file
                        visible: ScreenRecorder.canShare
                        enabled: !going && ScreenRecorder.sharing === ""
                        symbol: going ? "cloud_upload" : ScreenRecorder.shared === file ? "check" : "link"
                        tip: going ? Translation.tr("Uploading to Immich…") : Translation.tr("Share a link (Immich)")
                        onClicked: ScreenRecorder.share(file)
                    }
                    RecDisc { overArt: true; symbol: "folder_open"; tip: Translation.tr("Show in folder"); onClicked: ScreenRecorder.show(newest.recording.file) }
                    RecDisc { overArt: true; symbol: "delete"; tip: Translation.tr("Move to the Trash"); onClicked: win.trash(newest.recording.file) }
                }
            }
            // One of the rest: its frame, name over when · length · size, Play, Edit, Show
            component RecordingRow: Item {
                id: recRow
                required property var modelData
                required property int index
                property bool copied: false
                Timer { id: rowCopied; interval: 1500; onTriggered: recRow.copied = false }
                width: ListView.view.width
                implicitHeight: 56
                Hairline { visible: recRow.index > 0; anchors.leftMargin: 8; anchors.rightMargin: 8 }
                ClippingRectangle {
                    id: frame
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 70
                    height: 40
                    radius: 8
                    color: Appearance.recess(0.3)
                    Image {
                        anchors.fill: parent
                        source: recRow.modelData.thumb ? `file://${recRow.modelData.thumb}` : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 140
                        asynchronous: true
                    }
                }
                Column {
                    anchors { left: frame.right; leftMargin: 10; right: actions.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        // Named by the recorder ("Recording 2026-12-21 21-38-20"): just "Recording", its time is on the line below
                        text: recRow.modelData.name.replace(/^Recording \d{4}-\d\d-\d\d \d\d-\d\d-\d\d/, Translation.tr("Recording"))
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: [root.when(recRow.modelData.modified), ScreenRecorder.clock(recRow.modelData.seconds), ScreenRecorder.size(recRow.modelData.bytes)].join(" · ")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtextGlass
                    }
                }
                Row {
                    id: actions
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    spacing: 0
                    RecDisc { lead: true; symbol: "play_arrow"; tip: Translation.tr("Play"); onClicked: ScreenRecorder.play(recRow.modelData.file) }
                    RecDisc {
                        symbol: "movie_edit"
                        tip: Translation.tr("Edit")
                        enabled: ScreenRecorder.saveProgress < 0 && recRow.modelData.seconds >= 2
                        onClicked: ScreenRecorder.editFile = recRow.modelData.file
                    }
                    RecDisc {
                        symbol: recRow.copied ? "check" : "content_copy"
                        tip: Translation.tr("Copy, to paste in a chat")
                        onClicked: { ScreenRecorder.copy(recRow.modelData.file); recRow.copied = true; rowCopied.restart(); }
                    }
                    RecDisc { // A link to it through Immich, copied (while it goes up, the cloud, then a tick). With Immich set up
                        readonly property string file: recRow.modelData.file
                        readonly property bool going: ScreenRecorder.sharing === file
                        visible: ScreenRecorder.canShare
                        enabled: !going && ScreenRecorder.sharing === ""
                        symbol: going ? "cloud_upload" : ScreenRecorder.shared === file ? "check" : "link"
                        tip: going ? Translation.tr("Uploading to Immich…") : Translation.tr("Share a link (Immich)")
                        onClicked: ScreenRecorder.share(file)
                    }
                    RecDisc { symbol: "folder_open"; tip: Translation.tr("Show in folder"); onClicked: ScreenRecorder.show(recRow.modelData.file) }
                    RecDisc { symbol: "delete"; tip: Translation.tr("Move to the Trash"); onClicked: win.trash(recRow.modelData.file) }
                }
            }
        }
    }

    // ── Picking a window or an area, on the live screen ──
    Loader {
        active: ScreenRecorder.picking !== ""
        sourceComponent: PickWindow { screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0] }
    }
}
