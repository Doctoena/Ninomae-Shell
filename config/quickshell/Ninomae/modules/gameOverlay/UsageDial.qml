import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Shapes

// A dial of the in-game overlay's performance card: the value in the middle of an arc open at its foot, a white tick
// where the session's average is (average, 0–1, below 0: none), a note in the gap (the temperature) and a line under
// it. `inner` (0–1, below 0: none) is a thin arc inside it: its memory. Warning: red. Pointed at, the tip
Item {
    id: root
    property real size: 112
    property string valueText
    property string unit: ""
    property string label
    property string note: ""
    property string under: ""
    property string tip: ""
    property real fraction: 0
    property real average: -1
    property real inner: -1
    property color colour: Appearance.colors.colPrimary
    property bool warning: false
    readonly property color accent: warning ? Appearance.colors.colError : colour
    readonly property real stroke: Math.max(6, size / 15)
    property real shownFraction: Math.max(0, Math.min(1, fraction))
    Behavior on shownFraction { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
    implicitWidth: size
    implicitHeight: size + 20
    readonly property real arcRadius: (size - stroke) / 2 - 3
    readonly property real startAngle: 136.8
    readonly property real sweep: 266.4

    Halo {
        colour: root.accent
        strength: 0.2
        reach: root.size * 0.6
        centreX: root.width / 2
        centreY: root.size / 2
    }
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.size
        height: root.size
        Arc { radius: root.arcRadius; thickness: root.stroke; from: Appearance.ink(0.09); to: from }
        Arc {
            visible: root.shownFraction > 0
            radius: root.arcRadius
            thickness: root.stroke
            fraction: root.shownFraction
            from: ColorUtils.transparentize(root.accent, 0.55)
            to: root.accent
        }
        Arc { visible: root.inner >= 0; radius: root.arcRadius - root.stroke - 1; thickness: 3.5; from: Appearance.ink(0.09); to: from }
        Arc {
            visible: root.inner > 0
            radius: root.arcRadius - root.stroke - 1
            thickness: 3.5
            fraction: Math.max(0, Math.min(1, root.inner))
            from: Appearance.ink(0.5)
            to: from
        }
        Rectangle { // The session's average, a tick across the arc
            visible: root.average >= 0
            x: parent.width / 2
            y: parent.height / 2 - height / 2
            width: root.arcRadius + root.stroke / 2 + 2
            height: 2
            color: "transparent"
            transformOrigin: Item.Left
            rotation: root.startAngle + root.sweep * Math.max(0, Math.min(1, root.average))
            antialiasing: true
            Rectangle {
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: root.stroke + 3
                color: Appearance.colors.colInk
                antialiasing: true
            }
        }
    }
    Row { // The value, its unit small
        id: value
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.size * 0.45 - height / 2
        StyledText {
            id: number
            text: root.valueText
            font.family: Appearance.font.family.numbers
            font.pixelSize: Math.round(root.size * (root.size > 130 ? 0.3 : 0.25))
            font.weight: Font.DemiBold
            color: root.warning ? ColorUtils.mix(root.accent, Appearance.colors.colInk, 0.6) : Appearance.colors.colInk
        }
        StyledText {
            visible: root.unit !== ""
            anchors.baseline: number.baseline
            text: root.unit
            font.family: Appearance.font.family.numbers
            font.pixelSize: Math.round(number.font.pixelSize * 0.6)
            color: number.color
        }
    }
    StyledText {
        anchors { top: value.bottom; topMargin: -3; horizontalCenter: parent.horizontalCenter }
        text: root.label
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: ColorUtils.mix(root.accent, Appearance.colors.colInk, 0.5)
    }
    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.size - height - 4
        text: root.note
        font.family: Appearance.font.family.numbers
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: Appearance.colors.colInk
    }
    StyledText {
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        text: root.under
        font.family: Appearance.font.family.numbers
        font.pixelSize: 11
        color: Appearance.colors.colSubtext
    }
    HoverHandler { id: hover }
    StyledToolTip {
        extraVisibleCondition: hover.hovered && root.tip !== ""
        text: root.tip
    }

    // An arc from the dial's start, its colour running from one corner to the other: a filled band with round ends, as
    // a stroke can't have a gradient
    component Arc: Shape {
        id: arc
        property real radius
        property real thickness
        property real fraction: 1
        property color from
        property color to
        readonly property real swept: root.sweep * fraction
        readonly property real centre: width / 2
        function at(angle) { return Qt.point(centre + radius * Math.cos(angle * Math.PI / 180), centre + radius * Math.sin(angle * Math.PI / 180)); }
        readonly property point head: at(root.startAngle)
        readonly property point tail: at(root.startAngle + swept)
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer // Smooth edges without multisampling or a layer
        ShapePath {
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: arc.height
                x2: arc.width; y2: 0
                GradientStop { position: 0; color: arc.from }
                GradientStop { position: 1; color: arc.to }
            }
            PathAngleArc { centerX: arc.centre; centerY: arc.centre; radiusX: arc.radius + arc.thickness / 2; radiusY: radiusX; startAngle: root.startAngle; sweepAngle: arc.swept }
            PathAngleArc { moveToStart: false; centerX: arc.tail.x; centerY: arc.tail.y; radiusX: arc.thickness / 2; radiusY: radiusX; startAngle: root.startAngle + arc.swept; sweepAngle: 180 }
            PathAngleArc { moveToStart: false; centerX: arc.centre; centerY: arc.centre; radiusX: arc.radius - arc.thickness / 2; radiusY: radiusX; startAngle: root.startAngle + arc.swept; sweepAngle: -arc.swept }
            PathAngleArc { moveToStart: false; centerX: arc.head.x; centerY: arc.head.y; radiusX: arc.thickness / 2; radiusY: radiusX; startAngle: root.startAngle + 180; sweepAngle: 180 }
        }
    }
}
