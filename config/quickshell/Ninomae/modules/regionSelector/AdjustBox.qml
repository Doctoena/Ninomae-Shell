pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * The box: the screen dimmed round it, a white edge, and its size in the image's pixels over its top left. With
 * `editable` (after letting go), eight round handles to fit it and the box itself to drag it about. `grabbing` and
 * `grabPoint` say where the handle in hand is, for the loupe.
 */
Item {
    id: root
    property real boxX
    property real boxY
    property real boxWidth
    property real boxHeight
    property color colour: Appearance.colors.colPrimary
    property color overlayColor
    property real pixelRatio: 1
    property bool editable: false
    property bool sizeShown: true
    property bool sizeInside: false // The actions are above the box: the size goes inside it
    signal changed(real x, real y, real w, real h)
    readonly property bool drawn: boxWidth > 0 && boxHeight > 0
    property int grabbed: -1 // The handle in hand: 0-3 the corners (tl tr bl br), 4 top 5 bottom 6 left 7 right, 8 the box
    readonly property bool grabbing: grabbed >= 0 && grabbed < 8
    property point grabPoint: Qt.point(0, 0)

    Rectangle { // The dim round it: a border as wide as the screen, its hole the box
        anchors { left: parent.left; top: parent.top; leftMargin: root.boxX - border.width; topMargin: root.boxY - border.width }
        width: root.boxWidth + border.width * 2
        height: root.boxHeight + border.width * 2
        color: "transparent"
        border.color: root.overlayColor
        border.width: Math.max(root.width, root.height)
    }
    Rectangle { // Its edge: white, a faint dark line outside it for light backgrounds
        visible: root.drawn
        x: root.boxX - 3
        y: root.boxY - 3
        width: root.boxWidth + 6
        height: root.boxHeight + 6
        color: "transparent"
        border { width: 1; color: Qt.rgba(0, 0, 0, 0.25) }
    }
    Rectangle {
        visible: root.drawn
        x: root.boxX - 2
        y: root.boxY - 2
        width: root.boxWidth + 4
        height: root.boxHeight + 4
        color: "transparent"
        border { width: 2; color: "white" }
    }
    Rectangle { // Its size, over its top left (inside it when there's no room above, or the actions are there)
        visible: root.drawn && root.sizeShown
        readonly property bool above: !root.sizeInside && root.boxY >= height + 14
        x: Math.max(6, Math.min(root.width - width - 6, above ? root.boxX - 2 : root.boxX + 10))
        y: above ? root.boxY - height - 10 : root.boxY + 10
        width: sizeText.implicitWidth + 22
        height: 28
        radius: 14
        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.04)
        border { width: 1; color: Appearance.ink(0.1) }
        StyledText {
            id: sizeText
            anchors.centerIn: parent
            text: `${Math.round(root.boxWidth * root.pixelRatio)} × ${Math.round(root.boxHeight * root.pixelRatio)}`
            font.family: Appearance.font.family.numbers
            font.features: { "tnum": 1 }
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Appearance.colors.colInk
        }
    }

    // Editable: the box to drag about, then the handles over it
    property real startX
    property real startY
    property var startBox: null
    function begin(which, mouse, item) {
        const p = item.mapToItem(root, mouse.x, mouse.y);
        startX = p.x;
        startY = p.y;
        startBox = { x: boxX, y: boxY, w: boxWidth, h: boxHeight };
        grabbed = which;
        grabPoint = handlePoint(which);
    }
    function handlePoint(which) {
        const fx = [0, 1, 0, 1, 0.5, 0.5, 0, 1][which] ?? 0.5, fy = [0, 0, 1, 1, 0, 1, 0.5, 0.5][which] ?? 0.5;
        return Qt.point(Math.round(boxX + fx * boxWidth), Math.round(boxY + fy * boxHeight));
    }
    function drag(mouse, item) {
        if (grabbed < 0 || !startBox) return;
        const p = item.mapToItem(root, mouse.x, mouse.y);
        const dx = Math.round(p.x - startX), dy = Math.round(p.y - startY);
        const b = startBox;
        let x1 = b.x, y1 = b.y, x2 = b.x + b.w, y2 = b.y + b.h;
        if (grabbed === 8) { // Moved whole, kept on the screen
            const nx = Math.max(0, Math.min(width - b.w, b.x + dx)), ny = Math.max(0, Math.min(height - b.h, b.y + dy));
            changed(nx, ny, b.w, b.h);
            return;
        }
        if ([0, 2, 6].includes(grabbed)) x1 = Math.max(0, Math.min(x2 - 4, b.x + dx));
        if ([1, 3, 7].includes(grabbed)) x2 = Math.min(width, Math.max(x1 + 4, b.x + b.w + dx));
        if ([0, 1, 4].includes(grabbed)) y1 = Math.max(0, Math.min(y2 - 4, b.y + dy));
        if ([2, 3, 5].includes(grabbed)) y2 = Math.min(height, Math.max(y1 + 4, b.y + b.h + dy));
        changed(x1, y1, x2 - x1, y2 - y1);
        grabPoint = handlePoint(grabbed);
    }
    MouseArea { // The box itself: drag to move it
        visible: root.editable
        x: root.boxX
        y: root.boxY
        width: root.boxWidth
        height: root.boxHeight
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => root.begin(8, mouse, this)
        onPositionChanged: mouse => root.drag(mouse, this)
        onReleased: root.grabbed = -1
    }
    Repeater {
        model: root.editable ? 8 : 0
        MouseArea {
            id: handle
            required property int index
            readonly property bool corner: index < 4
            readonly property bool across: index === 4 || index === 5 // On the top or bottom edge
            // Small boxes: the side handles give way to the corners
            readonly property bool fits: corner || (across ? root.boxWidth >= 60 : root.boxHeight >= 60)
            readonly property real cx: [0, 1, 0, 1, 0.5, 0.5, 0, 1][index] * root.boxWidth + root.boxX
            readonly property real cy: [0, 0, 1, 1, 0, 1, 0.5, 0.5][index] * root.boxHeight + root.boxY
            visible: fits
            x: cx - width / 2
            y: cy - height / 2
            width: 28
            height: 28
            hoverEnabled: true
            cursorShape: [Qt.SizeFDiagCursor, Qt.SizeBDiagCursor, Qt.SizeBDiagCursor, Qt.SizeFDiagCursor,
                Qt.SizeVerCursor, Qt.SizeVerCursor, Qt.SizeHorCursor, Qt.SizeHorCursor][index]
            onPressed: mouse => root.begin(index, mouse, this)
            onPositionChanged: mouse => root.drag(mouse, this)
            onReleased: root.grabbed = -1
            Rectangle { // A white disc in an accent ring, filled in the accent when in hand or under the pointer
                anchors.centerIn: parent
                width: 14
                height: 14
                radius: 7
                color: root.grabbed === handle.index || handle.containsMouse ? root.colour : "white"
                border { width: 3; color: root.colour }
            }
        }
    }
}
