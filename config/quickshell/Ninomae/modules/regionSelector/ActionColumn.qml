pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * What to do with the box, in a column of capsules at its side: Copy first and lit (Enter), then Save, Markup,
 * Text, Search and Record. Picked to record (the rail's Record), Start recording comes first and lit instead, with
 * the mic to take or not under it (its own switch, not lit)
 */
Item {
    id: root
    property bool recording: false // Record is what's being made
    property bool withMic: false
    signal picked(string what) // copy, save, saveas, markup, text, search, record
    signal micToggled()
    implicitWidth: card.width
    implicitHeight: card.height

    readonly property var entries: {
        const shot = [
            { id: "copy", icon: "content_copy", name: Translation.tr("Copy"), tip: Translation.tr("Copy it, and keep it as your settings say (Enter, Ctrl+C)") },
            { id: "save", icon: "save", name: Translation.tr("Save"), tip: Translation.tr("Save it to your screenshots folder (Ctrl+S)") },
            { id: "saveas", icon: "save_as", name: Translation.tr("Save as…"), tip: Translation.tr("Save it where you choose (Ctrl+Shift+S)") },
            { id: "markup", icon: "edit", name: Translation.tr("Markup"), tip: Translation.tr("Draw on it before it's copied (E)") },
            { id: "text", icon: "document_scanner", name: Translation.tr("Text"), tip: Translation.tr("Copy the text in it (T)") },
            { id: "search", icon: "image_search", name: Translation.tr("Search"), tip: Translation.tr("Search the web for it (F). Uploads it to a public file host first") },
            { id: "record", icon: "radio_button_checked", name: Translation.tr("Record"), tip: Translation.tr("Record a video of it (R)") },
        ];
        if (!recording) return shot;
        return [{ id: "record", icon: "radio_button_checked", name: Translation.tr("Start recording"), tip: Translation.tr("Record a video of it (Enter)") },
            { id: "mic", icon: withMic ? "mic" : "mic_off", name: withMic ? Translation.tr("With the mic") : Translation.tr("Without the mic"),
                tip: Translation.tr("Record your microphone with the sound (M)") }]
            .concat(shot.filter(e => e.id !== "record"));
    }
    readonly property real buttonWidth: 176

    Rectangle {
        id: card
        width: column.implicitWidth + 16
        height: column.implicitHeight + 16
        radius: 26
        color: Appearance.colors.colGlassUnblurred
        border { width: 1; color: Appearance.colors.colGlassFieldRim }
        EdgeLight {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 26; rightMargin: 26; topMargin: 1 }
            strength: 0.3
        }
        Column {
            id: column
            x: 8
            y: 8
            spacing: 4
            Repeater {
                model: root.entries
                RailButton {
                    required property var modelData
                    required property int index
                    minWidth: root.buttonWidth
                    icon: modelData.icon
                    label: modelData.name
                    tip: modelData.tip
                    active: index === 0
                    danger: modelData.id === "record" && root.recording
                    onClicked: modelData.id === "mic" ? root.micToggled() : root.picked(modelData.id)
                }
            }
        }
    }
}
