import QtQuick
import Ninomae.Blobs

// Every way the shell uses the blobs, on stripes (so a wrong alpha shows): BlobDrawerBackground's two shapes, hung from
// the bar, flipped (the launcher), turned (its side menus), joined to another drawer's group (its panels)
Rectangle {
    id: root
    property string scene: ""
    property bool bench: false
    property int step: 0
    readonly property var scenes: ["sidebar", "popup", "wide", "osd", "opaque", "launcher", "menu", "joined", "joinedWide", "twoGroups", "resize", "sideways", "diagonal", "radius", "late", "shown", "regroup", "crowd"]
    readonly property int steps: 24
    readonly property real slide: { const t = Math.min(1, step / (bench ? 40 : 18)); return 1 - Math.pow(1 - t, 3); }
    property var tracked: null
    readonly property string deformText: tracked ? [tracked.m11, tracked.m12, tracked.m21, tracked.m22, tracked.m14, tracked.m24].map(v => v.toFixed(5)).join(" ") : ""
    color: "#20242c"
    Row { Repeater { model: 45; Rectangle { required property int index; width: 20; height: 700; color: index % 2 ? "#3a6ea5" : "#e8d8b0" } } }

    component Drawer: Item {
        id: d
        property real dx: 0
        property real dy: 0
        property real dw: 0
        property real dh: 0
        property real dr: 24
        property real barX: -400
        property real barW: width + 800
        property real barR: 0
        property real smoothing: 20
        property color fill: "#1a1424"
        property BlobGroup joinGroup: null
        readonly property alias group: g
        readonly property alias blob: b
        anchors.fill: parent
        opacity: 0.8
        BlobGroup { id: g; color: d.fill; smoothing: d.smoothing }
        BlobRect { group: d.joinGroup ? null : g; x: d.barX; y: -40; implicitWidth: d.barW; implicitHeight: 40; radius: d.barR; deformScale: 0 }
        BlobRect { id: b; group: d.joinGroup ?? g; yields: d.joinGroup !== null; x: d.dx; y: d.dy - 60; implicitWidth: d.dw; implicitHeight: d.dh + 60; radius: d.dr; deformScale: 0.1 / 10000 }
    }
    Loader {
        x: 0; y: 60; width: 900; height: 640
        sourceComponent: ({ sidebar: sidebar, popup: popup, wide: wide, osd: osd, opaque: opaque, launcher: launcher, menu: menu, joined: joined, joinedWide: joinedWide, twoGroups: twoGroups, resize: resize, sideways: sideways, diagonal: diagonal, radius: radiusScene, late: late, shown: shown, regroup: regroup, crowd: crowd })[root.scene] ?? null
        clip: true
        onLoaded: root.tracked = Qt.binding(() => item.blob?.deformMatrix ?? null)
    }
    Component { id: sidebar; Drawer { dx: 440; dw: 440; dh: 600; dy: -640 * (1 - root.slide); barW: 1288; barR: 18 } }
    Component { id: popup; Drawer { dx: 300; dw: 300; dh: 220; dy: -260 * (1 - root.slide) } }
    Component { id: wide; Drawer { dx: 40; dw: 820; dh: 420; dy: -440 * (1 - root.slide); dr: 30; smoothing: 16 } }
    Component { id: osd; Drawer { dx: 350; dw: 200; dh: 44; dy: -70 * (1 - root.slide); dr: 22 } }
    Component { id: opaque; Drawer { opacity: 1; dx: 300; dw: 300; dh: 220; dy: -260 * (1 - root.slide); fill: "#cc5a3a" } }
    Component { // Flipped, as the launcher
        id: launcher
        Item { readonly property var blob: l.blob; anchors.fill: parent; transform: Scale { yScale: -1; origin.y: 320 } Drawer { id: l; dx: 50; dw: 800; dh: 400; dy: -440 * (1 - root.slide); smoothing: 24 } }
    }
    Component { // Turned, as the game page's side menus
        id: menu
        Item { readonly property var blob: m.blob; anchors.fill: parent; Item { width: 640; height: 900; x: 130; y: -130; rotation: -90; Drawer { id: m; dx: 200; dw: 220; dh: 230; dy: -250 * (1 - root.slide) } } }
    }
    Component { // A panel growing out of the launcher, in its group but another frame
        id: joined
        Item { readonly property var blob: p.blob; anchors.fill: parent
            Item { anchors.fill: parent; transform: Scale { yScale: -1; origin.y: 320 } Drawer { id: base; dx: 50; dw: 800; dh: 300; smoothing: 24 } }
            Item { x: 0; y: 0; width: 900; height: 340; transform: Scale { yScale: -1; origin.y: 170 } Drawer { id: p; joinGroup: base.group; dx: 200; dw: 420; dh: 250; dy: -270 * (1 - root.slide); dr: 24 } } }
    }
    Component { // The same, as wide as the launcher nearly: its curves meet the launcher's corners
        id: joinedWide
        Item { readonly property var blob: p2.blob; anchors.fill: parent
            Item { anchors.fill: parent; transform: Scale { yScale: -1; origin.y: 320 } Drawer { id: base2; dx: 50; dw: 800; dh: 300; smoothing: 24 } }
            Item { x: 0; y: 0; width: 900; height: 340; transform: Scale { yScale: -1; origin.y: 170 } Drawer { id: p2; joinGroup: base2.group; dx: 76; dw: 748; dh: 250; dy: -270 * (1 - root.slide); dr: 24 } } }
    }
    Component { id: twoGroups; Item { readonly property var blob: a.blob; anchors.fill: parent; Drawer { id: a; dx: 60; dw: 300; dh: 300; dy: -320 * (1 - root.slide) } Drawer { dx: 420; dw: 400; dh: 200; dy: -220 * (1 - root.slide); fill: "#203830" } } }
    Component { id: resize; Drawer { dx: 200; dw: 300 + 200 * root.slide; dh: 150 + 300 * root.slide } } // Growing in place, gently at the end
    Component { id: sideways; Drawer { dx: 40 + 500 * root.slide; dw: 260; dh: 260 } }
    Component { id: diagonal; Drawer { dx: 40 + 500 * root.slide; dy: -200 * (1 - root.slide); dw: 260; dh: 260 } }
    Component { id: radiusScene; Drawer { dx: 300; dw: 300; dh: 200; dr: 4 + 80 * root.slide; smoothing: 8 + 20 * root.slide } }
    // Coming and going: each ends as `popup` does at rest
    Component { id: late; Item { anchors.fill: parent; Loader { anchors.fill: parent; active: root.step > 5; sourceComponent: Drawer { dx: 300; dw: 300; dh: 220 } } } } // Loaded later, in place
    Component { id: shown; Item { anchors.fill: parent; Item { anchors.fill: parent; visible: root.step > 7; Drawer { dx: 300; dw: 300; dh: root.step > 3 ? 220 : 120 } } } } // Resized while hidden
    Component { id: regroup; Item { anchors.fill: parent; Drawer { id: host } Drawer { joinGroup: root.step > 5 ? host.group : null; dx: 300; dw: 300; dh: 220 } } } // Joins another group
    // More than fit in a rect's list: none of them may be left undrawn
    Component { id: crowd; Item { anchors.fill: parent; opacity: 0.8; BlobGroup { id: cg; color: "#1a1424"; smoothing: 20 } Repeater { model: 12; BlobRect { required property int index; group: cg; x: 60 + index * 64; y: 60 + (index % 3) * 30; implicitWidth: 60; implicitHeight: 90; radius: 16; deformScale: 0 } } } }
}
