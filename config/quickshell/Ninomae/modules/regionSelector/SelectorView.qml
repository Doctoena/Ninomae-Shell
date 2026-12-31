pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Shapes
import Quickshell

/**
 * What the selector shows over one screen's frozen frame, in three steps:
 * - pick: drag an area, or click a window or a picture in one (Area); click a window (Window); the screen (Screen).
 *   The last area used shows dashed, to take again with a click or L. Image search can circle round it instead.
 * - adjust: the box stays, to fit with its handles, drag about or nudge with the arrow keys (a loupe while a handle's
 *   in hand), its size over its corner and what to do with it in a row under it: Copy (Enter), Save, Markup, and
 *   Save as, Text and Search in a menu.
 * - markup: drawing on it, the dock turned to tools, Copy, Save and Save as under the box. Select picks a drawing
 *   up, with a chip by it to recolour, resize or delete it. Back to the box keeps the drawing: it stays put on the
 *   screen while the box is fitted, and is part of whatever's done with it.
 * Given a saved picture (`picture`, the notification's Edit), it goes straight to marking that up, centred on the
 * frozen screen, its name over it; Save writes over it.
 * Opened to do one thing (`quick`: Search, Text, Markup from their keys) it does it on letting go.
 * A right-button release goes straight to markup. The dock sits at the foot of the screen throughout (at the top
 * when the box would meet it). It asks its window (SelectionWindow) to do things through act() and exported().
 */
