import QtQuick
import QtQuick.Layouts

/**
 * Tiles in columns of one width, 2 px apart, however few there are: an empty line on top holds the columns. So the tiles
 * say where they go, from line 1: `Layout.row: 1 + Math.floor(index / grid.columns)`, `Layout.column: index % grid.columns`.
 */
GridLayout {
    id: root
    Layout.fillWidth: true
    Layout.topMargin: -rowSpacing // The empty line has a gap of its own
    columnSpacing: 2
    rowSpacing: 2
    uniformCellWidths: true
    Repeater {
        model: root.columns
        Item {
            required property int index
            Layout.row: 0
            Layout.column: index
            Layout.fillWidth: true
        }
    }
}
