import qs.modules.common
import QtQuick
import QtQuick.Shapes

// Circling round it: the screen dimmed and the line drawn, in the box's colour. Letting go takes what's inside it
Item {
    id: root
    required property color color
    required property color overlayColor
    required property list<point> points
    property int strokeWidth: Config.options.regionSelector.circle.strokeWidth
    Rectangle {
        anchors.fill: parent
        color: root.overlayColor
    }
    Shape {
        anchors.fill: parent
        // No layer: re-rendering a full-screen texture on every mouse move is what hung the Intel GPU
        // with the blob drawers. The curve renderer antialiases the stroke by itself
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: root.strokeWidth
            pathHints: ShapePath.PathLinear
            fillColor: "transparent"
            strokeColor: root.color
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: root.points }
        }
    }
}
