pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

/**
 * The screen recorder's window (RecorderService records), opened by Super+Shift+R or app search, in flat joined pieces:
 * the one picked is solid, what's on is tinted with a tick. On the left, what to record, the sound (with a row under it:
 * the device and its live level, or the apps playing, to pick one) and your mic, the options, and Start. On the right,
 * your recordings (RecordingsList). Editing one fills the window with the editor (RecordingEditor). A window or a new area
 * is then picked on the live screen (PickWindow); an area recorded before starts again from here.
 * It floats (a built-in window rule matches its title), dragged by any empty part or with Super. Esc, the ✕ or closing
 * the window shuts it; Super+Shift+R again stops a recording. The bar's capsule (modules/bar/RecordingIndicator) shows the rest.
 */
Scope {
    id: root
    readonly property var options: Config.options.recorder

    readonly property alias service: rec
    RecorderService { id: rec }

    // A short name for a sound device: "Speakers", "Built-in mic", "HDMI" for the laptop's own, else its own (as the
    // control centre's Sound page)
    function deviceName(node) {
        const name = node?.description || node?.nickname || node?.name || "";
        if (/^Built-in Audio/i.test(name))
            return /hdmi|displayport/i.test(name) ? "HDMI" : node?.isSink ? Translation.tr("Speakers") : Translation.tr("Built-in mic");
        return StringUtils.quietCaps(name.replace(/\s+((Analog|Digital)\s+)?(Stereo|Mono)\b.*$/i, "")
            .replace(/(\s+(Wireless|Gaming|USB|Receiver|Dongle|Adapter|Audio))+\s*$/i, ""));
    }

    Loader {
        active: rec.cardOpen
        sourceComponent: FloatingWindow {
            id: win
            title: rec.windowTitle
            // Shown once laid out: Hyprland centres a window by the size it first maps at
            visible: false
            Component.onCompleted: { rec.listApps(); Qt.callLater(() => { win.visible = true; }); }
            // Its own size at the least (the left column sets the height: the recordings fit beside it), larger by its
            // corners or Hyprland's border, the recordings well taking the room
            readonly property size fit: Qt.size(880, head.implicitHeight + content.spacing + left.implicitHeight + 36)
            implicitWidth: fit.width
            implicitHeight: fit.height
            minimumSize: fit
            readonly property bool glass: true // The rows' look in a glass window (RippleButtonWithIcon…)
            color: Appearance.colors.colWindowGlass
            onClosed: rec.cardOpen = false // Closed by Hyprland (Super+Q…)

            readonly property var kinds: [
                { id: "area", icon: "crop_free", name: Translation.tr("Area") },
                { id: "window", icon: "select_window", name: Translation.tr("Window") },
                { id: "screen", icon: "desktop_windows", name: Translation.tr("Screen") }
            ]
            readonly property var sounds: [
                { id: "none", icon: "volume_off", name: Translation.tr("None") },
                { id: "output", icon: "volume_up", name: Translation.tr("All of it") },
                { id: "app", icon: "graphic_eq", name: Translation.tr("One app") },
                { id: "allbut", icon: "voice_over_off", name: Translation.tr("All but one") }
            ]
            function step(list, current, by) {
                const i = list.findIndex(k => k.id === current);
                return list[Math.max(0, Math.min(list.length - 1, i + by))].id;
            }
            readonly property bool picksApp: root.options.sound === "app" || root.options.sound === "allbut"
            readonly property bool appMissing: picksApp && root.options.app === ""
            readonly property bool again: root.options.kind === "area" && !!rec.lastArea // Start records the last area
            // When it starts, on Start's line
            readonly property string starts: root.options.countdown > 0 ? Translation.tr("in %1 s").arg(root.options.countdown) : Translation.tr("at once")
            // The recording being edited, the editor filling the window (rec.editFile: the notification's Edit opens it too)
            readonly property var edited: rec.recordings.find(r => r.file === rec.editFile) ?? null

            Item {
                id: card
                anchors.fill: parent
                focus: true
                MouseArea { // Its empty parts move the window
                    anchors.fill: parent
                    onPressed: { card.forceActiveFocus(); card.Window.window?.startSystemMove(); } // A name being typed is kept
                }
                EdgeLight { anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 120; rightMargin: 120 } strength: 0.4 }
                Keys.onPressed: event => {
                    const o = root.options;
                    if (event.key === Qt.Key_Escape) { if (rec.editFile !== "") rec.editFile = ""; else rec.cardOpen = false; }
                    else if (win.edited) return; // The rest is for what to record: Enter would start one and lose the edit
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { if (!win.appMissing) rec.choose(); }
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
                            text: win.edited ? Translation.tr("Edit · %1").arg(rec.shownName(win.edited.name, rec.when(win.edited.modified)))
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
                            onClicked: rec.cardOpen = false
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
                            recorder: rec
                            file: win.edited?.file ?? ""
                            focus: true
                            onFinished: rec.editFile = ""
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

                            Strip {
                                options: win.kinds
                                current: root.options.kind
                                pieceHeight: 64
                                onPicked: id => root.options.kind = id
                            }

                            Heading { text: Translation.tr("Sound") }
                            ColumnLayout {
                                spacing: 2
                                Strip {
                                    options: win.sounds
                                    current: root.options.sound
                                    joinedBelow: true
                                    onPicked: id => { root.options.sound = id; rec.listApps(); }
                                }
                                SoundDetails {}
                                Piece { // Your mic, with whatever sound
                                    Layout.fillWidth: true
                                    implicitHeight: 44
                                    ends: "bl br"
                                    lit: root.options.mic
                                    onClicked: root.options.mic = !root.options.mic
                                    contentItem: RowWords {
                                        symbol: "mic"
                                        name: Translation.tr("Your mic too")
                                        line: !Audio.source ? Translation.tr("No mic found") : root.deviceName(Audio.source)
                                            + (Audio.source.audio?.muted ? " · " + Translation.tr("muted") : "")
                                        lit: root.options.mic
                                        Levels { values: rec.micLevels; tint: root.options.mic ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass }
                                        StyledSwitch {
                                            anchors.verticalCenter: parent.verticalCenter
                                            enabled: false // The whole row is the button
                                            sizeScale: 0.52
                                            checked: root.options.mic
                                        }
                                    }
                                }
                            }

                            Heading { text: Translation.tr("Options") }
                            ColumnLayout {
                                spacing: 2
                                FlatPiece {
                                    Layout.fillWidth: true
                                    implicitHeight: 44
                                    topLeftRadius: 18
                                    topRightRadius: 18
                                    RowWords {
                                        anchors.fill: parent
                                        symbol: "timer"
                                        name: Translation.tr("Count first")
                                        Numbers {
                                            values: [0, 3, 5, 10]
                                            current: root.options.countdown
                                            tip: n => n === 0 ? Translation.tr("Starts at once") : Translation.tr("%1 seconds before it starts").arg(n)
                                            onPicked: n => root.options.countdown = n
                                        }
                                    }
                                }
                                FlatPiece {
                                    Layout.fillWidth: true
                                    implicitHeight: 44
                                    RowWords {
                                        anchors.fill: parent
                                        symbol: "speed"
                                        name: Translation.tr("Frame rate")
                                        Numbers { // The usual ones, up to the screen's own. Settings has them all
                                            values: [30, 60, 120, FrameRates.screenRate].filter((n, i, all) => n <= FrameRates.screenRate && all.indexOf(n) === i)
                                            current: root.options.fps
                                            tip: n => FrameRates.fpsLine(n)
                                            onPicked: n => root.options.fps = n
                                        }
                                    }
                                }
                                RowLayout {
                                    spacing: 2
                                    Toggle {
                                        ends: "bl"
                                        symbol: "arrow_selector_tool"
                                        name: Translation.tr("Pointer")
                                        tip: Translation.tr("Shows your pointer in the video")
                                        lit: root.options.cursor
                                        onClicked: root.options.cursor = !root.options.cursor
                                    }
                                    Toggle {
                                        ends: "br"
                                        symbol: "notifications_off"
                                        name: Translation.tr("No pop-ups")
                                        tip: Translation.tr("Holds notifications back while it records")
                                        lit: root.options.holdNotifications
                                        onClicked: root.options.holdNotifications = !root.options.holdNotifications
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true } // Start stays at the foot as the window grows
                            RowLayout {
                                Layout.topMargin: 2
                                spacing: 2
                                StartButton { Layout.fillWidth: true }
                                Piece { // Another area than the last
                                    visible: win.again
                                    enabled: !win.appMissing
                                    implicitWidth: drawRow.implicitWidth + 36
                                    implicitHeight: 52
                                    ends: "tr br"
                                    lit: true
                                    tone: Appearance.colors.colError
                                    onClicked: rec.choose(true)
                                    contentItem: Item {
                                        Row {
                                            id: drawRow
                                            anchors.centerIn: parent
                                            spacing: 8
                                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "crop_free"; iconSize: 19; color: Appearance.colors.colOnLayer0 }
                                            StyledText {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: Translation.tr("Draw new")
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                font.weight: Font.DemiBold
                                                color: Appearance.colors.colOnLayer0
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── Right: the recordings ──
                        RecordingsList {
                            recorder: rec
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            onRenamingChanged: if (renaming === "") card.forceActiveFocus()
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
            component Levels: Row { // The last few moments' level, the newest on the right
                id: levels
                property var values: []
                property color tint
                anchors.verticalCenter: parent?.verticalCenter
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
            component Strip: RowLayout { // Choices side by side, icon over name, the picked one solid
                id: strip
                property var options
                property string current
                property real pieceHeight: 58
                property bool joinedBelow: false // A row under it: its foot isn't round
                signal picked(string id)
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: strip.options
                    Piece {
                        id: choice
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: strip.pieceHeight
                        solid: strip.current === modelData.id
                        ends: (index === 0 ? strip.joinedBelow ? "tl " : "tl bl " : "") + (index === strip.options.length - 1 ? strip.joinedBelow ? "tr" : "tr br" : "")
                        onClicked: strip.picked(modelData.id)
                        contentItem: Item {
                            Column {
                                anchors.centerIn: parent
                                spacing: 2
                                MaterialSymbol {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: choice.modelData.icon
                                    iconSize: 21
                                    fill: 1
                                    color: choice.ink
                                }
                                StyledText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: choice.modelData.name
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: Font.DemiBold
                                    color: choice.ink
                                }
                            }
                        }
                    }
                }
            }
            component RowWords: Item { // A row's icon, name (a line under it if it has one), what's at its end
                id: rowWords
                property string symbol
                property string name
                property string line: ""
                property bool lit: false
                default property alias end: endRow.data
                MaterialSymbol {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: rowWords.symbol
                    iconSize: 19
                    fill: 1
                    color: rowWords.lit ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                }
                Column {
                    anchors { left: parent.left; leftMargin: 46; right: endRow.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: rowWords.name
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: rowWords.lit ? Font.DemiBold : Font.Normal
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        visible: text !== ""
                        width: parent.width
                        elide: Text.ElideRight
                        text: rowWords.line
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtextGlass
                    }
                }
                Row {
                    id: endRow
                    anchors { right: parent.right; rightMargin: 12; top: parent.top; bottom: parent.bottom }
                    spacing: 12
                }
            }
            // Under the sound: what's heard and its level, or the apps playing, to pick the one. The same height for all
            component SoundDetails: FlatPiece {
                Layout.fillWidth: true
                implicitHeight: 44
                RowWords {
                    id: details
                    anchors.fill: parent
                    readonly property string sound: root.options.sound
                    // The picked one stays, playing now or not
                    readonly property var apps: !win.picksApp ? [] : root.options.app === "" || rec.apps.includes(root.options.app) ? rec.apps : [root.options.app, ...rec.apps]
                    symbol: sound === "none" ? "volume_off" : win.picksApp ? win.sounds.find(s => s.id === sound)?.icon ?? "" : "headphones"
                    name: sound === "none" ? Translation.tr("No sound from this computer") : sound === "app" ? Translation.tr("Record")
                        : sound === "allbut" ? Translation.tr("Leave out") : root.deviceName(Audio.sink)
                    line: sound === "output" ? Translation.tr("Everything this computer plays")
                        : win.picksApp && apps.length === 0 ? Translation.tr("No app is playing right now") : ""
                    Levels { visible: details.sound === "output"; values: rec.outLevels; tint: Appearance.colors.colPrimary }
                    Flickable { // More apps than fit: dragged or scrolled along
                        id: appFlick
                        visible: details.apps.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(contentWidth, 270)
                        height: 28
                        contentWidth: appRow.implicitWidth
                        clip: contentWidth > width
                        boundsBehavior: Flickable.StopAtBounds
                        WheelHandler {
                            onWheel: event => appFlick.contentX = Math.max(0, Math.min(appFlick.contentWidth - appFlick.width, appFlick.contentX - event.angleDelta.y / 2))
                        }
                        Row {
                            id: appRow
                            spacing: 2
                            Repeater {
                                model: details.apps
                                Piece {
                                    id: appPiece
                                    required property string modelData
                                    required property int index
                                    readonly property var entry: AppSearch.appEntry([modelData])
                                    implicitWidth: appName.x + appName.width + 12
                                    implicitHeight: 28
                                    endRadius: 10
                                    ends: (index === 0 ? "tl bl " : "") + (index === details.apps.length - 1 ? "tr br" : "")
                                    solid: root.options.app === modelData
                                    onClicked: root.options.app = modelData
                                    contentItem: Item {
                                        Image {
                                            id: appIcon
                                            x: 8
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 18
                                            height: 18
                                            sourceSize: Qt.size(36, 36)
                                            source: Quickshell.iconPath(appPiece.entry?.icon || AppSearch.guessIcon(appPiece.modelData), "application-x-executable")
                                        }
                                        StyledText {
                                            id: appName
                                            x: 32
                                            width: Math.min(implicitWidth, 120)
                                            anchors.verticalCenter: parent.verticalCenter
                                            elide: Text.ElideRight
                                            text: AppSearch.appName([appPiece.modelData])
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            font.weight: appPiece.solid ? Font.DemiBold : Font.Normal
                                            color: appPiece.ink
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            component Numbers: Row { // A number picked from a few. One set in Settings that isn't among them joins them
                id: numbers
                property var values
                property int current
                property var tip
                signal picked(int n)
                readonly property var shown: values.includes(current) ? values : [...values, current].sort((a, b) => a - b)
                anchors.verticalCenter: parent?.verticalCenter
                spacing: 2
                Repeater {
                    model: numbers.shown
                    Piece {
                        id: number
                        required property int modelData
                        required property int index
                        implicitWidth: 38
                        implicitHeight: 28
                        endRadius: 10
                        ends: (index === 0 ? "tl bl " : "") + (index === numbers.shown.length - 1 ? "tr br" : "")
                        solid: numbers.current === modelData
                        onClicked: numbers.picked(modelData)
                        contentItem: StyledText {
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: number.modelData
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: number.solid ? Font.DemiBold : Font.Normal
                            color: number.ink
                        }
                        StyledToolTip { text: numbers.tip(number.modelData) }
                    }
                }
            }
            component Toggle: Piece { // On or off: tinted with a tick when on
                id: toggle
                property string symbol
                property string name
                property string tip
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 44
                contentItem: RowWords {
                    symbol: toggle.symbol
                    name: toggle.name
                    lit: toggle.lit
                    MaterialSymbol {
                        visible: toggle.lit
                        anchors.verticalCenter: parent.verticalCenter
                        text: "check"
                        iconSize: 19
                        color: Appearance.colors.colPrimary
                    }
                }
                StyledToolTip { text: toggle.tip }
            }
            // Start: a solid red piece with the record dot, joined to its name over when it starts. One button
            component StartButton: RippleButton {
                id: start
                implicitHeight: 52
                padding: 0
                horizontalPadding: 0
                rippleEnabled: false // It'd run over the gap between the two
                colBackground: "transparent"
                colBackgroundHover: "transparent"
                enabled: !win.appMissing
                onClicked: rec.choose(false)
                contentItem: Item {
                    Rectangle {
                        id: lead
                        width: 58
                        height: parent.height
                        radius: 5
                        topLeftRadius: 18
                        bottomLeftRadius: 18
                        color: Appearance.colors.colError
                        Rectangle {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            radius: 8
                            color: Appearance.colors.colOnError
                            scale: start.down ? 0.85 : start.hovered ? 1.15 : 1
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }
                    }
                    Rectangle {
                        anchors { left: lead.right; leftMargin: 2; right: parent.right; top: parent.top; bottom: parent.bottom }
                        radius: 5
                        topRightRadius: win.again ? 5 : 18
                        bottomRightRadius: topRightRadius
                        color: ColorUtils.transparentize(Appearance.colors.colError, start.hovered ? 0.72 : 0.8)
                        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colError, 0.68) }
                        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                        Column {
                            anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: win.again ? Translation.tr("Same area again") : root.options.kind === "screen" ? Translation.tr("Start recording")
                                    : root.options.kind === "window" ? Translation.tr("Pick a window") : Translation.tr("Draw an area")
                                font.pixelSize: Appearance.font.pixelSize.normal
                                font.weight: Font.Bold
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: win.appMissing ? Translation.tr("Pick the app first")
                                    : win.again ? `${rec.lastAreaSize} · ${win.starts}`
                                    : root.options.kind === "screen" ? `${Quickshell.screens.length > 1 ? Hyprland.focusedMonitor?.name ?? "" : Translation.tr("Screen")} · ${win.starts}`
                                    : Translation.tr("Then it starts %1").arg(win.starts)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Picking a window or an area, on the live screen ──
    Loader {
        active: rec.picking !== ""
        sourceComponent: PickWindow { recorder: rec; screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0] }
    }
}
