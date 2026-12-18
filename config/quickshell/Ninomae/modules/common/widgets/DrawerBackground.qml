import qs
import qs.modules.common
import QtQuick
import QtQuick.Shapes
import Quickshell

/**
 * Background of a drawer that slides out of the bar: the gooey blob (overview/BlobDrawerBackground.qml,
 * from the Ninomae.Blobs plugin) joined to the bar, or a plain rounded panel without the plugin.
 * Fill the drawer's window with it and bind the drawer's rectangle; give the content
 *     transform: Matrix4x4 { matrix: background.deformMatrix }
 * so it wobbles with the blob.
 * followBar: a drawer hanging from the bar, which becomes a free-standing card while there's no bar on its
 * screen (a fullscreen game, or the bar turned off), instead of a join to nothing.
 * edgeLight (glass): the bar's fine edge light carried on round the drawer, from the tip of one join curve to the
 * other's, as the game page's rail carries its own round its side menus. It grows with the drawer as it opens.
 */
Item {
    id: root
    property real drawerX
    property real drawerY
    property real drawerWidth
    property real drawerHeight
    property real drawerRadius
    // Where the window is on its screen, so the stand-in bar the blob merges with lines up with the
    // real one. Leave at 0 for windows that are centred on the screen
    property real screenWidth: 0
    property real windowScreenX: 0
    property real barHeight: Appearance.sizes.baseBarHeight
    property real barRadius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
    property color fillColor: Appearance.colors.colLayer0
    // The bar's own (BarContent): a drawer joined to it is the same glass, so there's no step at the join (with the
    // bar's wells, a different shade read as a line along it)
    property real fillOpacity: Appearance.colors.glassOn ? 0.8 : 0.92
    property real fallbackRadius: drawerRadius
    property real smoothing: 20 // How far its gooey joins reach (the curves' radius)
    property bool active: true
    property bool followBar: false
    property bool edgeLight: true
    readonly property bool attached: !followBar || GlobalStates.barShownOn(root.QsWindow.window?.screen ?? null)

    // The item, not the status: while the loader unloads, the status still says Ready for a moment
    readonly property matrix4x4 deformMatrix: blobLoader.item && attached ? blobLoader.item.deformMatrix : Qt.matrix4x4()
    // The blob's group, for a drawer growing out of this one to join (null without the plugin)
    readonly property var blobGroup: blobLoader.item && attached ? blobLoader.item.blobGroup : null

    Loader {
        id: blobLoader
        anchors.fill: parent
        active: root.active
        // Hidden, not unloaded, while it's a card: a freshly loaded blob didn't draw its join to the bar
        // until the drawer next changed size
        visible: root.attached
        source: Qt.resolvedUrl("../../overview/BlobDrawerBackground.qml")
        onLoaded: {
            item.barBottom = 0;
            item.barHeight = Qt.binding(() => root.barHeight);
            item.barRadius = Qt.binding(() => root.barRadius);
            item.fillColor = Qt.binding(() => root.fillColor);
            item.fillOpacity = Qt.binding(() => root.fillOpacity);
            item.smoothing = Qt.binding(() => root.smoothing);
            item.screenWidth = Qt.binding(() => root.screenWidth);
            item.windowScreenX = Qt.binding(() => root.windowScreenX);
            item.drawerX = Qt.binding(() => root.drawerX);
            item.drawerY = Qt.binding(() => root.drawerY);
            item.drawerWidth = Qt.binding(() => root.drawerWidth);
            item.drawerHeight = Qt.binding(() => root.drawerHeight);
            item.drawerRadius = Qt.binding(() => root.drawerRadius);
        }
    }
    // ── The edge light ──
    // Where the stand-in bar ends (as BlobDrawerBackground clamps it)
    readonly property real _barGap: Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut : 0
    readonly property real _barLeft: screenWidth > 0 ? _barGap - windowScreenX : -1e6
    readonly property real _barRight: screenWidth > 0 ? screenWidth - _barGap - windowScreenX : 1e6
    Shape {
        id: edgeLight
        // Half a pixel inside the blob's edge, with its curves worked out as blob.frag's: each join is an arc of
        // radius `smoothing` touching the bar and the drawer, and the bottom corners square off near the bar
        // (BlobRect::squareCorners). While the drawer is short there's no straight side: the join meets the corner
        readonly property real k: root.smoothing
        readonly property real bottomEdge: root.drawerY + root.drawerHeight // Below the bar's edge (y 0)
        readonly property real corner: {
            const t = Math.max(0, Math.min(1, bottomEdge / k));
            return Math.max(Math.min(root.drawerRadius, root.drawerWidth / 2) * t * t * (3 - 2 * t), 2);
        }
        readonly property var leftSide: side(root.drawerX, -1, root._barLeft)
        readonly property var rightSide: side(root.drawerX + root.drawerWidth, 1, root._barRight)
        // edge: the side's x. out: -1 left, 1 right. barEnd: where the bar ends on that side. The join's arc is
        // centred k from the drawer and k from the bar: k below the bar's flat bottom, or R + k from the centre of
        // its rounded end when the drawer is near that end (the sidebar). It meets the corner (or the side, when
        // there's room for one) on the line between them. No bar within reach: the side runs straight up
        function side(edge, out, barEnd) {
            const inner = edge - out * 0.5;
            const cx = edge - out * corner, cy = bottomEdge - corner; // The corner's centre
            const R = root.barRadius, ccx = barEnd - out * R; // The centre of the bar's rounded end (at y -R)
            const straight = { startX: inner, startY: -0.5, joinX: inner, joinY: -0.5, sideX: inner, sideY: cy, cornerX: cx };
            // How far below the bar the arc's centre sits, k out from the drawer at x
            function below(x) {
                const dx = out * (x - ccx);
                if (dx <= 0) return k; // Under the bar's flat bottom
                const h2 = (R + k) * (R + k) - dx * dx;
                return h2 > 0 ? Math.sqrt(h2) - R : -1;
            }
            const firstY = below(edge + out * k);
            if (firstY <= 0.5) return straight;
            const dy0 = Math.max(0, firstY - cy);
            const fx = cx + out * Math.sqrt((corner + k) * (corner + k) - dy0 * dy0);
            const fy = below(fx);
            if (fy <= 0.5) return straight;
            const dy = Math.max(0, fy - cy);
            const f = (k + 0.5) / (corner + k);
            const joinX = fx + (cx - fx) * f, joinY = fy - dy * f;
            // Where the arc leaves the bar: straight above it, or on the rounded end towards it
            let startX = fx, startY = -0.5;
            if (out * (fx - ccx) > 0) {
                const ux = fx - ccx, uy = fy + R, len = Math.sqrt(ux * ux + uy * uy), r = Math.max(R - 0.5, 0);
                startX = ccx + ux / len * r; startY = -R + uy / len * r;
            }
            return { startX, startY, joinX, joinY, sideX: joinX, sideY: Math.max(cy, joinY), cornerX: cx };
        }
        visible: root.edgeLight && root.active && root.attached && blobLoader.status === Loader.Ready && bottomEdge > 1
        anchors.fill: parent
        transform: Matrix4x4 { matrix: root.deformMatrix } // It wobbles with the blob
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Appearance.ink(0.1) // The bar's rim (white 12 % under its 80 % glass)
            strokeWidth: 1
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            startX: edgeLight.leftSide.startX
            startY: edgeLight.leftSide.startY
            PathArc { // Out of the bar, round the join curve into the drawer's side
                x: edgeLight.leftSide.joinX; y: edgeLight.leftSide.joinY
                radiusX: edgeLight.k + 0.5; radiusY: edgeLight.k + 0.5
                direction: PathArc.Clockwise
            }
            PathLine { x: edgeLight.leftSide.sideX; y: edgeLight.leftSide.sideY }
            PathArc {
                x: edgeLight.leftSide.cornerX; y: edgeLight.bottomEdge - 0.5
                radiusX: edgeLight.corner - 0.5; radiusY: edgeLight.corner - 0.5
                direction: PathArc.Counterclockwise
            }
            PathLine { x: edgeLight.rightSide.cornerX; y: edgeLight.bottomEdge - 0.5 }
            PathArc {
                x: edgeLight.rightSide.sideX; y: edgeLight.rightSide.sideY
                radiusX: edgeLight.corner - 0.5; radiusY: edgeLight.corner - 0.5
                direction: PathArc.Counterclockwise
            }
            PathLine { x: edgeLight.rightSide.joinX; y: edgeLight.rightSide.joinY }
            PathArc { // And back into the bar
                x: edgeLight.rightSide.startX; y: edgeLight.rightSide.startY
                radiusX: edgeLight.k + 0.5; radiusY: edgeLight.k + 0.5
                direction: PathArc.Clockwise
            }
        }
    }

    Rectangle { // No bar to join: a card where the drawer is
        visible: root.active && !root.attached && root.drawerHeight > 0
        x: root.drawerX
        y: root.drawerY
        width: root.drawerWidth
        height: root.drawerHeight
        radius: Math.min(root.drawerRadius, root.drawerHeight / 2) // The drawer's own corners
        color: root.fillColor
        opacity: root.fillOpacity
    }
    Rectangle { // Without the plugin (not while it's loading: this one doesn't join the bar)
        visible: blobLoader.status === Loader.Error && root.attached
        x: root.drawerX
        y: root.drawerY - 30 // Tucked up under the bar
        width: root.drawerWidth
        height: root.drawerHeight + 30
        radius: root.fallbackRadius
        color: root.fillColor
        opacity: root.fillOpacity
    }
}
