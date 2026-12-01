pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services
import qs.modules.common

/**
 * The tiling layouts, for the pickers and previews (Settings → Appearance, the welcome window): what each is
 * called, what it does, and its windows as it tiles them.
 */
Singleton {
    id: root
    readonly property string chosen: Config.options.windows.layoutPreset
    // Auto's pick on this screen, as services/WindowLayout.qml makes it: Centred from 21:9 up
    readonly property bool ultrawide: (Hyprland.focusedMonitor?.width ?? 0) / Math.max(1, Hyprland.focusedMonitor?.height ?? 1) >= 2.1
    readonly property var choices: [
        { displayName: Translation.tr("Auto"), value: "auto",
            about: Translation.tr("Centred on an ultrawide monitor, Normal on anything narrower") },
        { displayName: Translation.tr("Centred"), value: "centred",
            about: Translation.tr("The main window in the middle at half the width, others at the sides") },
        { displayName: Translation.tr("Side by side"), value: "sideBySide",
            about: Translation.tr("Two windows split the screen in half, more stack on the right") },
        { displayName: Translation.tr("Columns"), value: "columns",
            about: Translation.tr("Scrolling columns, each a third of the screen wide") },
        { displayName: Translation.tr("Normal"), value: "normal",
            about: Translation.tr("Regular tiling, for normal-width monitors") }
    ]
    // Each layout's windows: [x, y, width, height] as parts of the space under the bar, and whether it's the
    // focused one. Columns' fourth one runs off the edge, as it scrolls
    readonly property var windows: ({
        normal: [[0, 0, 0.5, 1, true], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.25, 0.5], [0.75, 0.5, 0.25, 0.5]],
        centred: [[0.25, 0, 0.5, 1, true], [0, 0, 0.25, 1], [0.75, 0, 0.25, 1]],
        sideBySide: [[0, 0, 0.5, 1, true], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]],
        columns: [[0, 0, 0.333, 1], [0.333, 0, 0.333, 1, true], [0.667, 0, 0.333, 1], [1, 0, 0.333, 1]]
    })
    function drawn(value) { return value === "auto" ? (root.ultrawide ? "centred" : "normal") : value; }
    function about(value) { return root.choices.find(c => c.value === value)?.about ?? ""; }
}
