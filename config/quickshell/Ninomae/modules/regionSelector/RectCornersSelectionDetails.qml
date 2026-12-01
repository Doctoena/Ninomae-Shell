import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Shapes
Item {
    id: root
    required property real regionX
    required property real regionY
    required property real regionWidth
    required property real regionHeight
    required property real mouseX
    required property real mouseY
    required property color color
    required property color overlayColor
    property real pixelRatio: 1 // The monitor's scale: the card says the image's size in pixels
    property var action // What letting go does (RegionSelection.SnipAction), for the card
    property real bottomReserve: 0 // The toolbar's height: the card goes over the box rather than under it
    property bool showAimLines: Config.options.regionSelector.rect.showAimLines
    // Overlay to darken screen
    // Base dark overlay around region
    Rectangle {
        id: darkenOverlay
        z: 1
        anchors {
            left: parent.left
            top: parent.top
            leftMargin: root.regionX - darkenOverlay.border.width
            topMargin: root.regionY - darkenOverlay.border.width
        }
        width: root.regionWidth + darkenOverlay.border.width * 2
        height: root.regionHeight + darkenOverlay.border.width * 2
        color: "transparent"
        border.color: root.overlayColor
        border.width: Math.max(root.width, root.height)
    }
    // The box's edge, with a soft glow going out from it
    Repeater {
        model: root.drawn ? 4 : 0
        Rectangle {
            required property int index
            z: 1
            x: root.regionX - index - 1
            y: root.regionY - index - 1
            width: root.regionWidth + (index + 1) * 2
            height: root.regionHeight + (index + 1) * 2
            radius: 1 + index
            color: "transparent"
            border { width: 1; color: ColorUtils.transparentize(root.color, [0.2, 0.75, 0.88, 0.95][index]) }
        }
    }
    // Brackets just outside its corners, as a camera's
    Repeater {
        model: root.drawn ? 4 : 0
        Shape {
            id: bracket
            required property int index
            readonly property int sx: index % 2 === 0 ? 1 : -1
            readonly property int sy: index < 2 ? 1 : -1
            readonly property real along: Math.min(22, root.regionWidth / 3 + 4)
            readonly property real down: Math.min(22, root.regionHeight / 3 + 4)
            z: 2
            x: root.regionX + (sx > 0 ? -5 : root.regionWidth + 5)
            y: root.regionY + (sy > 0 ? -5 : root.regionHeight + 5)
            preferredRendererType: Shape.CurveRenderer // Antialiases by itself: no layer needed
            ShapePath {
                strokeWidth: 4
                strokeColor: root.color
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: bracket.sx * bracket.along; startY: 0
                PathLine { x: bracket.sx * 6; y: 0 }
                PathQuad { x: 0; y: bracket.sy * 6; controlX: 0; controlY: 0 }
                PathLine { x: 0; y: bracket.sy * bracket.down }
            }
        }
    }
    // Its size, on the edges it measures (in the image's pixels). A small box has no room: the card says it then
    readonly property bool sizeOnEdges: regionWidth >= 110 && regionHeight >= 90
    EdgeSize {
        visible: root.drawn && root.sizeOnEdges
        x: Math.max(4, Math.min(root.width - width - 4, root.regionX + (root.regionWidth - width) / 2))
        y: Math.max(4, root.regionY - height / 2)
        text: Math.round(root.regionWidth * root.pixelRatio)
    }
    EdgeSize {
        visible: root.drawn && root.sizeOnEdges
        x: Math.min(root.width - width - 4, root.regionX + root.regionWidth - width / 2)
        y: Math.max(4, Math.min(root.height - height - 4, root.regionY + (root.regionHeight - height) / 2))
        text: Math.round(root.regionHeight * root.pixelRatio)
    }
    component EdgeSize: Rectangle {
        property alias text: sizeText.text
        z: 3
        width: sizeText.implicitWidth + 22
        height: 24
        radius: 12
        color: Appearance.colors.colGlassUnblurred
        border { width: 1; color: ColorUtils.transparentize(root.color, 0.6) }
        StyledText {
            id: sizeText
            anchors.centerIn: parent
            font.family: Appearance.font.family.numbers
            font.features: { "tnum": 1 }
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.Bold
            color: Appearance.colors.colInk
        }
    }
    readonly property bool drawn: regionWidth > 0 && regionHeight > 0
    // What letting go does, on a card under the box (over it when there's no room under it, inside its foot when
    // there's none either)
    readonly property var actionInfo: RegionFunctions.actionInfo(root.action)
    SelectionCard {
        id: card
        z: 2
        visible: root.drawn
        readonly property real below: root.regionY + root.regionHeight + 14
        readonly property real above: root.regionY - 18 - height
        x: Math.max(8, Math.min(root.width - width - 8, root.regionX + (root.regionWidth - width) / 2))
        y: below + height <= root.height - root.bottomReserve ? below
            : above >= 8 ? above
            : Math.min(root.regionY + root.regionHeight, root.height - root.bottomReserve) - height - 10
        actionIcon: root.actionInfo.icon
        actionName: root.actionInfo.name
        colour: root.color
        size: root.sizeOnEdges ? "" : `${Math.round(root.regionWidth * root.pixelRatio)} × ${Math.round(root.regionHeight * root.pixelRatio)}`
        release: root.actionInfo.release
    }
    // Aim lines
    Rectangle { // Vertical
        visible: root.showAimLines
        opacity: 0.35
        z: 2
        x: root.mouseX
        anchors {
            top: parent.top
            bottom: parent.bottom
        }
        width: 1
        color: root.color
    }
    Rectangle { // Horizontal
        visible: root.showAimLines
        opacity: 0.35
        z: 2
        y: root.mouseY
        anchors {
            left: parent.left
            right: parent.right
        }
        height: 1
        color: root.color
    }
    // Mouse coordinate badge
    Rectangle {
        visible: root.showAimLines
        z: 3
        x: root.mouseX + 12
        y: root.mouseY + 12
        color: Appearance.colors.colGlassUnblurred
        border { width: 1; color: Appearance.colors.colGlassFieldRim }
        radius: height / 2
        implicitWidth: coordText.implicitWidth + 14
        implicitHeight: 24
        StyledText {
            id: coordText
            anchors.centerIn: parent
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
            text: `${Math.round(root.mouseX)}, ${Math.round(root.mouseY)}`
        }
    }
}
