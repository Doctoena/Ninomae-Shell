import QtQuick
import QtQuick.Layouts

/**
 * Chips on a settings row's right: as wide as they are on one line, up to `maxWidth`, then on more lines. It adds up its
 * `children`, so it follows chips that come later (a page is built a few items at a time, and a Repeater counts chips
 * it hasn't made yet).
 *   SettingRow { id: row; ChipFlow { maxWidth: row.width * 0.6; Repeater { … } } }
 */
Flow {
    id: root
    property real maxWidth: Infinity
    readonly property real oneLine: {
        let w = -spacing;
        for (const c of children) if (c.visible && c.implicitWidth > 0) w += c.implicitWidth + spacing;
        return Math.max(0, Math.ceil(w));
    }
    spacing: 8
    Layout.preferredWidth: Math.min(oneLine, maxWidth)
}
