import QtQuick
import qs.modules.common

/**
 * Where a settings row sits among the rows next to it, for its corners: rows one after another make a group,
 * rounded at its top and bottom and only slightly between (the first row's top, the last row's bottom).
 * A row is anything with `settingsRow: true` (the Config* rows, SettingRow, SettingsCard). Hidden items and
 * Repeaters don't count, so a group stays rounded when an option hides the rows under it.
 * A column inside a group (an opened row's settings) says `joinedAbove` / `joinedBelow: true` where rows meet it,
 * and `settingsRow: true` for the rows beside it.
 * In a GridLayout of rows two or more across, each corner of the block has its own: use topLeft … bottomRight.
 *   GroupCorners { id: corners; item: root }  … topLeftRadius: corners.top
 */
QtObject {
    id: root
    required property Item item
    property real outer: Appearance.rounding.normal
    property real inner: Appearance.rounding.joined
    // Not by size: the layout sets sizes, and reading them here loops. A Repeater is an invisible helper
    function counts(x) { return x.visible && !String(x).startsWith("QQuickRepeater"); }
    // Rows added or taken away next to it (a Repeater's model changing) don't re-run the bindings below by
    // themselves: count them, so they do. A Repeater adds its rows at the end, then moves them up to where it
    // sits without a signal, so count again once that's done (a moment later)
    property int siblingsRevision: 0
    function recount() { root.siblingsRevision++; }
    property Connections watcher: Connections {
        target: root.item?.parent ?? null
        function onChildrenChanged() { Qt.callLater(root.recount); }
    }
    // The visible neighbour before / after, or none: is it a row?
    function rowBeside(step) {
        void root.siblingsRevision;
        const p = root.item?.parent;
        if (!p) return false;
        const siblings = p.children;
        let i = -1;
        for (let k = 0; k < siblings.length; k++) if (siblings[k] === root.item) { i = k; break; }
        for (let k = i + step; k >= 0 && k < siblings.length; k += step) {
            const x = siblings[k];
            if (!root.counts(x)) continue;
            return x.settingsRow === true;
        }
        return (step < 0 ? p.joinedAbove : p.joinedBelow) === true;
    }
    readonly property real top: rowBeside(-1) ? inner : outer
    readonly property real bottom: rowBeside(1) ? inner : outer
    // Rows side by side: where it is among them, null in a plain column
    readonly property var cell: {
        void root.siblingsRevision;
        const p = root.item?.parent, across = p?.columns ?? 1;
        if (!(across > 1)) return null;
        const rows = Array.from(p.children).filter(x => root.counts(x) && x.settingsRow === true), i = rows.indexOf(root.item);
        return i < 0 ? null : { left: i % across === 0, right: i % across === across - 1 || i === rows.length - 1,
            head: i < across && p.joinedAbove !== true, foot: i + across >= rows.length && p.joinedBelow !== true };
    }
    readonly property real topLeft: !cell ? top : cell.head && cell.left ? outer : inner
    readonly property real topRight: !cell ? top : cell.head && cell.right ? outer : inner
    readonly property real bottomLeft: !cell ? bottom : cell.foot && cell.left ? outer : inner
    readonly property real bottomRight: !cell ? bottom : cell.foot && cell.right ? outer : inner
}
