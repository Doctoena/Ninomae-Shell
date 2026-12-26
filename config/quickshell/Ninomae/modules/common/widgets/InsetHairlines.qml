import qs.modules.common
import Quickshell
import QtQuick

/**
 * An inset card's hairlines (the window's `insetLists`): one over each shown row in `rows` but the first, from the
 * window's `insetIndent` (where its rows' names start) to the card's edge. Put it beside `rows`, not in it; `rowsTop` is
 * where `rows` starts. A sub-group (ContentSubsection) gets none: its name has its own line.
 */
Repeater {
    id: lines
    property Item rows
    property real rowsTop: rows?.y ?? 0
    property real shift: 0 // How far in `rows` starts
    readonly property real indent: QsWindow.window?.insetIndent ?? Window.window?.insetIndent ?? 62
    model: {
        if (!rows) return [];
        rows.implicitHeight; // Again when rows come, go, show or hide
        return [...rows.children].filter(c => c.visible && c.height > 0).slice(1).filter(c => !c.subsection);
    }
    delegate: Rectangle {
        required property Item modelData
        x: lines.indent + lines.shift
        y: lines.rowsTop + modelData.y
        width: parent.width - x - (x <= 20 ? x : 16)
        height: 1
        color: Appearance.ink(0.07)
    }
}
