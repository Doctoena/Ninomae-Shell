import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

// Right-click menu of a tray icon. Drops out of the bar under the icon as a gooey drawer, like the other bar drawers
// (BarDrawerPopup.qml). T1d: the app on top (its icon large in a ring of its colour, its name, its status line as a lit
// chip), its entries in one well, split by hairlines, the row you're on lit by a capsule that glides between them
// (SysTrayMenuEntry; a few choices as one segmented capsule, SysTrayMenuChoices), and Open and Quit in a strip at the
// foot, always in the same place. Submenus open in place, the header becoming Back with where you are.
PanelWindow {
    id: root
    required property QsMenuHandle trayItemMenuHandle
    property string appTitle: "" // Shown as the header (with appIcon)
    property string appIcon: ""
    property string appStatus: "" // The app's own status line (its tooltip's description), if any
    property string appId: "" // For its colour: the main icon of the app, not the (often grey) tray one
    property var trayItem: null // Open: the same as left-clicking its icon
    readonly property color tint: IconColours.colourFor(appId.toLowerCase())
    Component.onCompleted: IconColours.request(appId.toLowerCase())
    property real centerX: 0 // Screen x of the icon's centre, set by SysTrayItem
    signal menuClosed
    signal menuOpened(qsWindow: var) // Correct type is QsWindow, but QML does not like that

    readonly property real sideMargin: 40 // Room for the gooey joins beside the drawer
    readonly property real padding: 10
    readonly property real bottomRadius: 32 // Round the foot's capsule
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
        left: Math.max(0, Math.min(root.centerX - root.implicitWidth / 2, (root.screen?.width ?? 0) - root.implicitWidth))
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
            followBar: true // A card while there's no bar (a fullscreen game)
            // so the blob is there for the first frame instead of the unjoined fallback
            id: background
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
        spacing: 8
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
        function choicesFrom(i) {
            let end = i + 1;
            while (end < submenu.entries.length && submenu.isRow(submenu.entries[end])
                   && submenu.entries[end].buttonType === QsMenuButtonType.RadioButton && submenu.parts[end] === "") end++;
            return submenu.entries.slice(i, end);
        }
        Item { // The app, or in a submenu Back and where you are
            id: header
            visible: submenu.isSubMenu || root.appTitle.length > 0
            Layout.fillWidth: true
            implicitHeight: submenu.isSubMenu ? 44 : appColumn.implicitHeight + 4
            // A submenu: room either side for Back, so the centred middle never runs under it
            implicitWidth: submenu.isSubMenu ? where.implicitWidth + (backButton.implicitWidth + 8) * 2 : appName.implicitWidth
            Halo {
                visible: !submenu.isSubMenu
                colour: root.tint
                strength: 0.4
                reach: 44
                centreX: header.width / 2
                centreY: appTile.y + appTile.height / 2
            }
            ColumnLayout {
                id: appColumn
                visible: !submenu.isSubMenu
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 4
                Rectangle {
                    id: appTile
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    implicitWidth: 52
                    implicitHeight: 52
                    radius: 26
                    color: Appearance.m3colors.m3background
                    border { width: 2; color: ColorUtils.mix(root.tint, "white", 0.75) } // A dark colour (Steam's) still shows
                    IconImage {
                        anchors.centerIn: parent
                        source: root.appIcon
                        implicitSize: 28
                        asynchronous: true
                        mipmap: true
                    }
                }
                StyledText {
                    id: appName
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.appTitle
                    elide: Text.ElideRight
                    font.family: Appearance.font.family.title
                    font.weight: Font.Black
                    font.pixelSize: Appearance.font.pixelSize.large
                    color: "white"
                }
                Item { // Its status line
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.appStatus !== ""
                    implicitWidth: Math.min(statusText.implicitWidth + 20, header.width)
                    implicitHeight: 20
                    LitCapsule {
                        anchors.fill: parent
                        colour: root.tint
                        strength: 1.6
                    }
                    StyledText {
                        id: statusText
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        verticalAlignment: Text.AlignVCenter
                        text: root.appStatus
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.pixelSize: 11
                        color: "white"
                    }
                }
            }
            RippleButton { // Back, in a submenu
                id: backButton
                visible: submenu.isSubMenu
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: height / 2
                colBackground: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.91)
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.84)
                colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.76)
                downAction: () => stackView.pop()
                StyledToolTip { text: Translation.tr("Back") }
                contentItem: MaterialSymbol {
                    horizontalAlignment: Text.AlignHCenter
                    text: "chevron_left"
                    iconSize: 20
                    color: Appearance.colors.colOnLayer3
                }
            }
            ColumnLayout { // Where you are, and in which app
                id: where
                visible: submenu.isSubMenu
                anchors.centerIn: parent
                width: Math.min(implicitWidth, header.width - (backButton.implicitWidth + 8) * 2)
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: submenu.title
                    elide: Text.ElideRight
                    font.family: Appearance.font.family.title
                    font.weight: Font.Black
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: "white"
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: text !== ""
                    horizontalAlignment: Text.AlignHCenter
                    text: root.appTitle
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtextGlass
                }
            }
        }
        Item { // The app's entries, in one well
            Layout.fillWidth: true
            visible: submenu.parts.some(p => p !== "")
            implicitWidth: rows.implicitWidth + 8
            implicitHeight: rows.implicitHeight + 8
            GlassWell {
                anchors.fill: parent
                radius: 22
            }
            LitCapsule { // The row you're on: glides between them, fading in where you come in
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
                x: rows.x
                y: rows.y + (last?.y ?? 0)
                width: rows.width
                height: last?.height ?? 36
                radius: 18
                colour: rowColour
                strength: 1.8
                opacity: row !== null ? 1 : 0
                Behavior on y {
                    id: glideY
                    enabled: false
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }
                Behavior on colour { ColorAnimation { duration: 140 } }
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            ColumnLayout {
                id: rows
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                spacing: 0
                Repeater {
                    // An icon column for all when any row has an icon
                    readonly property bool iconColumnNeeded: submenu.entries.some((e, i) => submenu.parts[i] === "row" && e.icon.length > 0)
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
        GlassStrip { // Open (the app's own, else as left-clicking its icon) and the app's own Quit, in the same place for every app
            id: foot
            Layout.fillWidth: true
            visible: submenu.canOpen || submenu.quitEntry !== null
            RippleButton {
                id: openButton
                visible: submenu.canOpen
                Layout.fillWidth: true
                implicitWidth: openLabel.implicitWidth + 96
                implicitHeight: 44
                padding: 0
                horizontalPadding: 0 // The style's own is padding + 2
                buttonRadius: height / 2
                colBackground: ColorUtils.transparentize(Appearance.colors.colPrimary, 1)
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
                releaseAction: () => {
                    if (submenu.openEntry) submenu.openEntry.triggered();
                    else root.trayItem.activate();
                    root.close();
                }
                contentItem: Item {
                    LitCapsule {
                        anchors.fill: parent
                        strength: 2
                    }
                    Rectangle {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32
                        height: 32
                        radius: 16
                        color: Appearance.colors.colPrimary
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "north_east"
                            iconSize: 18
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                    StyledText {
                        id: openLabel
                        anchors { fill: parent; leftMargin: 44; rightMargin: 14 }
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: Translation.tr("Open %1").arg(root.appTitle)
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: Font.Medium
                        color: "white"
                    }
                }
            }
            RippleButton { // Quit: a red round beside Open, named where there's no Open
                id: quitButton
                readonly property color ink: ColorUtils.mix(Appearance.colors.colError, "white", hovered ? 0.35 : 0.55)
                visible: submenu.quitEntry !== null
                enabled: submenu.quitEntry?.enabled ?? false
                Layout.fillWidth: !submenu.canOpen
                implicitWidth: submenu.canOpen ? 44 : quitRow.implicitWidth + 40
                implicitHeight: 44
                padding: 0
                horizontalPadding: 0
                buttonRadius: height / 2
                colBackground: "transparent"
                colBackgroundHover: "transparent"
                colRipple: ColorUtils.transparentize(Appearance.colors.colError, 0.75)
                releaseAction: () => {
                    submenu.quitEntry?.triggered();
                    root.close();
                }
                contentItem: Item {
                    Rectangle {
                        anchors { fill: parent; margins: 5 }
                        radius: height / 2
                        color: ColorUtils.transparentize(Appearance.colors.colError, quitButton.hovered ? 0.55 : 0.75)
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                    Row {
                        id: quitRow
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "power_settings_new"
                            iconSize: 18
                            color: quitButton.ink
                        }
                        StyledText {
                            visible: !submenu.canOpen
                            anchors.verticalCenter: parent.verticalCenter
                            text: submenu.quitEntry?.text ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.weight: Font.Medium
                            color: quitButton.ink
                        }
                    }
                }
                StyledToolTip { // The app's own wording ("Exit Steam")
                    extraVisibleCondition: quitButton.hovered && submenu.canOpen
                    text: submenu.quitEntry?.text ?? ""
                }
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
