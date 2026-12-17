import qs.modules.common
import QtQuick
import Quickshell.Widgets

/**
 * A tag's banner art (the Tags panel): its games' art side by side, each in an even slice on a slant with a
 * thin light seam, shaded for the text on it. The art decodes at a fixed size, as the banner's width eases
 * between slim and open (a decode size following it flickers). Its corners per side, for the joined strip; the
 * showing one washed faintly in the accent from the bottom (`washed`).
 */
ClippingRectangle {
    id: root
    property var arts: [] // Paths or URLs, up to three
    property real shadeLeft: 0.85 // The shade's opacity at the left and right edges (the text is on the left)
    property real shadeRight: 0.35
    property real radiusLeft: 18
    property real radiusRight: 18
    property bool washed: false
    readonly property int slices: Math.max(1, arts.length)
    readonly property real slant: 14 // Degrees from upright
    readonly property real _sin: Math.sin(slant * Math.PI / 180)
    readonly property real _cos: Math.cos(slant * Math.PI / 180)
    function _src(a) { return a.startsWith("/") ? "file://" + a : a; }

    topLeftRadius: radiusLeft; bottomLeftRadius: radiusLeft
    topRightRadius: radiusRight; bottomRightRadius: radiusRight
    color: Appearance.colors.colLayer2

    Image { // The first game's art under all of it
        anchors.fill: parent
        visible: root.arts.length > 0
        source: root.arts.length > 0 ? root._src(root.arts[0]) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 768
    }
    // Each further slice clipped to all right of its slanted edge, over the one before: a clip turned by the
    // slant, holding the art turned back, so it sits upright (as ArtBanner's)
    Repeater {
        model: root.arts.slice(1)
        Item {
            id: slice
            required property string modelData
            required property int index
            readonly property real mid: root.width * (index + 1) / root.slices // The edge, at half height
            readonly property real end: root.width * (index + 2) / root.slices
            readonly property real extra: root.height
            readonly property real x0: mid + (root.height / 2 + extra) * root._sin / root._cos
            x: x0; y: -extra
            width: root.width + root.height * 2; height: root.height * 3
            rotation: root.slant
            transformOrigin: Item.TopLeft
            clip: true
            opacity: sliceArt.status === Image.Ready ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
            Item {
                x: -slice.x0 * root._cos + slice.extra * root._sin
                y: slice.x0 * root._sin + slice.extra * root._cos
                width: root.width; height: root.height
                rotation: -root.slant
                transformOrigin: Item.TopLeft
                Image {
                    id: sliceArt
                    x: (slice.mid + slice.end) / 2 - root.width / 2 // Centred on its slice
                    width: root.width; height: root.height
                    source: root._src(slice.modelData)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 768
                }
            }
            Rectangle { // The seam
                width: 1.5; height: parent.height
                color: Qt.rgba(1, 1, 1, 0.35)
            }
        }
    }
    Rectangle { // Shade for the text (made solid: the background colour can be translucent)
        id: shade
        anchors.fill: parent
        readonly property color base: Appearance.colors.colArtShade
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(shade.base.r, shade.base.g, shade.base.b, root.shadeLeft) }
            GradientStop { position: 1.0; color: Qt.rgba(shade.base.r, shade.base.g, shade.base.b, root.shadeRight) }
        }
    }
    Rectangle { // The wash: the accent, faint, from the bottom up, so the art still shows through
        id: wash
        anchors.fill: parent
        opacity: root.washed ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
        readonly property color tint: Appearance.colors.colArtAccent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(wash.tint.r, wash.tint.g, wash.tint.b, 0) }
            GradientStop { position: 0.45; color: Qt.rgba(wash.tint.r, wash.tint.g, wash.tint.b, 0.04) }
            GradientStop { position: 1.0; color: Qt.rgba(wash.tint.r, wash.tint.g, wash.tint.b, 0.26) }
        }
    }
}
