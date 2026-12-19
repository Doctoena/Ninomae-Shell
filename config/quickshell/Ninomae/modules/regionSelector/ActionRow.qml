pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import QtQuick

/**
 * What to do with the box, in a capsule under it. Adjusting: Copy first, solid and named (Enter), then Save, Save as,
 * Markup, Text and Search as icons. Drawing: Copy, Save and Save as, the drawing with it. Keys in the tooltips.
 */
Panel {
    id: root
    property bool drawing: false
    property string saveTip: Translation.tr("Save it to your screenshots folder (Ctrl+S)")
    signal picked(string what) // copy, save, saveas, markup, text, search

    readonly property var entries: [
        { id: "copy", icon: "content_copy", tip: Translation.tr("Copy it, and keep it as your settings say (Enter, Ctrl+C)") },
        { id: "save", icon: "save", tip: root.saveTip },
        { id: "saveas", icon: "save_as", tip: Translation.tr("Save it where you choose (Ctrl+Shift+S)") },
        ...(drawing ? [] : [
            { id: "markup", icon: "draw", tip: Translation.tr("Draw on it before it's copied (E)") },
            { id: "text", icon: "text_fields", tip: Translation.tr("Copy the text in it (T)") },
            { id: "search", icon: "image_search", tip: Translation.tr("Search the web for it (F). Uploads it to a public file host first") },
        ]),
    ]

    Repeater {
        model: root.entries
        Piece {
            required property var modelData
            required property int index
            first: index === 0
            last: index === root.entries.length - 1
            icon: modelData.icon
            label: index === 0 ? Translation.tr("Copy") : ""
            tip: modelData.tip
            chosen: index === 0
            onClicked: root.picked(modelData.id)
        }
    }
}
