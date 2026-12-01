pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// Region selector toolbar (V1d): a drawer rising from the bottom edge, joined to it by curves like the bar's drawers.
// What a release does (screenshot / edit / search / text), the selection's shape, then whole screen and close, as
// icons in round wells: the one in use a capsule lit in its colour with its name, every key in its tooltip. What letting
// go does is said on the box itself (SelectionCard). While you draw (tucked) it sinks, and a small tab says what's in use.
// The selector's dark unblurred glass (a blur would blur the frozen screen, and with Glass panels off it's solid) with a
// fine rim round its curves and top.
// Picks go up through actionPicked and selectionModePicked: the selector keeps them, for every screen
Item {
    id: root
    property var action
    property var selectionMode
    signal actionPicked(var action)
    signal selectionModePicked(var mode)
    signal dismiss()
    signal captureScreen()
    property var releaseAction: action // What letting go does now (a right-button drag edits): the tab's
    property bool tucked: false
    readonly property real tabHeight: tab.height

    implicitWidth: full.width
    implicitHeight: full.height

    Drawer { // The tab
        id: tab
        readonly property var info: RegionFunctions.actionInfo(root.releaseAction)
        join: 14
        corner: 14
        width: tabRow.implicitWidth + 24 + join * 2
        height: 38
        y: root.height - (root.tucked ? height : 0)
        opacity: root.tucked ? 1 : 0
        Row {
            id: tabRow
            anchors.centerIn: parent
            spacing: 8
            TabPart { symbol: tab.info.icon; text: tab.info.name; colour: tab.info.colour }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1; height: 14
                color: Appearance.ink(0.14)
            }
            TabPart {
                readonly property bool circle: root.selectionMode === RegionSelection.SelectionMode.Circle
                symbol: circle ? "gesture" : "crop_free"
                text: circle ? Translation.tr("Circle") : Translation.tr("Box")
                colour: Appearance.colors.colPrimary
            }
        }
    }
    Drawer { // The whole of it
        id: full
        join: 23
        corner: 32
        width: groups.implicitWidth + 24 + join * 2
        height: groups.implicitHeight + 20
        y: root.tucked ? root.height : 0
        opacity: root.tucked ? 0 : 1
        enabled: !root.tucked
        RowLayout {
            id: groups
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 }
            spacing: 8
            Strip {
                model: [RegionSelection.SnipAction.Copy, RegionSelection.SnipAction.Edit, RegionSelection.SnipAction.Search,
                    RegionSelection.SnipAction.CharRecognition].map(a => {
                    const info = RegionFunctions.actionInfo(a);
                    return { action: a, icon: info.icon, label: info.name, tip: info.tip, colour: info.colour };
                })
                isActive: entry => root.action === entry.action
                onPicked: entry => root.actionPicked(entry.action)
            }
            Strip {
                model: [
                    { mode: RegionSelection.SelectionMode.RectCorners, icon: "crop_free", label: Translation.tr("Box"), tip: Translation.tr("Rectangle, or click a window (Tab)") },
                    { mode: RegionSelection.SelectionMode.Circle, icon: "gesture", label: Translation.tr("Circle"), tip: Translation.tr("Circle around it (Tab)") },
                ]
                isActive: entry => root.selectionMode === entry.mode
                onPicked: entry => root.selectionModePicked(entry.mode)
            }
            Strip {
                model: [
                    { id: "screen", icon: "fullscreen", tip: Translation.tr("Whole screen (Enter)") },
                    { id: "close", icon: "close", tip: Translation.tr("Close (Esc)") },
                ]
                isActive: entry => false
                onPicked: entry => entry.id === "screen" ? root.captureScreen() : root.dismiss()
            }
        }
    }

    // A group of buttons, in a well, 4 px round them
    component Strip: Item {
        id: strip
        property var model: []
        property var isActive: entry => false
        signal picked(var entry)
        readonly property real pad: 4
        implicitWidth: chips.implicitWidth + pad * 2
        implicitHeight: chips.implicitHeight + pad * 2
        GlassWell {
            anchors.fill: parent
            radius: height / 2
        }
        Row {
            id: chips
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: strip.model
                delegate: Chip {
                    required property var modelData
                    icon: modelData.icon
                    label: modelData.label ?? ""
                    tip: modelData.tip
                    colour: modelData.colour ?? Appearance.colors.colPrimary
                    active: strip.isActive(modelData)
                    onClicked: strip.picked(modelData)
                }
            }
        }
    }
    // A button: its icon, and when it's the one in use a capsule lit in its colour, the icon on a round and its name
    component Chip: Rectangle {
        id: chip
        property string icon
        property string label: ""
        property string tip
        property color colour: Appearance.colors.colPrimary
        property bool active: false
        signal clicked()
        readonly property bool showLabel: active && label !== ""
        implicitWidth: showLabel ? labelText.implicitWidth + 58 : 44
        implicitHeight: 44
        Behavior on implicitWidth { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        clip: true
        radius: height / 2
        color: (mouse.containsMouse && !chip.active ? Appearance.colors.colWellRowHover : ColorUtils.transparentize(Appearance.colors.colWellRowHover, 1))
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        LitCapsule {
            anchors.fill: parent
            colour: chip.colour
            strength: 2
            opacity: chip.active ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
        Rectangle {
            id: disc
            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
            width: 32; height: 32
            radius: 16
            color: ColorUtils.transparentize(chip.colour, chip.active ? 0 : 1)
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            MaterialSymbol {
                anchors.centerIn: parent
                text: chip.icon
                iconSize: 20
                fill: chip.active ? 1 : 0
                color: chip.active ? RegionFunctions.inkOn(chip.colour) : Appearance.colors.colOnLayer3
            }
        }
        StyledText {
            id: labelText
            anchors { left: disc.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
            opacity: chip.showLabel ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
            text: chip.label
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.Medium
            color: Appearance.colors.colInk
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
        StyledToolTip {
            extraVisibleCondition: mouse.containsMouse
            text: chip.tip
        }
    }
    // One of the tab's parts: an icon on a small round, its name
    component TabPart: Row {
        id: part
        property string symbol
        property string text
        property color colour
        spacing: 7
        Rectangle {
            width: 22; height: 22
            radius: 11
            color: part.colour
            MaterialSymbol {
                anchors.centerIn: parent
                text: part.symbol
                iconSize: 14
                fill: 1
                color: RegionFunctions.inkOn(part.colour)
            }
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: part.text
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.Medium
            color: Appearance.colors.colInk
        }
    }
    // A drawer on the bottom edge: its sides rise from it in curves, round at its top, with a fine rim from one curve's
    // tip round to the other's (none along the edge) and a light along its top. Slides and fades as it comes and goes
    component Drawer: Item {
        id: drawer
        property real join
        property real corner
        readonly property real topCorner: Math.min(corner, height - join) // Never past where the curve from the edge ends
        anchors.horizontalCenter: parent.horizontalCenter
        Behavior on y { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer // Antialiases by itself: no layer needed
            ShapePath {
                strokeColor: "transparent"
                fillColor: Appearance.colors.colGlassUnblurred
                strokeWidth: 1
                startX: 0; startY: drawer.height
                PathArc { x: drawer.join; y: drawer.height - drawer.join; radiusX: drawer.join; radiusY: drawer.join; direction: PathArc.Counterclockwise }
                PathLine { x: drawer.join; y: drawer.topCorner }
                PathArc { x: drawer.join + drawer.topCorner; y: 0; radiusX: drawer.topCorner; radiusY: drawer.topCorner }
                PathLine { x: drawer.width - drawer.join - drawer.topCorner; y: 0 }
                PathArc { x: drawer.width - drawer.join; y: drawer.topCorner; radiusX: drawer.topCorner; radiusY: drawer.topCorner }
                PathLine { x: drawer.width - drawer.join; y: drawer.height - drawer.join }
                PathArc { x: drawer.width; y: drawer.height; radiusX: drawer.join; radiusY: drawer.join; direction: PathArc.Counterclockwise }
            }
            ShapePath {
                strokeColor: Appearance.colors.colGlassFieldRim
                fillColor: "transparent"
                strokeWidth: 1
                startX: 0; startY: drawer.height
                PathArc { x: drawer.join; y: drawer.height - drawer.join; radiusX: drawer.join; radiusY: drawer.join; direction: PathArc.Counterclockwise }
                PathLine { x: drawer.join; y: drawer.topCorner }
                PathArc { x: drawer.join + drawer.topCorner; y: 0; radiusX: drawer.topCorner; radiusY: drawer.topCorner }
                PathLine { x: drawer.width - drawer.join - drawer.topCorner; y: 0 }
                PathArc { x: drawer.width - drawer.join; y: drawer.topCorner; radiusX: drawer.topCorner; radiusY: drawer.topCorner }
                PathLine { x: drawer.width - drawer.join; y: drawer.height - drawer.join }
                PathArc { x: drawer.width; y: drawer.height; radiusX: drawer.join; radiusY: drawer.join; direction: PathArc.Counterclockwise }
            }
        }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: drawer.join + drawer.corner; rightMargin: drawer.join + drawer.corner; topMargin: 1 }
            strength: 0.35
        }
    }
}