Item {
    id: root
    property string source // The frozen frame, a file URL (for the loupe and markup)
    property real pixelRatio: 1
    property var shape: RegionSelection.SelectionMode.RectCorners
    property var quick: null // A RegionSelection.SnipAction to do on letting go, or null
    property var windowRegions: []
    property var layerRegions: []
    property var imageRegions: []
    property bool windowsShown: Config.options.regionSelector.targetRegions.windows
    property bool layersShown: Config.options.regionSelector.targetRegions.layers
    property bool picturesShown: Config.options.regionSelector.targetRegions.content
    property real windowRounding: Appearance.rounding.windowRounding
    property string picture: "" // A saved picture to mark up, as a file URL
    property string pictureName: ""
    readonly property bool editing: picture !== ""
    property var lastArea: null // The box last used on this screen (a rect), or null
    signal shapeRequested(var shape)
    signal timerRequested(int seconds)
    signal dismiss()
    signal act(string what, real x, real y, real w, real h) // copy, save, saveas, text, search
    signal exported(string how) // Markup written out (exportPath): copy, save, saveas, text or search
    property string exportPath: ""

    property string phase: "pick"
    readonly property color overlayColor: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.35)
    readonly property bool isCircle: shape === RegionSelection.SelectionMode.Circle
    readonly property color boxColour: Appearance.colors.colPrimary

    // The box: being dragged, or to adjust
    property real boxX: 0
    property real boxY: 0
    property real boxWidth: 0
    property real boxHeight: 0
    function setBox(x, y, w, h) {
        if (drawnOn) markup.shift(x - boxX, y - boxY);
        boxX = x;
        boxY = y;
        boxWidth = w;
        boxHeight = h;
    }
    readonly property bool drawnOn: phase === "adjust" && markup.shapes.length > 0 // Fitting a box with a drawing on it
    readonly property bool hasBox: boxWidth > 0 && boxHeight > 0

    // Dragging
    property bool dragging: false
    property real dragStartX: 0
    property real dragStartY: 0
    property real pointerX: 0
    property real pointerY: 0
    property var button: Qt.LeftButton
    readonly property bool draggedAway: dragging && (Math.abs(pointerX - dragStartX) >= 4 || Math.abs(pointerY - dragStartY) >= 4)
    property list<point> points: []
    property bool repicking: false // Pressed outside the box while adjusting, not let go yet

    // What a click would take: the topmost region under the pointer that's shown
    property var targeted: null
    readonly property var candidates: shape === RegionSelection.SelectionMode.Window
        ? [...layerRegions, ...windowRegions]
        : [...(picturesShown ? imageRegions : []), ...(layersShown ? layerRegions : []), ...(windowsShown ? windowRegions : [])]
    function updateTargeted(x, y) {
        const t = inLast(x, y) ? null : candidates.find(r => RegionFunctions.contains(r, x, y)) ?? null;
        if (t !== targeted) targeted = t;
    }
    function isTargeted(r) {
        const t = targeted;
        return phase === "pick" && !draggedAway && !!t && t.at[0] === r.at[0] && t.at[1] === r.at[1] && t.size[0] === r.size[0] && t.size[1] === r.size[1];
    }

    // The last area, dashed while picking with nothing drawn: a click inside it (or L) takes it again
    readonly property bool lastShown: lastArea !== null && phase === "pick" && !draggedAway && !repicking
        && shape === RegionSelection.SelectionMode.RectCorners
    function inLast(x, y) {
        return lastShown && x >= lastArea.x && x <= lastArea.x + lastArea.width && y >= lastArea.y && y <= lastArea.y + lastArea.height;
    }
    function takeLast() {
        setBox(lastArea.x, lastArea.y, lastArea.width, lastArea.height);
        button = Qt.LeftButton;
        picked();
    }

    // A saved picture: fitted and centred (its own size at most), then straight to drawing on it
    Image {
        id: pictureProbe
        visible: false
        source: root.picture
        onStatusChanged: if (status === Image.Ready) Qt.callLater(root.showPicture)
    }
    // The window may not have its size yet when a local picture loads: fitted once both are known
    onWidthChanged: if (editing && phase !== "markup" && pictureProbe.status === Image.Ready) Qt.callLater(showPicture)
    function showPicture() {
        if (width <= 0 || height <= 0) return;
        const w = pictureProbe.implicitWidth / pixelRatio, h = pictureProbe.implicitHeight / pixelRatio;
        const fit = Math.min(1, (width - 160) / w, (height - 300) / h);
        const fw = Math.round(w * fit), fh = Math.round(h * fit);
        setBox(Math.round((width - fw) / 2), Math.round((height - fh) / 2), fw, fh);
        phase = "markup";
    }

    function reset() {
        phase = "pick";
        dragging = false;
        points = [];
        setBox(0, 0, 0, 0);
        markup.clear();
    }
    // Picked: on to adjusting it, or, opened to do one thing, done
    function picked() {
        repicking = false;
        if (!hasBox) { reset(); return; }
        if (quick === RegionSelection.SnipAction.Edit || (button === Qt.RightButton && quick === null)) {
            phase = "markup";
            return;
        }
        if (quick === RegionSelection.SnipAction.Search) { act("search", boxX, boxY, boxWidth, boxHeight); return; }
        if (quick === RegionSelection.SnipAction.CharRecognition) { act("text", boxX, boxY, boxWidth, boxHeight); return; }
        if (quick === RegionSelection.SnipAction.Copy) { act("copy", boxX, boxY, boxWidth, boxHeight); return; }
        phase = "adjust";
    }
    function wholeScreen() {
        setBox(0, 0, width, height);
        button = Qt.LeftButton;
        picked();
    }
    function doAction(what) {
        if (what === "markup") {
            markup.settle();
            phase = "markup";
        } else if (drawnOn) finishMarkup(what); // As it shows: text and search too, so what's pixelated stays hidden
        else act(what, boxX, boxY, boxWidth, boxHeight);
    }
    function nudge(dx, dy) { // Kept on the screen
        setBox(Math.max(0, Math.min(width - boxWidth, boxX + dx)), Math.max(0, Math.min(height - boxHeight, boxY + dy)), boxWidth, boxHeight);
    }
    function leaveMarkup() {
        markup.rest();
        phase = "adjust";
    }
    function finishMarkup(how) {
        if (exportPath === "") return;
        markup.exportTo(exportPath, ok => { if (ok) root.exported(how); });
    }
    // The dock changing how to pick: back to picking (Screen takes the screen at once)
    onShapeChanged: {
        if (phase === "markup") return;
        reset();
        if (shape === RegionSelection.SelectionMode.Screen) Qt.callLater(wholeScreen);
    }

    // Keys: Esc shuts an open menu, leaves markup (the drawing kept), else closes. Enter: the whole screen / Copy.
    // Tab: the next shape. Picking, L the last area. Adjusting, Ctrl+C copy, Ctrl+S save, Ctrl+Shift+S save as, E markup,
    // T text, F search, the arrows move it (Shift: 10 px). Drawing, V P A B T H X the tools, Ctrl+Z undo, Ctrl+Shift+Z or
    // Ctrl+Y redo, Ctrl+C, Ctrl+S, Ctrl+Shift+S as adjusting
    focus: true
    Keys.onPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier;
        const k = event.key;
        if (k === Qt.Key_Escape) {
            if (menuOpen) closeMenus();
            else if (phase !== "markup") root.dismiss();
            else if (markup.selected >= 0) markup.selected = -1;
            else if (editing) root.dismiss();
            else leaveMarkup();
        }
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            if (phase === "pick") wholeScreen();
            else if (phase === "adjust") doAction("copy");
            else if (phase === "markup") finishMarkup("copy");
        } else if (phase === "markup") {
            if (ctrl && (k === Qt.Key_Y || (k === Qt.Key_Z && shift))) markup.redo();
            else if (ctrl && k === Qt.Key_Z) markup.undo();
            else if (ctrl && k === Qt.Key_C) finishMarkup("copy");
            else if (ctrl && k === Qt.Key_S) finishMarkup(shift ? "saveas" : "save");
            else if (k === Qt.Key_Delete || k === Qt.Key_Backspace) markup.deleteSelected();
            else {
                const tool = { [Qt.Key_V]: "select", [Qt.Key_P]: "pen", [Qt.Key_A]: "arrow", [Qt.Key_B]: "box", [Qt.Key_T]: "text", [Qt.Key_H]: "highlight", [Qt.Key_X]: "pixelate" }[k];
                if (!tool) return;
                dock.tool = tool;
            }
        } else if (phase === "adjust") {
            const what = ctrl ? { [Qt.Key_C]: "copy", [Qt.Key_S]: shift ? "saveas" : "save" }[k]
                : { [Qt.Key_E]: "markup", [Qt.Key_T]: "text", [Qt.Key_F]: "search" }[k];
            const step = shift ? 10 : 1;
            const move = { [Qt.Key_Left]: [-step, 0], [Qt.Key_Right]: [step, 0], [Qt.Key_Up]: [0, -step], [Qt.Key_Down]: [0, step] }[k];
            if (what) doAction(what);
            else if (move) nudge(move[0], move[1]);
            else if (k === Qt.Key_Tab) cycleShape();
            else return;
        } else {
            if (k === Qt.Key_Tab) cycleShape();
            else if (k === Qt.Key_L && lastShown) takeLast();
            else return;
        }
        event.accepted = true;
    }
    readonly property bool menuOpen: actions.menuOpen || dock.flyout !== ""
    function closeMenus() {
        actions.menuOpen = false;
        dock.flyout = "";
    }
    function cycleShape() {
        const order = [RegionSelection.SelectionMode.RectCorners, RegionSelection.SelectionMode.Window, RegionSelection.SelectionMode.Screen];
        root.shapeRequested(order[(order.indexOf(shape) + 1) % order.length]);
    }

    MouseArea { // Picking, and outside the box while adjusting: a new one
        anchors.fill: parent
        enabled: root.phase !== "markup"
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: root.shape === RegionSelection.SelectionMode.Window ? Qt.PointingHandCursor : Qt.CrossCursor
        onPressed: mouse => {
            if (root.phase === "adjust") { // What's under the pointer wasn't followed: looked up now, for a click
                root.repicking = true;
                root.reset();
                root.updateTargeted(mouse.x, mouse.y);
            }
            root.dragStartX = root.pointerX = mouse.x;
            root.dragStartY = root.pointerY = mouse.y;
            root.points = [];
            root.button = mouse.button;
            root.dragging = root.shape !== RegionSelection.SelectionMode.Window && root.shape !== RegionSelection.SelectionMode.Screen;
        }
        onPositionChanged: mouse => {
            root.pointerX = mouse.x;
            root.pointerY = mouse.y;
            if (!root.dragging) { if (root.phase === "pick") root.updateTargeted(mouse.x, mouse.y); return; }
            if (root.isCircle) {
                const last = root.points.length > 0 ? root.points[root.points.length - 1] : null;
                if (!last || Math.abs(mouse.x - last.x) + Math.abs(mouse.y - last.y) >= 3) root.points.push(Qt.point(mouse.x, mouse.y));
            } else if (root.draggedAway) {
                root.setBox(Math.min(root.dragStartX, mouse.x), Math.min(root.dragStartY, mouse.y),
                    Math.abs(mouse.x - root.dragStartX), Math.abs(mouse.y - root.dragStartY));
            }
        }
        onReleased: mouse => {
            if (root.shape === RegionSelection.SelectionMode.Screen) { root.wholeScreen(); return; }
            const wasDrag = root.draggedAway;
            root.dragging = false;
            if (!wasDrag && root.inLast(mouse.x, mouse.y)) { root.takeLast(); return; }
            if (!wasDrag) { // A click: what's under it
                const t = root.targeted;
                if (t) root.setBox(t.at[0], t.at[1], t.size[0], t.size[1]);
                else root.setBox(0, 0, 0, 0);
            } else if (root.isCircle && root.points.length > 0) { // Round the circle, padded so its line isn't cut
                const pad = Config.options.regionSelector.circle.padding + Config.options.regionSelector.circle.strokeWidth / 2;
                const xs = root.points.map(p => p.x), ys = root.points.map(p => p.y);
                const x = Math.max(0, Math.min(...xs) - pad), y = Math.max(0, Math.min(...ys) - pad);
                root.setBox(x, y, Math.min(root.width, Math.max(...xs) + pad) - x, Math.min(root.height, Math.max(...ys) + pad) - y);
                root.points = [];
            }
            root.picked();
        }
    }

    // Picking: the windows, popups and pictures a click would take
    Repeater {
        model: ScriptModel { values: root.phase === "pick" && root.shape !== RegionSelection.SelectionMode.Screen
            && (root.windowsShown || root.shape === RegionSelection.SelectionMode.Window) && !root.isCircle ? root.windowRegions : [] }
        delegate: TargetRegion {
            required property var modelData
            clientDimensions: modelData
            targeted: root.isTargeted(modelData)
            opacity: root.draggedAway ? 0 : 1
            outlineOpacity: Config.options.regionSelector.targetRegions.opacity
            name: modelData.name
            iconName: modelData.class
            radius: root.windowRounding
        }
    }
    Repeater {
        model: ScriptModel { values: root.phase === "pick" && !root.isCircle
            && (root.layersShown || root.shape === RegionSelection.SelectionMode.Window) ? root.layerRegions : [] }
        delegate: TargetRegion {
            required property var modelData
            clientDimensions: modelData
            targeted: root.isTargeted(modelData)
            opacity: root.draggedAway ? 0 : 1
            outlineOpacity: Config.options.regionSelector.targetRegions.opacity
            name: modelData.namespace
            radius: root.windowRounding
        }
    }
    Repeater {
        model: ScriptModel { values: root.phase === "pick" && root.shape === RegionSelection.SelectionMode.RectCorners
            && root.picturesShown ? root.imageRegions : [] }
        delegate: TargetRegion {
            required property var modelData
            clientDimensions: modelData
            isPicture: true
            targeted: root.isTargeted(modelData)
            opacity: root.draggedAway ? 0 : 1
            outlineOpacity: Config.options.regionSelector.targetRegions.contentRegionOpacity
        }
    }

    // Picking with nothing drawn yet: the screen dimmed, aim lines at the pointer
    Rectangle {
        anchors.fill: parent
        visible: !root.hasBox && !root.isCircle
        color: root.overlayColor
    }
    Item {
        visible: root.phase === "pick" && root.shape === RegionSelection.SelectionMode.RectCorners && Config.options.regionSelector.rect.showAimLines
        anchors.fill: parent
        Rectangle { x: root.pointerX; width: 1; height: parent.height; color: root.boxColour; opacity: 0.35 }
        Rectangle { y: root.pointerY; height: 1; width: parent.width; color: root.boxColour; opacity: 0.35 }
    }
    Shape { // The last area, dashed
        visible: root.lastShown
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.boxColour
            strokeWidth: 2
            strokeStyle: ShapePath.DashLine
            dashPattern: [5, 4]
            fillColor: ColorUtils.transparentize(root.boxColour, root.inLast(root.pointerX, root.pointerY) ? 0.88 : 0.96)
            startX: root.lastArea?.x ?? 0
            startY: root.lastArea?.y ?? 0
            PathLine { relativeX: root.lastArea?.width ?? 0; relativeY: 0 }
            PathLine { relativeX: 0; relativeY: root.lastArea?.height ?? 0 }
            PathLine { relativeX: -(root.lastArea?.width ?? 0); relativeY: 0 }
            PathLine { relativeX: 0; relativeY: -(root.lastArea?.height ?? 0) }
        }
    }
    Tag { // Its tag, inside its top left
        visible: root.lastShown && (root.lastArea?.width ?? 0) > width + 24 && (root.lastArea?.height ?? 0) > height + 24
        x: (root.lastArea?.x ?? 0) + 12
        y: (root.lastArea?.y ?? 0) + 12
        icon: "history"
        iconColour: root.boxColour
        text: Translation.tr("Last area · click it or press L")
    }
    CircleSelectionDetails {
        visible: root.isCircle && root.phase === "pick"
        anchors.fill: parent
        color: root.boxColour
        overlayColor: root.overlayColor
        points: root.points
    }
    MarkupLayer {
        id: markup
        // Fitting the box again, what's drawn still shows (and is copied with it)
        visible: root.phase === "markup" || root.drawnOn
        enabled: root.phase === "markup"
        x: root.boxX
        y: root.boxY
        width: root.boxWidth
        height: root.boxHeight
        // The frame slid under the box, or the saved picture filling it
        source: root.editing ? root.picture : root.source
        underX: root.editing ? 0 : -root.boxX
        underY: root.editing ? 0 : -root.boxY
        underWidth: root.editing ? root.boxWidth : root.width
        underHeight: root.editing ? root.boxHeight : root.height
        underPixelWidth: root.editing ? pictureProbe.implicitWidth : root.width * root.pixelRatio
        exportWidth: root.editing ? pictureProbe.implicitWidth : root.boxWidth * root.pixelRatio
        exportHeight: root.editing ? pictureProbe.implicitHeight : root.boxHeight * root.pixelRatio
        tool: dock.tool
        pen: dock.pen
        size: dock.size
    }
    AdjustBox {
        id: box
        anchors.fill: parent
        visible: root.hasBox
        boxX: root.boxX
        boxY: root.boxY
        boxWidth: root.boxWidth
        boxHeight: root.boxHeight
        colour: root.boxColour
        overlayColor: root.overlayColor
        pixelRatio: root.pixelRatio
        editable: root.phase === "adjust"
        sizeShown: root.phase !== "markup"
        sizeInside: actions.visible && actions.placement === "above"
        onChanged: (x, y, w, h) => root.setBox(x, y, w, h)
    }

    // Where the loupe looks: the pointer while drawing a box, the handle in hand while adjusting
    readonly property bool loupeShown: (phase === "pick" && draggedAway && !isCircle) || box.grabbing
    readonly property point loupeAt: box.grabbing ? box.grabPoint : Qt.point(Math.round(pointerX), Math.round(pointerY))
    Loupe {
        visible: root.loupeShown && root.source !== ""
        source: root.source // Loaded once when it opens, not at each drag
        at: root.loupeAt
        pixelRatio: root.pixelRatio
        x: root.loupeAt.x + 28 + width > root.width ? root.loupeAt.x - 28 - width : root.loupeAt.x + 28
        y: root.loupeAt.y + 28 + height > root.height ? root.loupeAt.y - 28 - height : root.loupeAt.y + 28
    }

    MouseArea { // A click elsewhere shuts an open menu, and does nothing else
        anchors.fill: parent
        visible: root.menuOpen
        acceptedButtons: Qt.AllButtons
        onPressed: root.closeMenus()
    }

    // What to do with it, in a row under the box (over it when there's no room under, else inside its foot)
    ActionRow {
        id: actions
        visible: (root.phase === "adjust" && !box.grabbing) || root.phase === "markup"
        z: menuOpen ? 1 : 0 // Its menu over the dock
        drawing: root.phase === "markup"
        menuAbove: y + height + menuHeight > root.height - 12
        saveTip: root.editing ? Translation.tr("Save over %1 (Ctrl+S)").arg(root.pictureName) : Translation.tr("Save it to your screenshots folder (Ctrl+S)")
        readonly property real under: root.boxY + root.boxHeight + 18
        readonly property real over: root.boxY - 18 - height
        readonly property string placement: under + height <= root.height - 12 ? "under" : over >= 12 ? "above" : "inside"
        x: Math.max(12, Math.min(root.width - width - 12, root.boxX + (root.boxWidth - width) / 2))
        y: placement === "under" ? under : placement === "above" ? over : root.boxY + root.boxHeight - height - 16
        onPicked: what => root.phase === "markup" ? root.finishMarkup(what) : root.doAction(what)
    }

    // Marking up a saved picture: its name over its top left
    Tag {
        visible: root.editing && root.phase === "markup"
        x: root.boxX
        y: root.boxY >= height + 14 ? root.boxY - height - 12 : root.boxY + 10
        icon: "image"
        text: root.pictureName
    }

    // A drawing picked up: its colour, size and Delete in a chip over it (under it when there's no room above)
    Panel {
        id: selectionChip
        readonly property var shape: markup.selectedShape
        readonly property rect at: markup.selectedBounds
        readonly property bool styled: shape !== null && shape.kind !== "pixelate"
        visible: root.phase === "markup" && shape !== null && !markup.moving && markup.editing < 0
        x: Math.max(8, Math.min(root.width - width - 8, markup.x + at.x + at.width / 2 - width / 2))
        // Over it, unless that's off the screen or on the actions
        readonly property real over: markup.y + at.y - 18 - height
        readonly property bool meets: x < actions.x + actions.width && x + width > actions.x
            && over < actions.y + actions.height && over + height > actions.y
        y: over >= 8 && !meets ? over : markup.y + at.y + at.height + 18
        padding: 6
        spacing: 2
        Repeater {
            model: selectionChip.styled ? dock.inks : []
            RoundChoice {
                required property string modelData
                dot: modelData
                on: Qt.colorEqual(selectionChip.shape?.colour ?? "transparent", modelData)
                onClicked: markup.changeSelected({ colour: modelData })
            }
        }
        ChipDivider { visible: selectionChip.styled }
        Repeater {
            model: selectionChip.styled ? dock.sizes : []
            RoundChoice {
                required property var modelData
                required property int index
                on: (selectionChip.shape?.size ?? 1) === index
                ring: selectionChip.shape?.colour ?? "white"
                tip: modelData.name
                onClicked: markup.changeSelected({ size: index })
                SizeLine { height: parent.modelData.line }
            }
        }
        ChipDivider { visible: selectionChip.styled }
        RoundChoice {
            tip: Translation.tr("Delete (Del)")
            onClicked: markup.deleteSelected()
            MaterialSymbol { anchors.centerIn: parent; text: "delete"; iconSize: 20; color: Appearance.colors.colError }
        }
    }
    component ChipDivider: Rectangle {
        anchors.verticalCenter: parent?.verticalCenter
        width: 1
        height: 24
        color: Appearance.ink(0.15)
    }
    component Tag: Panel { // A name over the picture: an icon and a few words
        id: tag
        property string icon
        property color iconColour: Appearance.colors.colPrimary
        property string text
        padding: 7
        horizontalPadding: 12
        spacing: 6
        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: tag.icon; iconSize: 16; color: tag.iconColour }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: tag.text
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Appearance.colors.colInk
        }
    }

    Dock {
        id: dock
        // At the foot, or at the top when the box or its actions would meet it. Dimmed while adjusting
        readonly property real footY: root.height - height - 34
        function reaches(rx, ry, rw, rh) { return rx < x + width && rx + rw > x && ry + rh > footY - 12; }
        readonly property bool meets: root.phase !== "pick" && (reaches(root.boxX, root.boxY, root.boxWidth, root.boxHeight)
            || actions.visible && reaches(actions.x, actions.y, actions.width, actions.height))
        x: Math.round((root.width - width) / 2)
        y: meets ? 34 : footY
        atTop: meets
        opacity: root.phase === "adjust" && !hover.hovered && flyout === "" ? 0.6 : 1
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        HoverHandler { id: hover }
        phase: root.phase
        shape: root.shape
        quick: root.quick !== null || root.editing
        editing: root.editing
        canUndo: markup.canUndo
        canRedo: markup.canRedo
        onShapePicked: s => s === root.shape && s === RegionSelection.SelectionMode.Screen ? root.wholeScreen() : root.shapeRequested(s)
        onTimerPicked: s => root.timerRequested(s)
        onDismiss: root.dismiss()
        onToolPicked: t => dock.tool = t
        onPenPicked: c => { dock.pen = c; markup.changeSelected({ colour: c.toString() }); }
        onSizePicked: s => { dock.size = s; markup.changeSelected({ size: s }); }
        onUndo: markup.undo()
        onRedo: markup.redo()
        onLeaveMarkup: root.leaveMarkup()
    }
}
