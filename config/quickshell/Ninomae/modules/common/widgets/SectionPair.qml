import QtQuick
import QtQuick.Layouts

/**
 * Two small ContentSections side by side, as wide and as tall as each other; one alone (the other hidden) takes
 * the full width. One under the other where a row's name and its slider wouldn't both fit.
 */
GridLayout {
    Layout.fillWidth: true
    columns: width >= 900 ? 2 : 1
    columnSpacing: 14
    rowSpacing: 14
    uniformCellWidths: true
}
