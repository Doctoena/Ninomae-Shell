pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * The box: the screen dimmed round it, its edge with a soft glow, and its size in the image's pixels on top
 * (inside its top when there's no room above). With `editable` (after letting go), eight handles to fit it, pills on
 * its sides and discs at its corners, and the box itself to drag it about. `grabbing` and `grabPoint` say where the
 * handle in hand is, for the loupe.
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
    Repeater { // Its edge, a glow going out from it
        model: root.drawn ? 4 : 0
        Rectangle {
            required property int index
            x: root.boxX - index - 1
            y: root.boxY - index - 1
            width: root.boxWidth + (index + 1) * 2
            height: root.boxHeight + (index + 1) * 2
            radius: 1 + index
            color: "transparent"
            border { width: index === 0 ? 2 : 1; color: ColorUtils.transparentize(root.colour, [0.1, 0.72, 0.86, 0.94][index]) }
        }
    }
    Rectangle { // Its size, on top
        visible: root.drawn && root.sizeShown
        readonly property bool roomAbove: root.boxY >= height + 14
        x: Math.max(6, Math.min(root.width - width - 6, root.boxX + (root.boxWidth - width) / 2))
        y: roomAbove ? root.boxY - height - 12 : root.boxY + 10
        width: sizeText.implicitWidth + 24
        height: 28
        radius: 14
        color: Appearance.colors.colGlassUnblurred
        border { width: 1; color: ColorUtils.transparentize(root.colour, 0.55) }
        StyledText {
            id: sizeText
            anchors.centerIn: parent
            text: `${Math.round(root.boxWidth * root.pixelRatio)} × ${Math.round(root.boxHeight * root.pixelRatio)}`
            font.family: Appearance.font.family.numbers
            font.features: { "tnum": 1 }
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.Bold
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
            // Small boxes: the side pills give way to the corners
            readonly property bool fits: corner || (across ? root.boxWidth >= 70 : root.boxHeight >= 70)
            readonly property real cx: [0, 1, 0, 1, 0.5, 0.5, 0, 1][index] * root.boxWidth + root.boxX
            readonly property real cy: [0, 0, 1, 1, 0, 1, 0.5, 0.5][index] * root.boxHeight + root.boxY
            visible: fits
            x: cx - width / 2
            y: cy - height / 2
            width: corner ? 26 : across ? 44 : 22
            height: corner ? 26 : across ? 22 : 44
            hoverEnabled: true
            cursorShape: [Qt.SizeFDiagCursor, Qt.SizeBDiagCursor, Qt.SizeBDiagCursor, Qt.SizeFDiagCursor,
                Qt.SizeVerCursor, Qt.SizeVerCursor, Qt.SizeHorCursor, Qt.SizeHorCursor][index]
            onPressed: mouse => root.begin(index, mouse, this)
            onPositionChanged: mouse => root.drag(mouse, this)
            onReleased: root.grabbed = -1
            Rectangle { // Its pill or disc: white, the box's colour round it; in hand or under the pointer, filled
                anchors.centerIn: parent
                width: handle.corner ? 15 : handle.across ? 32 : 8
                height: handle.corner ? 15 : handle.across ? 8 : 32
                radius: Math.min(width, height) / 2
                color: root.grabbed === handle.index || handle.containsMouse ? root.colour : "white"
                border { width: 2; color: root.colour }
            }
        }
    }
}
