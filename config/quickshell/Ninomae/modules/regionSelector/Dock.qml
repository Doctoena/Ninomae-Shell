pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import QtQuick

/**
 * The selector's dock, a capsule of plain icons at the foot of the screen. Picking: how to pick (Area, Window, Screen,
 * the chosen one named), a timer (3 or 10 s, beside it) and Close. Drawing (markup): Back (Close when it's a saved
 * picture being edited), the tools, the inks, the size (three to choose from, beside it), undo and redo. Every key is
 * in the tooltips.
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
    readonly property var sizes: [{ name: Translation.tr("Thin"), line: 2.5 }, { name: Translation.tr("Medium"), line: 4 }, { name: Translation.tr("Thick"), line: 7 }]
    signal shapePicked(var shape)
    signal timerPicked(int seconds)
    signal dismiss()
    signal toolPicked(string tool)
    signal penPicked(color colour)
    signal sizePicked(int size)
    signal undo()
    signal redo()
    signal leaveMarkup()

    property string flyout: "" // What's open beside it: timer, sizes or nothing
    property bool atTop: false // At the top of the screen: they open under it
    readonly property bool inked: phase === "markup" && tool !== "pixelate" // The tool has a colour and a size
    onPhaseChanged: flyout = ""
    onInkedChanged: flyout = ""
    padding: 6
    spacing: 0
    blocking: true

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
    Repeater {
        model: root.phase !== "markup" ? root.shapes : []
        Piece {
            required property var modelData
            icon: modelData.icon
            label: chosen ? modelData.name : ""
            tip: modelData.tip
            chosen: root.shape === modelData.shape
            onClicked: root.shapePicked(modelData.shape)
        }
    }
    BarDivider { visible: root.phase !== "markup" }
    Piece {
        id: timerPiece
        visible: root.phase !== "markup" && !root.quick
        icon: "timer"
        tip: Translation.tr("Wait, then freeze the screen: for a menu that closes when you click")
        open: root.flyout === "timer"
        onClicked: root.flyout = open ? "" : "timer"
    }
    Piece { visible: root.phase !== "markup"; icon: "close"; tip: Translation.tr("Close (Esc)"); onClicked: root.dismiss() }

    // Drawing
    Piece {
        visible: root.phase === "markup"
        icon: root.editing ? "close" : "arrow_back"
        tip: root.editing ? Translation.tr("Close, without saving (Esc)") : Translation.tr("Back to the box, keeping the drawing (Esc)")
        onClicked: root.editing ? root.dismiss() : root.leaveMarkup()
    }
    BarDivider { visible: root.phase === "markup" }
    Repeater {
        model: root.phase === "markup" ? root.tools : []
        Piece {
            required property var modelData
            icon: modelData.icon
            tip: modelData.tip
            chosen: root.tool === modelData.tool
            onClicked: root.toolPicked(modelData.tool)
        }
    }
    BarDivider { visible: root.inked }
    Repeater {
        model: root.inked ? root.inks : []
        RoundChoice {
            required property string modelData
            anchors.verticalCenter: parent?.verticalCenter
            width: 34
            dot: modelData
            on: Qt.colorEqual(root.pen, modelData)
            onClicked: root.penPicked(modelData)
        }
    }
    Item { visible: root.inked; width: 8; height: 1 }
    Piece {
        id: sizePiece
        visible: root.inked
        tip: Translation.tr("How thick lines and text are")
        open: root.flyout === "sizes"
        onClicked: root.flyout = open ? "" : "sizes"
        SizeLine { height: root.sizes[root.size].line }
    }
    BarDivider { visible: root.phase === "markup" }
    Piece { visible: root.phase === "markup"; icon: "undo"; tip: Translation.tr("Undo (Ctrl+Z)"); enabledLook: root.canUndo; onClicked: root.undo() }
    Piece { visible: root.phase === "markup"; icon: "redo"; tip: Translation.tr("Redo (Ctrl+Shift+Z)"); enabledLook: root.canRedo; onClicked: root.redo() }

    DockFlyout {
        dock: root
        name: "timer"
        from: timerPiece
        Piece { icon: "timer_3"; label: Translation.tr("3 s"); onClicked: root.timerPicked(3) }
        Piece { icon: "timer_10"; label: Translation.tr("10 s"); onClicked: root.timerPicked(10) }
    }
    DockFlyout {
        dock: root
        name: "sizes"
        from: sizePiece
        Repeater {
            model: root.sizes
            RoundChoice {
                required property var modelData
                required property int index
                ring: root.pen
                tip: Translation.tr("%1 lines and text").arg(modelData.name)
                on: root.size === index
                onClicked: { root.flyout = ""; root.sizePicked(index); }
                SizeLine { height: parent.modelData.line }
            }
        }
    }
}
