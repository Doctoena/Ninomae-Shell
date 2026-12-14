import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Shapes

// A drawer out of the left edge: the bar's drawers turned on their side. Its ends leave the edge in curves, its
// right side is round, a fine rim from one curve's tip round to the other's (none along the edge), a light along its
// right side. The selector's dark unblurred glass: a blur would blur the frozen screen
Item {
    id: drawer
    property real join: 23
    property real corner: 30
    default property alias content: holder.data
    property real pad: 10
    implicitWidth: holder.childrenRect.width + pad * 2
    implicitHeight: holder.childrenRect.height + pad * 2 + join * 2
    Item { // The bottom drawer's shape, turned a quarter (its foot becomes the left edge)
        width: drawer.height
        height: drawer.width
        anchors.centerIn: parent
        rotation: 90
        Shape {
            id: shape
            anchors.fill: parent
            readonly property real w: width
            readonly property real h: height
            readonly property real topRound: Math.min(drawer.corner, h - drawer.join)
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Appearance.colors.colGlassFieldRim
                fillColor: Appearance.colors.colGlassUnblurred
                strokeWidth: 1
                startX: 0; startY: shape.h
                PathArc { x: drawer.join; y: shape.h - drawer.join; radiusX: drawer.join; radiusY: drawer.join; direction: PathArc.Counterclockwise }
                PathLine { x: drawer.join; y: shape.topRound }
                PathArc { x: drawer.join + shape.topRound; y: 0; radiusX: shape.topRound; radiusY: shape.topRound }
                PathLine { x: shape.w - drawer.join - shape.topRound; y: 0 }
                PathArc { x: shape.w - drawer.join; y: shape.topRound; radiusX: shape.topRound; radiusY: shape.topRound }
                PathLine { x: shape.w - drawer.join; y: shape.h - drawer.join }
                PathArc { x: shape.w; y: shape.h; radiusX: drawer.join; radiusY: drawer.join; direction: PathArc.Counterclockwise }
            }
        }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: drawer.join + drawer.corner; rightMargin: drawer.join + drawer.corner; topMargin: 1 }
            strength: 0.35
        }
    }
    Item {
        id: holder
        x: drawer.pad
        y: drawer.join + drawer.pad
    }
}
