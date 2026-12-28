import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// Setting up what stays on the game (Pin), over it with the overlay's panels out of the way: the pin itself where it'll
// be, to drag, outlines of the places it can go to, to click, and in the middle its look, what's on it, how big and how
// see-through it is. Kept for that game (overlay.setPin), and the next game's starts the same. Cancel puts back what was there
Item {
    id: root
    required property var overlay // GameOverlay
    readonly property var options: overlay.pin ?? overlay.newPin
    readonly property string look: options.look ?? "line"
    readonly property var places: overlay.placesFor(look)
    readonly property string place: overlay.placeFor(options)
    property bool pinnedBefore: false // Else there's nothing to unpin: that's Cancel
    signal done()
    signal cancelled()
    function toggle(item) {
        const items = options.items ?? [];
        overlay.setPin({ items: items.includes(item) ? items.filter(k => k !== item) : [...items, item] });
    }
    function spot(place, w, h) { // Its corner, for that size, as it'll be on the game
        const m = overlay.pinMargins(look);
        return Qt.point(place.endsWith("l") ? m.x : place.endsWith("r") ? width - w - m.x : (width - w) / 2,
                        place.startsWith("t") ? m.y : place.startsWith("b") ? height - h - m.y : (height - h) / 2);
    }

    Repeater { // Where it can go
        model: root.places
        Rectangle {
            id: outline
            required property string modelData
            readonly property point at: root.spot(modelData, width, height)
            x: at.x
            y: at.y
            width: Math.min(root.width / 3 - 24, Math.max(120, pin.implicitWidth)) // Three fit beside each other
            height: Math.min(root.height / 3 - 24, Math.max(48, pin.implicitHeight))
            visible: modelData !== root.place || drag.active
            radius: 20
            color: Appearance.ink(outlineMouse.containsMouse ? 0.14 : 0.04)
            border { width: 1.5; color: Appearance.ink(outlineMouse.containsMouse ? 0.6 : 0.3) }
            MouseArea {
                id: outlineMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.overlay.setPin({ place: outline.modelData })
            }
        }
    }
    Item { // The pin
        id: held
        readonly property point at: root.spot(root.place, width, height)
        x: at.x + drag.activeTranslation.x
        y: at.y + drag.activeTranslation.y
        width: pin.implicitWidth
        height: pin.implicitHeight
        Pin {
            id: pin
            overlay: root.overlay
            options: root.options
            place: root.place
        }
        HoverHandler { cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor }
        DragHandler {
            id: drag
            target: null
            property point last
            onActiveTranslationChanged: if (active) last = Qt.point(held.x + held.width / 2, held.y + held.height / 2)
            onActiveChanged: {
                if (active) return;
                const far = p => { // From where it was let go
                    const s = root.spot(p, held.width, held.height);
                    return Math.hypot(s.x + held.width / 2 - last.x, s.y + held.height / 2 - last.y);
                };
                root.overlay.setPin({ place: root.places.slice().sort((a, b) => far(a) - far(b))[0] });
            }
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 560
        height: stack.implicitHeight + 32
        radius: 28
        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.05)
        border { width: 1; color: Appearance.ink(0.1) }
        MouseArea { anchors.fill: parent }
        ColumnLayout {
            id: stack
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 12
            PanelHead {
                Layout.fillWidth: true
                icon: "keep"
                title: Translation.tr("Pinned on %1").arg(GameClips.game)
                closeTip: Translation.tr("Done")
                onPutAway: root.done()
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 3
                Repeater {
                    model: [{ look: "line", name: Translation.tr("Line"), icon: "horizontal_rule", tip: Translation.tr("A row on the top or bottom edge") },
                        { look: "card", name: Translation.tr("Card"), icon: "featured_play_list", tip: Translation.tr("The frame rate big, with its last minutes") },
                        { look: "side", name: Translation.tr("Side"), icon: "splitscreen_right", tip: Translation.tr("A slim column on the left or right") },
                        { look: "quiet", name: Translation.tr("Quiet"), icon: "visibility_off", tip: Translation.tr("Only the frame rate. The rest shows in red once something's wrong") }]
                    OverlayButton {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        stacked: true
                        firstRow: true
                        lastRow: true
                        firstCol: index === 0
                        lastCol: index === 3
                        solid: root.look === modelData.look
                        symbol: modelData.icon
                        label: modelData.name
                        tip: modelData.tip
                        onClicked: root.overlay.setPin({ look: modelData.look })
                    }
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [["fps", Translation.tr("FPS")], ["cpu", Translation.tr("CPU")], ["gpu", Translation.tr("GPU")], ["memory", Translation.tr("Memory")],
                        ["controller", Translation.tr("Controller")], ["battery", Translation.tr("Battery")], ["clock", Translation.tr("Clock")],
                        ["played", Translation.tr("Time played")], ["music", Translation.tr("Music")], ["recording", Translation.tr("Recording")]]
                    OverlayButton {
                        required property var modelData
                        firstRow: true
                        lastRow: true
                        firstCol: true
                        lastCol: true
                        lit: (root.options.items ?? []).includes(modelData[0])
                        symbol: lit ? "check" : ""
                        label: modelData[1]
                        tip: pin.has(modelData[0]) ? "" : ({ fps: Translation.tr("Shows when the game runs with MangoHud"),
                            controller: Translation.tr("Shows when one that tells its battery is on"), music: Translation.tr("Shows while something plays"),
                            recording: Translation.tr("Shows while you record the screen"), battery: Translation.tr("This computer has none") })[modelData[0]] ?? ""
                        onClicked: root.toggle(modelData[0])
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                PinSlider {
                    firstRow: true
                    lastRow: !seeThrough.visible
                    symbol: "photo_size_select_small"
                    label: Translation.tr("Size")
                    from: 0.5
                    to: 1
                    level: root.options.size ?? 1
                    onMoved: value => root.overlay.setPin({ size: value })
                }
                PinSlider {
                    id: seeThrough
                    visible: root.look !== "quiet" // Nothing behind that one
                    lastRow: true
                    symbol: "opacity"
                    label: Translation.tr("See-through")
                    to: 0.9
                    level: root.options.seeThrough ?? 0.3
                    onMoved: value => root.overlay.setPin({ seeThrough: value })
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 3
                OverlayButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    firstRow: true
                    lastRow: true
                    firstCol: true
                    visible: root.pinnedBefore
                    tone: Appearance.colors.colError
                    symbol: "keep_off"
                    label: Translation.tr("Unpin")
                    onClicked: {
                        root.done();
                        root.overlay.unpin();
                    }
                }
                OverlayButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    firstRow: true
                    lastRow: true
                    firstCol: !root.pinnedBefore
                    symbol: "undo"
                    label: Translation.tr("Cancel")
                    tip: root.pinnedBefore ? Translation.tr("Puts it back as it was (Esc)") : Translation.tr("Pins nothing (Esc)")
                    onClicked: root.cancelled()
                }
                OverlayButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    firstRow: true
                    lastRow: true
                    lastCol: true
                    solid: true
                    symbol: "check"
                    label: Translation.tr("Done")
                    onClicked: root.done()
                }
            }
        }
    }
}
