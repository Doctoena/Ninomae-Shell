import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// A panel of the in-game overlay, growing out of one of the screen's edges: square where it meets it, with the drawers'
// curves beside it (`flare`, outside its own size: leave room), and sliding in from it while `out`. Near-solid with no
// blur behind it: that would cost the game a little every frame. Clicks on it don't reach the backdrop (which closes
// the overlay). What's in it is stacked
Item {
    id: root
    property int edge: Qt.LeftEdge
    property bool out: false
    property bool wanted: true // It has something to show
    readonly property bool here: out && wanted
    visible: wanted && (out || tucked < 1)
    default property alias content: column.data
    property alias spacing: column.spacing
    property real pad: 14
    property real round: 26
    property real solidity: 0.92
    readonly property int flare: 22
    readonly property bool upright: edge === Qt.LeftEdge || edge === Qt.RightEdge
    implicitWidth: column.implicitWidth + pad * 2
    implicitHeight: column.implicitHeight + pad * 2

    property real tucked: here ? 0 : 1
    Behavior on tucked {
        NumberAnimation {
            duration: root.here ? Appearance.durations.large : Appearance.durations.normal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
    }
    readonly property real travel: (edge === Qt.LeftEdge || edge === Qt.TopEdge ? -1 : 1) * tucked
    transform: Translate {
        x: root.upright ? root.travel * root.width : 0
        y: root.upright ? 0 : root.travel * root.height
    }

    Rectangle {
        id: slab
        anchors.fill: parent
        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 1 - root.solidity)
        topLeftRadius: root.edge === Qt.LeftEdge || root.edge === Qt.TopEdge ? 0 : root.round
        topRightRadius: root.edge === Qt.RightEdge || root.edge === Qt.TopEdge ? 0 : root.round
        bottomLeftRadius: root.edge === Qt.LeftEdge || root.edge === Qt.BottomEdge ? 0 : root.round
        bottomRightRadius: root.edge === Qt.RightEdge || root.edge === Qt.BottomEdge ? 0 : root.round
        MouseArea { anchors.fill: parent }
    }
    RoundCorner { // The curve before it (above, or on its left), and the one after
        implicitSize: root.flare
        color: slab.color
        x: root.edge === Qt.LeftEdge ? 0 : root.edge === Qt.RightEdge ? root.width - width : -width
        y: root.upright ? -height : root.edge === Qt.TopEdge ? 0 : root.height - height
        corner: root.edge === Qt.LeftEdge ? RoundCorner.CornerEnum.BottomLeft
            : root.edge === Qt.TopEdge ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.BottomRight
    }
    RoundCorner {
        implicitSize: root.flare
        color: slab.color
        x: root.edge === Qt.LeftEdge ? 0 : root.edge === Qt.RightEdge ? root.width - width : root.width
        y: root.upright ? root.height : root.edge === Qt.TopEdge ? 0 : root.height - height
        corner: root.edge === Qt.RightEdge ? RoundCorner.CornerEnum.TopRight
            : root.edge === Qt.BottomEdge ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.TopLeft
    }
    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.pad }
        spacing: 10
    }
}
