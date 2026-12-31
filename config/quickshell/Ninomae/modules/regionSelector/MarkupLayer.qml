pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell

/**
 * Drawing on the box (markup): over it, what's drawn on (the frozen frame's own pixels of the box, or a saved
 * picture filling it), then the drawings in the order kinds stack: pixelated patches, strokes (pen, highlighter,
 * arrows, boxes), text. Pen, highlighter and arrow follow the pointer, a box and a pixelated patch are dragged out,
 * text is typed where it's clicked (Enter or a click elsewhere keeps it, Esc drops it; clicking a text edits it).
 * Select picks a drawing up: drag it about, and change its colour or size or delete it (from SelectorView's chip).
 * Every change is a step for undo and redo. exportTo() writes it at exportWidth × exportHeight.
 */
Item {
    id: root
    // What's drawn on: an image placed in the box's coordinates (the frame slid under it, or a picture filling it),
    // and its width in its own pixels (a pixelated patch reads it a block to a pixel)
    property string source
    property real underX
    property real underY
    property real underWidth
    property real underHeight
    property real underPixelWidth
    property real exportWidth
    property real exportHeight
    property string tool: "pen" // select, pen, arrow, box, text, highlight, pixelate
    property color pen: "#ff6b9a"
    property int size: 1 // 0 thin, 1 medium, 2 thick
    // { kind: pen | highlight | arrow | box | pixelate | text, colour, size, points, x, y, w, h, text }
    property var shapes: []
    property var past: [] // Earlier shapes, for undo
    property var future: []
    property var current: null // Being drawn
    property int selected: -1
    property int editing: -1 // The text being typed again
    readonly property bool canUndo: past.length > 0
    readonly property bool canRedo: future.length > 0
    readonly property var selectedShape: selected >= 0 && selected < shapes.length ? shapes[selected] : null
    readonly property rect selectedBounds: selectedShape ? bounds(selectedShape) : Qt.rect(0, 0, 0, 0)
    readonly property bool moving: input.moveBase !== null
    readonly property int block: 12 // A pixelated patch's squares, in the image's pixels
    clip: true
    onToolChanged: if (tool !== "select") selected = -1

    // How thick a drawing is, by its size: lines, the highlighter, arrows, and text's font
    function lineWidth(s) {
        const i = s.size ?? 1;
        return ({ pen: [2.5, 4, 7], highlight: [14, 22, 34], arrow: [3, 5, 8], box: [2.5, 4, 7] })[s.kind]?.[i] ?? 4;
    }
    function fontSize(i) { return [18, 24, 34][i ?? 1]; }

    function commit(next) {
        past = past.concat([shapes]);
        future = [];
        shapes = next;
    }
    function add(shape) { commit(shapes.concat([shape])); }
    function undo() {
        if (!past.length) return;
        selected = -1;
        future = future.concat([shapes]);
        shapes = past[past.length - 1];
        past = past.slice(0, -1);
    }
    function redo() {
        if (!future.length) return;
        selected = -1;
        past = past.concat([shapes]);
        shapes = future[future.length - 1];
        future = future.slice(0, -1);
    }
    // The box moved under the drawings (its top left by dx, dy): they stay where they are on the screen. The steps to
    // undo follow in settle(), once, as moving them all with every move of the pointer would be slow
    property real owedX: 0
    property real owedY: 0
    function shift(dx, dy) {
        if (dx === 0 && dy === 0) return;
        shapes = shapes.map(s => moved(s, -dx, -dy));
        owedX -= dx;
        owedY -= dy;
    }
    function settle() {
        if (owedX === 0 && owedY === 0) return;
        const step = list => list.map(s => moved(s, owedX, owedY));
        past = past.map(step);
        future = future.map(step);
        owedX = owedY = 0;
    }
    // Drawing stopped for now, the drawings kept
    function rest() {
        commitText();
        current = null;
        selected = -1;
    }
    function clear() {
        owedX = owedY = 0;
        shapes = [];
        past = [];
        future = [];
        current = null;
        selected = -1;
        closeEditor();
    }
    // The picked-up drawing changed (its colour or size) or removed
    function changeSelected(change) {
        const s = selectedShape;
        if (!s) return;
        const next = shapes.slice();
        next[selected] = Object.assign({}, s, change, s.kind === "text" && change.size !== undefined
            ? { w: s.w * fontSize(change.size) / fontSize(s.size), h: s.h * fontSize(change.size) / fontSize(s.size) } : {});
        commit(next);
    }
    function deleteSelected() {
        if (!selectedShape) return;
        const i = selected;
        selected = -1;
        commit(shapes.filter((_, j) => j !== i));
    }
    // Writes it out at its own pixels, then calls done(ok). The grab multiplies the size by the window's scale
    function exportTo(path, done) {
        rest();
        const scale = QsWindow.window?.devicePixelRatio || 1;
        grabToImage(result => done(result.saveToFile(path)), Qt.size(Math.round(exportWidth) / scale, Math.round(exportHeight) / scale));
    }

    // Where a drawing is, and whether a point is on it
    function bounds(s) {
        if (s.points) {
            const pad = s.kind === "arrow" ? 14 : lineWidth(s) / 2;
            const xs = s.points.map(p => p.x), ys = s.points.map(p => p.y);
            const x = Math.min(...xs) - pad, y = Math.min(...ys) - pad;
            return Qt.rect(x, y, Math.max(...xs) + pad - x, Math.max(...ys) + pad - y);
        }
        const pad = s.kind === "box" ? lineWidth(s) / 2 : 0;
        return Qt.rect(s.x - pad, s.y - pad, s.w + pad * 2, s.h + pad * 2);
    }
    function nearLine(points, x, y, reach) {
        if (points.length === 1) return Math.hypot(points[0].x - x, points[0].y - y) <= reach;
        for (let i = 1; i < points.length; i++) {
            const a = points[i - 1], b = points[i];
            const dx = b.x - a.x, dy = b.y - a.y, len = dx * dx + dy * dy;
            const t = len === 0 ? 0 : Math.max(0, Math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / len));
            if (Math.hypot(a.x + t * dx - x, a.y + t * dy - y) <= reach) return true;
        }
        return false;
    }
    function hits(s, x, y) {
        const reach = lineWidth(s) / 2 + 6;
        if (s.kind === "text" || s.kind === "pixelate") return x >= s.x && x <= s.x + s.w && y >= s.y && y <= s.y + s.h;
        if (s.kind === "box") {
            const inside = (m) => x >= s.x - m && x <= s.x + s.w + m && y >= s.y - m && y <= s.y + s.h + m;
            return inside(reach) && !(x > s.x + reach && x < s.x + s.w - reach && y > s.y + reach && y < s.y + s.h - reach);
        }
        return nearLine(s.points, x, y, reach);
    }
    // The topmost drawing at a point, as they stack: text, then strokes, then pixelated patches
    function drawingAt(x, y) {
        for (const layer of [k => k === "text", k => k !== "text" && k !== "pixelate", k => k === "pixelate"]) {
            for (let i = shapes.length - 1; i >= 0; i--) {
                if (layer(shapes[i].kind) && hits(shapes[i], x, y)) return i;
            }
        }
        return -1;
    }
    function moved(s, dx, dy) {
        if (s.points) return Object.assign({}, s, { points: s.points.map(p => ({ x: p.x + dx, y: p.y + dy })) });
        return Object.assign({}, s, { x: s.x + dx, y: s.y + dy });
    }

    // Text: typed where it's clicked, or typed again
    function openEditor(x, y, text, colour, size, index) {
        editing = index;
        editor.x = x;
        editor.y = y;
        editor.color = colour;
        editor.font.pixelSize = fontSize(size);
        editor.text = text;
        editor.size = size;
        editor.visible = true;
        editor.forceActiveFocus();
        editor.cursorPosition = text.length;
    }
    function closeEditor() {
        editor.visible = false;
        editor.text = "";
        editing = -1;
    }
    function commitText() {
        if (!editor.visible) return;
        const t = editor.text.trim(), i = editing;
        const shape = { kind: "text", colour: editor.color.toString(), size: editor.size, x: editor.x, y: editor.y, text: t,
            w: editor.contentWidth, h: editor.contentHeight };
        closeEditor();
        if (i >= 0) {
            if (t === "") commit(shapes.filter((_, j) => j !== i));
            else if (t !== shapes[i].text) { const next = shapes.slice(); next[i] = Object.assign({}, shapes[i], { text: t, w: shape.w, h: shape.h }); commit(next); }
        } else if (t !== "") add(shape);
    }

    Image { // What's drawn on
        x: root.underX
        y: root.underY
        width: root.underWidth
        height: root.underHeight
        source: root.source
        smooth: true
    }
    // Pixelated: what's drawn on, read once at a block to a pixel, drawn back up and slid under each patch. One per
    // drawing (empty for the other kinds), counted rather than listed, so a change rebinds them instead of making them
    // all again; the one being dragged out is apart
    component Patch: Item {
        id: patch
        property var shape
        readonly property bool shown: shape?.kind === "pixelate"
        property string source
        property real underX
        property real underY
        property real underWidth
        property real underHeight
        property real underPixelWidth
        property int block
        visible: shown
        x: shape?.x ?? 0
        y: shape?.y ?? 0
        width: shape?.w ?? 0
        height: shape?.h ?? 0
        clip: true
        Image {
            x: patch.underX - patch.x
            y: patch.underY - patch.y
            width: patch.underWidth
            height: patch.underHeight
            source: patch.shown ? patch.source : ""
            sourceSize.width: Math.max(1, Math.round(patch.underPixelWidth / patch.block))
            smooth: false
        }
    }
    Repeater {
        model: root.shapes.length
        delegate: Patch {
            required property int index
            shape: root.shapes[index]
            source: root.source
            underX: root.underX
            underY: root.underY
            underWidth: root.underWidth
            underHeight: root.underHeight
            underPixelWidth: root.underPixelWidth
            block: root.block
        }
    }
    Patch {
        shape: root.current
        source: root.source
        underX: root.underX
        underY: root.underY
        underWidth: root.underWidth
        underHeight: root.underHeight
        underPixelWidth: root.underPixelWidth
        block: root.block
    }
    // The strokes: the kept ones, painted again only when they change, and the one being drawn over them
    function paint(c, s) {
        c.save();
        c.strokeStyle = s.colour;
        c.fillStyle = s.colour;
        c.lineCap = "round";
        c.lineJoin = "round";
        c.lineWidth = lineWidth(s);
        if (s.kind === "pen" || s.kind === "highlight") {
            if (s.kind === "highlight") { c.globalAlpha = 0.38; c.lineCap = "butt"; }
            c.beginPath();
            c.moveTo(s.points[0].x, s.points[0].y);
            for (const p of s.points) c.lineTo(p.x, p.y);
            if (s.points.length === 1) c.lineTo(s.points[0].x + 0.1, s.points[0].y);
            c.stroke();
        } else if (s.kind === "arrow" && s.points.length === 2) {
            const a = s.points[0], b = s.points[1];
            const angle = Math.atan2(b.y - a.y, b.x - a.x), head = 12 + c.lineWidth * 2;
            c.beginPath();
            c.moveTo(a.x, a.y);
            c.lineTo(b.x - Math.cos(angle) * head * 0.6, b.y - Math.sin(angle) * head * 0.6);
            c.stroke();
            c.beginPath();
            c.moveTo(b.x, b.y);
            c.lineTo(b.x - head * Math.cos(angle - 0.45), b.y - head * Math.sin(angle - 0.45));
            c.lineTo(b.x - head * Math.cos(angle + 0.45), b.y - head * Math.sin(angle + 0.45));
            c.closePath();
            c.fill();
        } else if (s.kind === "box") {
            c.beginPath();
            c.roundedRect(s.x, s.y, s.w, s.h, 8, 8);
            c.stroke();
        }
        c.restore();
    }
    Canvas {
        id: kept
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        onPaint: {
            const c = getContext("2d");
            c.reset();
            for (const s of root.shapes) root.paint(c, s);
        }
    }
    Canvas {
        id: live
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        onPaint: {
            const c = getContext("2d");
            c.reset();
            if (root.current && root.current.kind !== "pixelate") root.paint(c, root.current);
        }
    }
    onShapesChanged: kept.requestPaint()
    onWidthChanged: if (shapes.length > 0) kept.requestPaint()
    onHeightChanged: if (shapes.length > 0) kept.requestPaint()
    onCurrentChanged: live.requestPaint()
    Repeater { // Text
        model: root.shapes.length // Counted, as the patches
        StyledText {
            required property int index
            readonly property var shape: root.shapes[index]
            visible: shape?.kind === "text" && index !== root.editing
            x: shape?.x ?? 0
            y: shape?.y ?? 0
            text: shape?.text ?? ""
            color: shape?.colour ?? "transparent"
            font.pixelSize: root.fontSize(shape?.size)
            font.weight: Font.Bold
            style: Text.Outline
            styleColor: Qt.rgba(0, 0, 0, 0.55)
        }
    }
    Rectangle { // The picked-up drawing
        visible: root.selectedShape !== null && root.editing < 0
        x: root.selectedBounds.x - 6
        y: root.selectedBounds.y - 6
        width: root.selectedBounds.width + 12
        height: root.selectedBounds.height + 12
        radius: 8
        color: "transparent"
        border { width: 1.5; color: Qt.rgba(1, 1, 1, 0.75) }
        Rectangle {
            anchors { fill: parent; margins: -1.5 }
            radius: 9.5
            color: "transparent"
            border { width: 1; color: Qt.rgba(0, 0, 0, 0.35) }
        }
    }

    MouseArea {
        id: input
        anchors.fill: parent
        hoverEnabled: root.tool === "select"
        property real sx
        property real sy
        property var moveBase: null // The shapes as they were when a drawing was picked up to move
        property bool overDrawing: false
        cursorShape: root.tool === "text" ? Qt.IBeamCursor
            : root.tool !== "select" ? Qt.CrossCursor
            : moveBase !== null ? Qt.ClosedHandCursor : overDrawing ? Qt.OpenHandCursor : Qt.ArrowCursor
        onPressed: mouse => {
            root.commitText();
            sx = mouse.x;
            sy = mouse.y;
            if (root.tool === "select") {
                root.selected = root.drawingAt(mouse.x, mouse.y);
                if (root.selected >= 0) moveBase = root.shapes;
                return;
            }
            if (root.tool === "text") {
                const i = root.drawingAt(mouse.x, mouse.y);
                if (i >= 0 && root.shapes[i].kind === "text") {
                    const s = root.shapes[i];
                    root.openEditor(s.x, s.y, s.text, s.colour, s.size, i);
                } else {
                    root.openEditor(mouse.x, mouse.y - root.fontSize(root.size) * 0.6, "", root.pen, root.size, -1);
                }
                return;
            }
            const colour = root.pen.toString();
            const p = { x: mouse.x, y: mouse.y };
            root.current = root.tool === "pen" || root.tool === "highlight" ? { kind: root.tool, colour: colour, size: root.size, points: [p] }
                : root.tool === "arrow" ? { kind: "arrow", colour: colour, size: root.size, points: [p, p] }
                : { kind: root.tool, colour: colour, size: root.size, x: mouse.x, y: mouse.y, w: 0, h: 0 };
        }
        onDoubleClicked: mouse => { // Select: a text, typed again
            if (root.tool !== "select") return;
            const i = root.drawingAt(mouse.x, mouse.y);
            if (i < 0 || root.shapes[i].kind !== "text") return;
            const s = root.shapes[i];
            root.selected = -1;
            root.openEditor(s.x, s.y, s.text, s.colour, s.size, i);
        }
        onPositionChanged: mouse => {
            const x = Math.max(0, Math.min(root.width, mouse.x)), y = Math.max(0, Math.min(root.height, mouse.y));
            if (root.tool === "select") {
                if (moveBase === null) { overDrawing = root.drawingAt(mouse.x, mouse.y) >= 0; return; }
                const next = moveBase.slice();
                next[root.selected] = root.moved(moveBase[root.selected], x - sx, y - sy);
                root.shapes = next; // One undo step for the whole move, made on letting go
                return;
            }
            const s = root.current;
            if (!s) return;
            if (s.kind === "pen" || s.kind === "highlight") {
                const last = s.points[s.points.length - 1];
                if (Math.abs(x - last.x) + Math.abs(y - last.y) < 2) return;
                root.current = Object.assign({}, s, { points: s.points.concat([{ x: x, y: y }]) });
            } else if (s.kind === "arrow") {
                root.current = Object.assign({}, s, { points: [s.points[0], { x: x, y: y }] });
            } else {
                root.current = Object.assign({}, s, { x: Math.min(sx, x), y: Math.min(sy, y), w: Math.abs(x - sx), h: Math.abs(y - sy) });
            }
        }
        onReleased: {
            if (moveBase !== null) {
                if (root.shapes !== moveBase) {
                    root.past = root.past.concat([moveBase]);
                    root.future = [];
                }
                moveBase = null;
                return;
            }
            const s = root.current;
            root.current = null;
            if (!s) return;
            const keep = s.kind === "pen" || s.kind === "highlight" ? true
                : s.kind === "arrow" ? Math.hypot(s.points[1].x - s.points[0].x, s.points[1].y - s.points[0].y) > 8
                : s.w > 4 && s.h > 4;
            if (keep) root.add(s);
        }
    }
    TextInput { // Text being typed where it was clicked
        id: editor
        property int size: 1
        visible: false
        width: Math.max(40, contentWidth + 8)
        font.family: Appearance.font.family.main
        font.weight: Font.Bold
        selectByMouse: true
        cursorVisible: visible
        Keys.onReturnPressed: root.commitText()
        Keys.onEnterPressed: root.commitText()
        Keys.onEscapePressed: root.closeEditor()
        Rectangle { // Where it is, while it's typed
            z: -1
            anchors { fill: parent; margins: -4 }
            radius: 6
            color: "transparent"
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.5) }
        }
    }
}
