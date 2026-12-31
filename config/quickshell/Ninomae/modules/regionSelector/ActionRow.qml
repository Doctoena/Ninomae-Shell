pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * What to do with the box, in a capsule under it. Adjusting: Copy first, solid and named (Enter), then Save and
 * Markup as icons, and a menu with Save as, the text in it and a web search. Drawing: Copy, Save, and Save as in the
 * menu, the drawing with it. Keys in the tooltips.
 */
Panel {
    id: root
    property bool drawing: false
    property string saveTip: Translation.tr("Save it to your screenshots folder (Ctrl+S)")
    property bool menuOpen: false
    property bool menuAbove: false // No room for the menu under the row
    readonly property real menuHeight: menu.height + 10
    signal picked(string what) // copy, save, saveas, markup, text, search
    onDrawingChanged: menuOpen = false
    onVisibleChanged: menuOpen = false
    function pick(what) {
        menuOpen = false;
        picked(what);
    }
    padding: 6
    spacing: 0
    blocking: true

    readonly property var menuEntries: [
        { id: "saveas", icon: "save_as", name: Translation.tr("Save as…"), tip: Translation.tr("Save it where you choose (Ctrl+Shift+S)") },
        ...(drawing ? [] : [
            { id: "text", icon: "text_fields", name: Translation.tr("Copy the text"), tip: Translation.tr("Copy the text in it (T)") },
            { id: "search", icon: "image_search", name: Translation.tr("Search the web"), tip: Translation.tr("Search the web for it (F). Uploads it to a public file host first") },
        ]),
    ]

    Piece { icon: "content_copy"; label: Translation.tr("Copy"); solid: true; tip: Translation.tr("Copy it, and keep it as your settings say (Enter, Ctrl+C)"); onClicked: root.pick("copy") }
    Item { width: 4; height: 1 }
    Piece { icon: "save"; tip: root.saveTip; onClicked: root.pick("save") }
    Piece { visible: !root.drawing; icon: "draw"; tip: Translation.tr("Draw on it before it's copied (E)"); onClicked: root.pick("markup") }
    Piece { icon: "more_horiz"; tip: Translation.tr("More"); open: root.menuOpen; onClicked: root.menuOpen = !root.menuOpen }

    Rectangle { // The menu, in line with the row's end
        id: menu
        parent: root
        visible: root.menuOpen
        x: Math.max(root.width - width, 12 - root.x)
        y: root.menuAbove ? -height - 10 : root.height + 10
        width: 226
        height: list.height + 12
        radius: 24
        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.02)
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { anchors.fill: parent }
        Column {
            id: list
            x: 6
            y: 6
            Repeater {
                model: root.menuEntries
                Rectangle {
                    id: entry
                    required property var modelData
                    width: menu.width - 12
                    height: 36
                    radius: 18
                    color: Appearance.ink(entryMouse.containsMouse ? 0.1 : 0)
                    MaterialSymbol {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.icon
                        iconSize: 18
                        color: Appearance.colors.colInk
                    }
                    StyledText {
                        x: 40
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.name
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colInk
                    }
                    MouseArea { id: entryMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pick(entry.modelData.id) }
                    StyledToolTip { extraVisibleCondition: entryMouse.containsMouse; text: entry.modelData.tip }
                }
            }
        }
    }
}
