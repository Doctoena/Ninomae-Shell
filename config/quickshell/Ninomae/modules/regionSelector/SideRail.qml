pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

/**
 * The selector's rail, out of the left edge like an image editor's tools. Picking: what to make (Screenshot,
 * Record, Colour), how to pick (Area, Window, Screen, Circle; none for a colour), a timer (3 or 10 s, its choices beside
 * it) and Close, in round wells, the ones in use lit; for a colour, the last ones picked, to copy again. Drawing on it
 * (markup): the tools (select, pen, arrow, box, text, highlighter, pixelate), the colours and a size (Thin, Medium,
 * Thick beside it), then undo, redo and back (Close when it's a saved picture being edited).
 * Every key is in the tooltips.
 */
Item {
    id: root
    property string phase: "pick" // pick, adjust or markup
    property var kind: RegionSelection.Kind.Shot
    property var shape: RegionSelection.SelectionMode.RectCorners
    property bool quick: false // Opened to do one thing (Search, Text…): no choice of what to make
    property string tool: "pen"
    property color pen: inks[0]
    property bool canUndo: false
    property bool canRedo: false
    property int size: 1 // 0 thin, 1 medium, 2 thick
    property var recentColours: [] // The last colours picked, newest first
    property bool editing: false // Marking up a saved picture: no box to go back to
    readonly property var inks: ["#ff6b9a", "#ffd166", "#7bd88f", "#6cb6ff", "#ffffff"]
    readonly property var sizes: [{ name: Translation.tr("Thin"), dot: 5 }, { name: Translation.tr("Medium"), dot: 9 }, { name: Translation.tr("Thick"), dot: 14 }]
    signal kindPicked(var kind)
    signal shapePicked(var shape)
    signal timerPicked(int seconds)
    signal dismiss()
    signal toolPicked(string tool)
    signal penPicked(color colour)
    signal sizePicked(int size)
    signal recentPicked(string hex)
    signal undo()
    signal redo()
    signal leaveMarkup()

    implicitWidth: drawer.implicitWidth
    implicitHeight: drawer.implicitHeight
    property bool timerOpen: false
    property bool sizesOpen: false
    onPhaseChanged: { timerOpen = false; sizesOpen = false; }
    onToolChanged: sizesOpen = false

    readonly property var kinds: [
        { kind: RegionSelection.Kind.Shot, icon: "screenshot_region", tip: Translation.tr("Screenshot (S)") },
        { kind: RegionSelection.Kind.Record, icon: "radio_button_checked", tip: Translation.tr("Record a video of it (R)") },
        { kind: RegionSelection.Kind.Colour, icon: "colorize", tip: Translation.tr("Pick a colour off the screen (C)") },
    ]
    readonly property var shapes: [
        { shape: RegionSelection.SelectionMode.RectCorners, icon: "crop_free", tip: Translation.tr("Drag an area, or click a window (Tab)") },
        { shape: RegionSelection.SelectionMode.Window, icon: "select_window", tip: Translation.tr("Click a window (Tab)") },
        { shape: RegionSelection.SelectionMode.Screen, icon: "fullscreen", tip: Translation.tr("The whole screen (Enter)") },
        { shape: RegionSelection.SelectionMode.Circle, icon: "gesture", tip: Translation.tr("Circle round it (Tab)") },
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

    RailDrawer {
        id: drawer
        Column {
            spacing: 10
            Well { // What to make
                visible: root.phase !== "markup" && !root.quick
                Repeater {
                    model: root.kinds
                    RailButton {
                        required property var modelData
                        icon: modelData.icon
                        tip: modelData.tip
                        colour: modelData.kind === RegionSelection.Kind.Record ? Appearance.colors.colError
                            : modelData.kind === RegionSelection.Kind.Colour ? Appearance.colors.colTertiary : Appearance.colors.colPrimary
                        active: root.kind === modelData.kind
                        onClicked: root.kindPicked(modelData.kind)
                    }
                }
            }
            Well { // How to pick it
                visible: root.phase !== "markup" && root.kind !== RegionSelection.Kind.Colour
                Repeater {
                    model: root.shapes.filter(s => root.kind !== RegionSelection.Kind.Record || s.shape !== RegionSelection.SelectionMode.Circle)
                    RailButton {
                        required property var modelData
                        icon: modelData.icon
                        tip: modelData.tip
                        active: root.shape === modelData.shape
                        onClicked: root.shapePicked(modelData.shape)
                    }
                }
            }
            Well { // The last colours picked: one copies it again
                visible: root.phase !== "markup" && root.kind === RegionSelection.Kind.Colour && root.recentColours.length > 0
                Repeater {
                    model: root.recentColours
                    RoundChoice {
                        required property string modelData
                        width: 44
                        dot: modelData
                        dotSize: 24
                        tip: Translation.tr("Copy %1 again").arg(modelData)
                        onClicked: root.recentPicked(modelData)
                    }
                }
            }
            Well {
                visible: root.phase !== "markup"
                RailButton {
                    id: timerButton
                    visible: !root.quick && root.kind !== RegionSelection.Kind.Colour
                    icon: "timer"
                    tip: Translation.tr("Wait, then freeze the screen: for a menu that closes when you click")
                    active: root.timerOpen
                    onClicked: root.timerOpen = !root.timerOpen
                }
                RailButton { icon: "close"; tip: Translation.tr("Close (Esc)"); onClicked: root.dismiss() }
            }

            // Markup
            Well {
                visible: root.phase === "markup"
                Repeater {
                    model: root.tools
                    RailButton {
                        required property var modelData
                        icon: modelData.icon
                        tip: modelData.tip
                        colour: root.pen
                        active: root.tool === modelData.tool
                        onClicked: root.toolPicked(modelData.tool)
                    }
                }
            }
            Well { // Colours and size
                visible: root.phase === "markup" && root.tool !== "pixelate"
                Repeater {
                    model: root.inks
                    RoundChoice {
                        required property string modelData
                        width: 44
                        dot: modelData
                        dotSize: 24
                        on: Qt.colorEqual(root.pen, modelData)
                        onClicked: root.penPicked(modelData)
                    }
                }
                RailButton {
                    id: sizeButton
                    icon: "line_weight"
                    tip: Translation.tr("Line and text size")
                    colour: root.pen
                    active: root.sizesOpen
                    onClicked: root.sizesOpen = !root.sizesOpen
                }
            }
            Well {
                visible: root.phase === "markup"
                RailButton { icon: "undo"; tip: Translation.tr("Undo (Ctrl+Z)"); opacity: root.canUndo ? 1 : 0.4; onClicked: root.undo() }
                RailButton { icon: "redo"; tip: Translation.tr("Redo (Ctrl+Shift+Z)"); opacity: root.canRedo ? 1 : 0.4; onClicked: root.redo() }
                RailButton {
                    icon: root.editing ? "close" : "arrow_back"
                    tip: root.editing ? Translation.tr("Close, without saving (Esc)") : Translation.tr("Back to the box, without the drawing (Esc)")
                    onClicked: root.editing ? root.dismiss() : root.leaveMarkup()
                }
            }
        }
    }

    GlassPill { // The sizes, beside their button
        visible: root.sizesOpen
        x: drawer.width + 10
        y: root.sizesOpen ? sizeButton.mapToItem(root, 0, 0).y - 4 : 0 // Worked out as it opens: mapToItem alone isn't followed
        Repeater {
            model: root.sizes
            Rectangle {
                id: sizeChoice
                required property var modelData
                required property int index
                readonly property bool on: index === root.size
                width: sizeLabel.implicitWidth + 50
                height: 44
                radius: 22
                color: on ? ColorUtils.transparentize(root.pen, 0.75) : sizeMouse.containsMouse ? Appearance.colors.colWellRowHover : "transparent"
                border { width: on ? 1 : 0; color: root.pen }
                Rectangle {
                    x: 25 - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: sizeChoice.modelData.dot + 2
                    height: width
                    radius: width / 2
                    color: Appearance.colors.colInk
                }
                StyledText {
                    id: sizeLabel
                    x: 38
                    anchors.verticalCenter: parent.verticalCenter
                    text: sizeChoice.modelData.name
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    font.weight: sizeChoice.on ? Font.DemiBold : Font.Medium
                    color: Appearance.colors.colInk
                }
                MouseArea {
                    id: sizeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.sizePicked(sizeChoice.index); root.sizesOpen = false; }
                }
            }
        }
    }
    GlassPill { // The timer's choices, beside its button
        visible: root.timerOpen
        x: drawer.width + 10
        y: root.timerOpen ? timerButton.mapToItem(root, 0, 0).y - 4 : 0 // Worked out as it opens: mapToItem alone isn't followed
        padding: 4
        RailButton { icon: "timer_3"; label: Translation.tr("3 s"); onClicked: root.timerPicked(3) }
        RailButton { icon: "timer_10"; label: Translation.tr("10 s"); onClicked: root.timerPicked(10) }
    }

    component Well: Item { // A column of buttons in a round well, 4 px round them
        default property alias buttons: column.data
        readonly property real pad: 4
        implicitWidth: 44 + pad * 2
        implicitHeight: column.implicitHeight + pad * 2
        width: implicitWidth
        height: implicitHeight
        GlassWell { anchors.fill: parent; radius: width / 2 }
        Column {
            id: column
            x: parent.pad
            y: parent.pad
            spacing: 2
        }
    }
}
