import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

// Right-click menu of a tray icon. Drops out of the bar under the icon as a gooey drawer, like the other bar drawers
// (BarDrawerPopup.qml). Three pieces joined 3 px apart, like a notification's card and actions: the app's line in an
// accent tint (its icon on a disc in an accent ring, its name, its status in a solid capsule), its entries on a card
// with the row you're on solid accent, gliding between them (SysTrayMenuEntry; a few choices as one segmented capsule,
// SysTrayMenuChoices; common words get an icon, Steam's recent games theirs and what's up with them), then Open (solid
// accent) and the app's Quit (red) at the foot, always in the same place. Submenus open in place, the app's line
// becoming Back with where you are.
PanelWindow {
    id: root
    required property QsMenuHandle trayItemMenuHandle
    property string appTitle: "" // Shown as the header (with appIcon)
    property string appIcon: ""
    property string appStatus: "" // The app's own status line (its tooltip's description), if any
    property var trayItem: null // Open: the same as left-clicking its icon
    property real centerX: 0 // The icon's centre in the bar's window, set by SysTrayItem
    signal menuClosed
    signal menuOpened(qsWindow: var) // Correct type is QsWindow, but QML does not like that

    readonly property real sideMargin: 40 // Room for the gooey joins beside the drawer
    readonly property real padding: 10
    readonly property real bottomRadius: 32 // The drawer's foot corners, round the foot's pieces
    readonly property real hiddenExtra: 60
    readonly property real barBottom: GlobalStates.drawerTopOn(screen) // Below the bar, or near the top without one
    // Content size, animated when a submenu opens or closes (but not while the menu first fills in)
    property real contentWidth: stackView.implicitWidth
    property real contentHeight: stackView.implicitHeight
    Behavior on contentWidth {
        enabled: root.contentSettled && root.offsetScale <= 0
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }
    Behavior on contentHeight {
        enabled: root.contentSettled && root.offsetScale <= 0
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }
    readonly property real panelWidth: contentWidth + padding * 2
    readonly property real fullHeight: contentHeight + padding * 2

    // ── Icons for entries that come without one, by what they say ──
    readonly property var symbols: [
        [/^(app )?(settings|preferences|options)\b/, "settings"], [/^store\b/, "storefront"], [/^library\b/, "grid_view"],
        [/^community\b/, "groups"], [/^friends\b/, "chat"], [/^big picture\b/, "tv"], [/^steamvr\b/, "view_in_ar"],
        [/^about\b/, "info"], [/^help\b/, "help"], [/^(check for )?updates?\b/, "update"], [/^repair\b/, "build"],
        [/^reset\b/, "restart_alt"], [/^(restart|relaunch|reload|refresh)\b/, "refresh"], [/^(show|open)\b/, "open_in_new"],
        [/^(hide|minimi[sz]e)\b/, "visibility_off"], [/^mute\b/, "volume_off"], [/^pause\b/, "pause"],
        [/^(resume|play)\b/, "play_arrow"], [/^lock\b/, "lock"], [/^(log|sign) ?out\b/, "logout"], [/^(new|add)\b/, "add"]
    ]
    function symbolFor(entry) {
        if (entry.icon.length > 0 || entry.buttonType !== QsMenuButtonType.None) return "";
        const words = (entry.text ?? "").trim().toLowerCase();
        return symbols.find(s => s[0].test(words))?.[1] ?? "";
    }
    // Steam's recent games, by name: { icon, state } (scripts/game-launcher/steam_tray_games.py), looked up as it opens
    property var games: ({})
    Process {
        running: root.visible && root.trayItem?.id === "steam"
        command: ["python3", "-I", Quickshell.shellPath("scripts/game-launcher/steam_tray_games.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.games = JSON.parse(text); } catch (e) { root.games = {}; }
            }
        }
    }

    readonly property real maxRowsHeight: Math.max(200, (screen?.height ?? 1080) - barBottom - 230) // The header and foot, and room under it

    // Apps send their menu entries over D-Bus a moment after it opens (Steam in several batches), so
    // the size keeps changing at first. Wait until it has held still briefly before sliding out,
    // or the drawer jumps and the rows shift while it moves
    property bool contentSettled: false
    Timer {
        id: settleTimer
        interval: 70
        onTriggered: root.contentSettled = true
    }
    Timer { // Don't wait forever on an app that keeps changing its menu
        interval: 350
        running: root.visible && !root.contentSettled
        onTriggered: root.contentSettled = true
    }
    Connections {
        target: stackView
        enabled: root.visible && !root.contentSettled
        function onImplicitWidthChanged() { settleTimer.restart(); }
        function onImplicitHeightChanged() { settleTimer.restart(); }
    }

    readonly property bool ready: readiness.ready // Slide only once the window is on screen (resets when hidden)
    property bool wanted: false

    // 0 = out, 1 = tucked under the bar
    property real offsetScale: (wanted && ready && contentSettled) ? 0 : 1
    Behavior on offsetScale {
        NumberAnimation {
            duration: root.wanted ? Appearance.animationCurves.drawerOpenDuration : Appearance.animationCurves.drawerCloseDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.wanted ? Appearance.animationCurves.drawerOpen : Appearance.animationCurves.drawerClose
        }
    }
    onOffsetScaleChanged: if (offsetScale >= 1 && !wanted && visible) finishClose()
    readonly property real drawerTop: -(fullHeight + hiddenExtra) * offsetScale
    readonly property real drawerY: Math.min(0, drawerTop)
    readonly property real drawerHeight: fullHeight + Math.max(0, drawerTop) // Overshoot stretches
    readonly property real visibleHeight: Math.max(0, drawerY + drawerHeight)

    function open() {
        settleTimer.restart();
        root.visible = true;
        root.wanted = true;
        root.menuOpened(root);
    }
    function close() { // Slides back in; finishClose() runs once it's under the bar
        if (!root.wanted) return;
        root.wanted = false;
        if (root.offsetScale >= 1) finishClose();
    }
    function finishClose() {
        root.visible = false;
        root.contentSettled = false;
        while (stackView.depth > 1)
            stackView.pop();
        root.menuClosed();
    }

    visible: false
    color: "transparent"
    anchors { top: !GlobalStates.barAtBottom; bottom: GlobalStates.barAtBottom; left: true }
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "quickshell:trayMenu"
    WlrLayershell.layer: GlobalStates.drawerLayer(screen)
    implicitWidth: panelWidth + sideMargin * 2
    implicitHeight: Math.ceil(fullHeight * 1.12) // Headroom for the overshoot stretch
    margins {
        bottom: GlobalStates.barAtBottom ? root.barBottom : 0 // Or right above it, along the bottom
        top: GlobalStates.barAtBottom ? 0 : root.barBottom // Directly below the bar
        left: { // centerX is in the bar's window, set in on an ultrawide: under the icon, within the bar
            const inset = GlobalStates.barInsetOn(root.screen);
            return Math.max(inset, Math.min(inset + root.centerX - root.implicitWidth / 2, (root.screen?.width ?? 0) - inset - root.implicitWidth));
        }
    }
    mask: Region { item: maskArea }

    Item {
        id: maskArea
        x: root.sideMargin
        y: GlobalStates.barAtBottom ? root.height - height : 0
        width: root.panelWidth
        height: root.visibleHeight
    }

    Item {
        id: stage
        anchors.fill: parent
        clip: true
        transform: BarSideFlip { size: stage.height } // Bar along the bottom: rises from it

        DrawerReadiness {
            id: readiness
            active: root.visible
        }
        DrawerBackground { // Shared with the other drawers. Made with the window (it's created per right-click),
            // so the blob is there for the first frame instead of the unjoined fallback
            id: background
            followBar: true // A card while there's no bar (a fullscreen game)
            anchors.fill: parent
            screenWidth: root.screen?.width ?? 0
            windowScreenX: root.margins.left
            drawerX: root.sideMargin
            drawerY: root.drawerY
            drawerWidth: root.panelWidth
            drawerHeight: root.drawerHeight
            drawerRadius: Math.min(root.bottomRadius, root.visibleHeight / 2)
            fallbackRadius: root.bottomRadius
        }

        Item {
            id: contentHolder
            x: root.sideMargin + root.padding
            y: root.drawerY + root.padding
            width: root.contentWidth
            height: root.contentHeight
            clip: root.contentWidth !== stackView.implicitWidth || root.contentHeight !== stackView.implicitHeight // While resizing for a submenu
            opacity: 1 - root.offsetScale
            transform: [
                BarSideFlip { size: contentHolder.height }, // Upright in a flipped stage
                Matrix4x4 { matrix: background.deformMatrix } // Wobble with the blob
            ]
            MouseArea { // Back / right click inside a submenu goes up a level
                anchors.fill: parent
                acceptedButtons: Qt.BackButton | Qt.RightButton
                onPressed: event => {
                    if (stackView.depth > 1) stackView.pop();
                }
            }
            StackView {
                id: stackView
                anchors.fill: parent
                pushEnter: NoAnim {}
                pushExit: NoAnim {}
                popEnter: NoAnim {}
                popExit: NoAnim {}
                implicitWidth: currentItem.implicitWidth
                implicitHeight: currentItem.implicitHeight
                initialItem: SubMenu {
                    handle: root.trayItemMenuHandle
                }
            }
        }
    }
    component NoAnim: Transition {
        NumberAnimation {
            duration: 0
        }
    }
    component SubMenu: ColumnLayout {
        id: submenu
        required property QsMenuHandle handle
        property bool isSubMenu: false
        property bool shown: false
        opacity: shown ? 1 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Component.onCompleted: shown = true
        StackView.onActivating: shown = true
        StackView.onDeactivating: shown = false
        StackView.onRemoved: destroy()
        QsMenuOpener {
            id: menuOpener
            menu: submenu.handle
        }
        property string title: "" // A submenu's: the entry it came from
        spacing: 3
        // ── What's shown, and how ──
        readonly property var entries: menuOpener.children.values
        // The app's own way out, at the foot instead (the last one, if it has several)
        readonly property var quitEntry: submenu.isSubMenu ? null
            : entries.filter(e => !e.isSeparator && !e.hasChildren && /^(quit|exit)\b/i.test(e.text ?? "")).pop() ?? null
        readonly property bool canOpen: !submenu.isSubMenu && root.trayItem !== null && !(root.trayItem?.onlyMenu ?? false)
        // The app's own "Open" (Proton Pass, Vesktop): the foot's Open is that one then
        readonly property var openEntry: !submenu.canOpen ? null
            : entries.find(e => !e.isSeparator && !e.hasChildren && e.enabled !== false
                                && [`open ${root.appTitle}`.toLowerCase(), "open"].includes((e.text ?? "").toLowerCase())) ?? null
        // The top level's disabled "app name" row duplicates the header
        function isRow(e) {
            return !e.isSeparator && e !== submenu.quitEntry && e !== submenu.openEntry
                && !(!submenu.isSubMenu && root.appTitle.length > 0 && e.enabled === false && e.text === root.appTitle);
        }
        // Each entry's part: "row", "separator" (only between rows), "choices" (the first of two or three radio
        // entries side by side with short names), "" (not shown, or among those choices)
        readonly property var parts: {
            const list = submenu.entries;
            const out = list.map(e => submenu.isRow(e) ? "row" : "");
            const isRadio = e => e.buttonType === QsMenuButtonType.RadioButton && !e.hasChildren;
            for (let i = 0; i < list.length; i++) {
                if (out[i] !== "row" || !isRadio(list[i])) continue;
                let end = i;
                while (end + 1 < list.length && out[end + 1] === "row" && isRadio(list[end + 1])) end++;
                const run = list.slice(i, end + 1);
                if (run.length > 1 && run.length < 4 && run.every(e => e.enabled !== false && (e.text ?? "").length <= 32 / run.length)) {
                    out[i] = "choices";
                    for (let k = i + 1; k <= end; k++) out[k] = "";
                }
                i = end;
            }
            let pending = -1, any = false; // A separator shows once there's a row on both sides of it
            for (let i = 0; i < list.length; i++) {
                if (list[i].isSeparator) { if (any && pending < 0) pending = i; }
                else if (out[i] !== "") {
                    if (pending >= 0) out[pending] = "separator";
                    pending = -1;
                    any = true;
                }
            }
            return out;
        }
        // Up to where Steam's recent games go: its first section, when one of the games it has is there
        readonly property int gamesEnd: {
            if (submenu.isSubMenu) return 0;
            const end = submenu.entries.findIndex(e => e.isSeparator);
            return submenu.entries.slice(0, Math.max(0, end)).some(e => root.games[e.text] !== undefined) ? end : 0;
        }
        function choicesFrom(i) {
            let end = i + 1;
            while (end < submenu.entries.length && submenu.isRow(submenu.entries[end])
                   && submenu.entries[end].buttonType === QsMenuButtonType.RadioButton && submenu.parts[end] === "") end++;
            return submenu.entries.slice(i, end);
        }
        // Three pieces joined 3 px apart: the app's line, its entries, then Open and Quit
        readonly property bool hasHead: submenu.isSubMenu || root.appTitle.length > 0
        readonly property bool hasRows: submenu.parts.some(p => p !== "")
        readonly property bool hasFoot: submenu.canOpen || submenu.quitEntry !== null
        Rectangle { // The app (its icon in a solid accent disc, name, status), or in a submenu Back and where you are
            visible: submenu.hasHead
            Layout.fillWidth: true
            implicitWidth: headRow.implicitWidth + 22
            implicitHeight: 50
            topLeftRadius: 20
            topRightRadius: 20
            bottomLeftRadius: submenu.hasRows || submenu.hasFoot ? 6 : 20
            bottomRightRadius: bottomLeftRadius
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
            RowLayout {
                id: headRow
                anchors { fill: parent; leftMargin: 10; rightMargin: 12 }
                spacing: 9
                Rectangle { // The app's icon on a dark disc in an accent ring (tray icons are often white: a solid accent disc hid them)
                    visible: !submenu.isSubMenu
                    implicitWidth: 30
                    implicitHeight: 30
                    radius: 15
                    color: Appearance.m3colors.m3background
                    border { width: 1.5; color: Appearance.colors.colPrimary }
                    IconImage {
                        anchors.centerIn: parent
                        source: root.appIcon
                        implicitSize: 20
                        asynchronous: true
                        mipmap: true
                    }
                }
                RippleButton { // Back, in a submenu
                    visible: submenu.isSubMenu
                    implicitWidth: 30
                    implicitHeight: 30
                    buttonRadius: 15
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colOnPrimary, 0.85)
                    colRipple: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.7)
                    downAction: () => stackView.pop()
                    StyledToolTip { text: Translation.tr("Back") }
                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        text: "chevron_left"
                        iconSize: 20
                        color: Appearance.colors.colOnPrimary
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        text: submenu.isSubMenu ? submenu.title : root.appTitle
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.Bold
                        color: Appearance.colors.colInk
                    }
                    StyledText { // A submenu: which app
                        Layout.fillWidth: true
                        visible: submenu.isSubMenu && text !== ""
                        text: root.appTitle
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtextGlass
                    }
                }
                Rectangle { // Its status line, in a solid capsule
                    visible: !submenu.isSubMenu && root.appStatus !== ""
                    Layout.maximumWidth: 130
                    implicitWidth: statusText.implicitWidth + 16
                    implicitHeight: 20
                    radius: 10
                    color: Appearance.colors.colPrimary
                    StyledText {
                        id: statusText
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: root.appStatus
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnPrimary
                    }
                }
            }
        }
        Rectangle { // The app's entries, on a card
            Layout.fillWidth: true
            visible: submenu.hasRows
            implicitWidth: rows.implicitWidth + 12
            implicitHeight: Math.min(rows.implicitHeight + 12, root.maxRowsHeight)
            topLeftRadius: submenu.hasHead ? 6 : 20
            topRightRadius: topLeftRadius
            bottomLeftRadius: submenu.hasFoot ? 6 : 20
            bottomRightRadius: bottomLeftRadius
            color: Appearance.ink(0.045)
            StyledFlickable { // Scrolls when the screen is too short for all of it
                anchors { fill: parent; margins: 6 }
                contentHeight: rows.implicitHeight
                interactive: contentHeight > height
                clip: interactive
                Rectangle { // The row you're on: solid, gliding between them, fading in where you come in
                    id: glide
                    property Item row: null
                    property Item last: null
                    property color rowColour: Appearance.colors.colPrimary
                    function point(item, colour) {
                        glideY.enabled = row !== null;
                        row = item;
                        last = item;
                        rowColour = colour;
                    }
                    y: last?.y ?? 0
                    width: rows.width
                    height: last?.height ?? 32
                    radius: 14
                    color: rowColour
                    opacity: row !== null ? 1 : 0
                    Rectangle { // Its glow
                        z: -1
                        anchors { fill: parent; margins: -3 }
                        radius: 17
                        color: ColorUtils.transparentize(glide.rowColour, 0.8)
                    }
                    Behavior on y {
                        id: glideY
                        enabled: false
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }
                    Behavior on rowColour { ColorAnimation { duration: 140 } }
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
                ColumnLayout {
                    id: rows
                    width: parent.width
                    spacing: 0
                    Repeater {
                        // An icon column for all when any row has an icon
                        readonly property bool iconColumnNeeded: submenu.entries.some((e, i) => submenu.parts[i] === "row" && (e.icon.length > 0 || root.symbolFor(e) !== ""))
                        id: menuEntriesRepeater
                        model: menuOpener.children
                        delegate: Loader {
                            id: slot
                            required property QsMenuEntry modelData
                            required property int index
                            readonly property string part: submenu.parts[index] ?? ""
                            Layout.fillWidth: true
                            active: part !== ""
                            visible: active
                            sourceComponent: part === "choices" ? choicesComponent : part === "separator" ? hairlineComponent : rowComponent
                            Component {
                                id: rowComponent
                                SysTrayMenuEntry {
                                    forceIconColumn: menuEntriesRepeater.iconColumnNeeded
                                    menuEntry: slot.modelData
                                    symbol: root.symbolFor(slot.modelData)
                                    isGame: slot.index < submenu.gamesEnd
                                    game: root.games[slot.modelData.text] ?? null
                                    onLitChanged: {
                                        if (lit) glide.point(slot, accent);
                                        else if (glide.row === slot) glide.row = null;
                                    }
                                    onDismiss: root.close()
                                    onOpenSubmenu: (handle, title) => {
                                        stackView.push(subMenuComponent.createObject(null, {
                                            handle: handle,
                                            isSubMenu: true,
                                            title: title
                                        }));
                                    }
                                }
                            }
                            Component {
                                id: choicesComponent
                                SysTrayMenuChoices { entries: submenu.choicesFrom(slot.index) }
                            }
                        }
                    }
                }
            }
        }
        RowLayout { // Open (the app's own, else as left-clicking its icon) and the app's own Quit, joined under the entries
            Layout.fillWidth: true
            visible: submenu.hasFoot
            spacing: 3
            FootPiece { // Open: solid accent
                visible: submenu.canOpen
                Layout.fillWidth: true
                leftEnd: true
                rightEnd: !quitPiece.visible
                topRound: !submenu.hasHead && !submenu.hasRows
                fill: Appearance.colors.colPrimary
                hoverFill: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colOnPrimary, 0.88)
                ink: Appearance.colors.colOnPrimary
                symbol: "open_in_new"
                label: Translation.tr("Open %1").arg(root.appTitle)
                onClicked: {
                    if (submenu.openEntry) submenu.openEntry.triggered();
                    else root.trayItem.activate();
                    root.close();
                }
            }
            FootPiece { // Quit, in the app's own words ("Exit Steam"): a red piece beside Open
                id: quitPiece
                visible: submenu.quitEntry !== null
                enabled: submenu.quitEntry?.enabled ?? false
                Layout.fillWidth: !submenu.canOpen
                leftEnd: !submenu.canOpen
                rightEnd: true
                topRound: !submenu.hasHead && !submenu.hasRows
                fill: ColorUtils.transparentize(Appearance.colors.colError, 0.8)
                hoverFill: ColorUtils.transparentize(Appearance.colors.colError, 0.65)
                ink: Appearance.colors.colError
                symbol: "power_settings_new"
                label: submenu.quitEntry?.text ?? ""
                onClicked: {
                    submenu.quitEntry?.triggered();
                    root.close();
                }
            }
        }
    }
    // One of the foot's pieces: its outer corners round, the ones it shares 6 px
    component FootPiece: MouseArea {
        id: piece
        property bool leftEnd: false
        property bool rightEnd: false
        property bool topRound: false // Nothing above it
        property color fill
        property color hoverFill
        property color ink
        property string symbol
        property string label
        // From the label's own width, not the row's: the row's follows the piece's width (eliding), which follows this
        implicitWidth: pieceSymbol.implicitWidth + 7 + pieceLabel.implicitWidth + 30
        implicitHeight: 40
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        opacity: enabled ? 1 : Appearance.fadeOff
        Rectangle {
            anchors.fill: parent
            topLeftRadius: piece.topRound && piece.leftEnd ? 20 : 6
            topRightRadius: piece.topRound && piece.rightEnd ? 20 : 6
            bottomLeftRadius: piece.leftEnd ? 20 : 6
            bottomRightRadius: piece.rightEnd ? 20 : 6
            color: piece.containsMouse ? piece.hoverFill : piece.fill
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Row {
            anchors.centerIn: parent
            spacing: 7
            MaterialSymbol {
                id: pieceSymbol
                anchors.verticalCenter: parent.verticalCenter
                text: piece.symbol
                iconSize: 16
                color: piece.ink
            }
            StyledText {
                id: pieceLabel
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, piece.width - 50)
                elide: Text.ElideRight
                text: piece.label
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: Font.DemiBold
                color: piece.ink
            }
        }
    }
    Component { // Between the app's sections
        id: hairlineComponent
        Item {
            implicitHeight: 7
            Rectangle {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 12 }
                height: 1
                color: Appearance.colors.colWellHairline
            }
        }
    }
    Component {
        id: subMenuComponent
        SubMenu {}
    }
}
