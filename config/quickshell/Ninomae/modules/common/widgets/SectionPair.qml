import QtQuick
import QtQuick.Layouts

/**
 * Two small ContentSections side by side (O2), as wide and as tall as each other; one alone (the other hidden) takes
 * the full width.
 */
RowLayout {
    Layout.fillWidth: true
    spacing: 14
    uniformCellSizes: true
}
