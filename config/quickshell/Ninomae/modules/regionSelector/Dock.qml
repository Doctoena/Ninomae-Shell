pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import QtQuick

/**
 * The selector's dock, a capsule at the foot of the screen. Picking: how to pick (Area, Window, Screen, the chosen one
 * named), a timer (3 or 10 s, above it) and Close. Drawing (markup): the tools, the inks, three sizes, undo and redo,
 * then Back (Close when it's a saved picture being edited). Every key is in the tooltips.
 */
Panel {
    id: root
    property string phase: "pick" // pick, adjust or markup
    property var shape: RegionSelection.SelectionMode.RectCorners
    property bool quick: false // Opened to do one thing (Search, Text…): no timer
    property bool editing: false // Marking up a saved picture: no box to go back to
    property string tool: "pen"
    property color pen: inks[0]
    property int size: 1 // 0 thin, 1 medium, 2 thick
    property bool canUndo: false
    property bool canRedo: false
    readonly property var inks: ["#ff6b9a", "#ffd166", "#7bd88f", "#6cb6ff", "#ffffff"]
    readonly property var sizes: [{ name: Translation.tr("Thin"), dot: 5 }, { name: Translation.tr("Medium"), dot: 9 }, { name: Translation.tr("Thick"), dot: 14 }]
    signal shapePicked(var shape)
    signal timerPicked(int seconds)
    signal dismiss()
    signal toolPicked(string tool)
    signal penPicked(color colour)
    signal sizePicked(int size)
    signal undo()
    signal redo()
    signal leaveMarkup()

    property bool timerOpen: false
    onPhaseChanged: timerOpen = false
    spacing: 12

    readonly property var shapes: [
        { shape: RegionSelection.SelectionMode.RectCorners, icon: "crop_free", name: Translation.tr("Area"), tip: Translation.tr("Drag an area, or click a window (Tab)") },
        { shape: RegionSelection.SelectionMode.Window, icon: "web_asset", name: Translation.tr("Window"), tip: Translation.tr("Click a window (Tab)") },
        { shape: RegionSelection.SelectionMode.Screen, icon: "desktop_windows", name: Translation.tr("Screen"), tip: Translation.tr("The whole screen (Enter)") },
    ]
    readonly property var tools: [
        { tool: "select", icon: "arrow_selector_tool", tip: Translation.tr("Select, to move, recolour, resize or delete a drawing (V)") },
        { tool: "pen", icon: "stylus", tip: Translation.tr("Pen (P)") },
        { tool: "arrow", icon: "north_east", tip: Translation.tr("Arrow (A)") },
        { tool: "box", icon: "crop_square", tip: Translation.tr("Box (B)") },
        { tool: "text", icon: "title", tip: Translation.tr("Text (T)") },
        { tool: "highlight", icon: "ink_highlighter", tip: Translation.tr("Highlighter (H)") },
        { tool: "pixelate", icon: "blur_on", tip: Translation.tr("Pixelate, to hide something (X)") },
    ]

    // Picking
    Group {
        visible: root.phase !== "markup"
        Repeater {
            model: root.shapes
            Piece {
                required property var modelData
                required property int index
                first: index === 0
                last: index === root.shapes.length - 1
                icon: modelData.icon
                label: root.shape === modelData.shape ? modelData.name : ""
                tip: modelData.tip
                chosen: root.shape === modelData.shape
                onClicked: root.shapePicked(modelData.shape)
            }
        }
    }
    Group {
        visible: root.phase !== "markup"
        Piece {
            id: timerPiece
            visible: !root.quick
            last: false
            icon: "timer"
            tip: Translation.tr("Wait, then freeze the screen: for a menu that closes when you click")
            chosen: root.timerOpen
            onClicked: root.timerOpen = !root.timerOpen
        }
        Piece { first: root.quick; icon: "close"; tip: Translation.tr("Close (Esc)"); onClicked: root.dismiss() }
    }

    // Drawing
    Group {
        visible: root.phase === "markup"
        Repeater {
            model: root.tools
            Piece {
                required property var modelData
                required property int index
                first: index === 0
                last: index === root.tools.length - 1
                icon: modelData.icon
                tip: modelData.tip
                chosen: root.tool === modelData.tool
                onClicked: root.toolPicked(modelData.tool)
            }
        }
    }
    Group {
        visible: root.phase === "markup" && root.tool !== "pixelate"
        Repeater {
            model: root.inks
            Piece {
                required property string modelData
                required property int index
                first: index === 0
                last: index === root.inks.length - 1
                width: 40
                dot: modelData
                chosen: Qt.colorEqual(root.pen, modelData)
                onClicked: root.penPicked(modelData)
            }
        }
    }
    Group {
        visible: root.phase === "markup" && root.tool !== "pixelate"
        Repeater {
            model: root.sizes
            Piece {
                id: sizePiece
                required property var modelData
                required property int index
                first: index === 0
                last: index === root.sizes.length - 1
                width: 40
                tip: Translation.tr("%1 lines and text").arg(modelData.name)
                chosen: root.size === index
                onClicked: root.sizePicked(index)
                Rectangle {
                    anchors.centerIn: parent
                    width: sizePiece.modelData.dot + 2
                    height: width
                    radius: width / 2
                    color: sizePiece.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colInk
                }
            }
        }
    }
    Group {
        visible: root.phase === "markup"
        Piece { last: false; icon: "undo"; tip: Translation.tr("Undo (Ctrl+Z)"); enabledLook: root.canUndo; onClicked: root.undo() }
        Piece { first: false; last: false; icon: "redo"; tip: Translation.tr("Redo (Ctrl+Shift+Z)"); enabledLook: root.canRedo; onClicked: root.redo() }
        Piece {
            first: false
            icon: root.editing ? "close" : "arrow_back"
            tip: root.editing ? Translation.tr("Close, without saving (Esc)") : Translation.tr("Back to the box, without the drawing (Esc)")
            onClicked: root.editing ? root.dismiss() : root.leaveMarkup()
        }
    }

    Panel { // The timer's choices, above its button
        parent: root
        visible: root.timerOpen
        // Worked out as it opens: mapToItem alone isn't followed
        x: root.timerOpen ? timerPiece.mapToItem(root, 0, 0).x + timerPiece.width / 2 - width / 2 : 0
        y: -height - 10
        Piece { last: false; icon: "timer_3"; label: Translation.tr("3 s"); onClicked: root.timerPicked(3) }
        Piece { first: false; icon: "timer_10"; label: Translation.tr("10 s"); onClicked: root.timerPicked(10) }
    }

    component Group: Row {
        spacing: 3
    }
}
