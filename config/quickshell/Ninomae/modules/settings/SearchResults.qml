import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

/**
 * What Settings' search found: a frame that grows down round the header's search and Close, which stay where they are
 * on top of it, with the results under them. A result is a plain row: its page's icon, its name and its page (a keybind:
 * its keys). The `selected` one is a capsule, opened up to say exactly where it is, with Enter at its end, under Close:
 * the arrow keys move it, and so does the mouse.
 */
Item {
    id: panel
    required property var results // SettingsSearch's, in the order Up and Down go through them
    required property var pages
    required property string query
    property int selected: 0
    property bool open: false
    property real headHeight: 38 // The search box's: the frame starts round it
    property real endWidth: 44 // Close's
    property real maxHeight: 600
    signal chosen(var result)
    signal pointedAt(int index) // The mouse moved onto one: it's the selected one now

    readonly property real pad: 8 // From the pieces to the frame
    readonly property real headGap: 5 // From the search box to the first one
    readonly property real gap: 2 // Between results
    readonly property real rowHeight: 38
    readonly property real tallHeight: 54 // The chosen one's
    readonly property real roundness: headHeight / 2 // The outer corners, the search box's own
    // From the count, not the rows: they pass their height between them as the chosen one changes
    readonly property real listHeight: results.length === 0 ? tallHeight : results.length * (rowHeight + gap) - gap + tallHeight - rowHeight
    readonly property real shownHeight: Math.min(listHeight, maxHeight - headHeight - headGap - pad * 2)
    // On the drawers' curves (as the tray menu and bar drawers)
    property real reveal: open ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: panel.open ? Appearance.animationCurves.drawerOpenDuration : Appearance.animationCurves.drawerCloseDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: panel.open ? Appearance.animationCurves.drawerOpen : Appearance.animationCurves.drawerClose
        }
    }
    visible: reveal > 0
    opacity: Math.min(1, reveal * 4)
    height: headHeight + pad * 2 + (shownHeight + headGap) * reveal
    function toTop() { list.contentY = 0; }
    // Where the mouse last was in the window. Only moving it selects: rows also come and go under one that rests, as you
    // type or scroll with the arrow keys
    property var mouse: null
    property bool byMouse: false
    onOpenChanged: mouse = null
    function mouseOver(index, at) {
        const moved = mouse && (at.x !== mouse.x || at.y !== mouse.y);
        mouse = Qt.point(at.x, at.y);
        if (!moved || index === selected) return;
        byMouse = true;
        pointedAt(index);
        byMouse = false;
    }
    onSelectedChanged: { // Up / Down past the edge: scroll it into view
        if (byMouse) return;
        const top = selected * (rowHeight + gap), bottom = top + tallHeight;
        if (top < list.contentY) list.contentY = top;
        else if (bottom > list.contentY + shownHeight) list.contentY = bottom - shownHeight;
    }

    component PageDisc: Rectangle {
        property alias icon: symbol.text
        property alias iconRotation: symbol.rotation
        height: width
        radius: width / 2
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86)
        MaterialSymbol {
            id: symbol
            anchors.centerIn: parent
            iconSize: parent.width * 0.56
            fill: 1
            color: Appearance.colors.colPrimary
        }
    }

    StyledRectangularShadow { target: frame }
    Rectangle {
        id: frame
        anchors.fill: parent
        radius: panel.roundness + panel.pad
        // Near solid: Hyprland's blur is behind the window, so the page under the panel would show through sharp
        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.04)
        border { width: 1; color: Appearance.ink(0.12) }
        MouseArea { // The page under it gets no clicks or scrolling
            anchors.fill: parent
            hoverEnabled: true
            onWheel: wheel => wheel.accepted = true
        }
    }
    Item { // Full size from the start: the frame uncovers it
        anchors { fill: parent; topMargin: panel.pad + panel.headHeight + panel.headGap; leftMargin: panel.pad; rightMargin: panel.pad; bottomMargin: panel.pad }
        clip: true
        Item { // Nothing found
            visible: panel.results.length === 0
            width: parent.width
            height: panel.tallHeight
            PageDisc {
                id: noneDisc
                anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                width: 36
                icon: "search_off"
            }
            Column {
                anchors { left: noneDisc.right; leftMargin: 11; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                StyledText {
                    width: parent.width
                    text: Translation.tr("Nothing matches \"%1\"").arg(panel.query)
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                }
                StyledText {
                    width: parent.width
                    text: Translation.tr("Try a shorter word")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                    elide: Text.ElideRight
                }
            }
        }
        StyledFlickable {
            id: list
            width: parent.width
            height: panel.shownHeight
            contentHeight: panel.listHeight
            interactive: contentHeight > height
            Column {
                width: parent.width
                spacing: panel.gap
                Repeater {
                    model: panel.results
                    delegate: Item {
                        id: result
                        required property var modelData
                        required property int index
                        readonly property bool lit: panel.selected === index
                        readonly property var page: panel.pages[modelData.page]
                        width: parent.width
                        height: button.height
                        HoverHandler { onPointChanged: if (hovered) panel.mouseOver(result.index, point.scenePosition) }
                        RippleButton {
                            id: button
                            property real grow: result.lit ? 1 : 0 // Opened up: all of it moves by this
                            Behavior on grow { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            function between(small, tall) { return small + (tall - small) * grow; }
                            padding: 0
                            horizontalPadding: 0 // The style adds 2 to it: the capsule lines up with the search and Close
                            width: parent.width
                            height: between(panel.rowHeight, panel.tallHeight)
                            colBackground: "transparent"
                            colBackgroundHover: "transparent"
                            colRipple: "transparent"
                            onClicked: panel.chosen(result.modelData)
                            contentItem: Item {
                                Rectangle { // Only the chosen one has a shape
                                    anchors.fill: parent
                                    radius: height / 2
                                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, !result.lit ? 1 : button.hovered ? 0.76 : 0.8)
                                    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                                    PageDisc {
                                        id: disc
                                        anchors { left: parent.left; leftMargin: button.between(6, 9); verticalCenter: parent.verticalCenter }
                                        width: button.between(26, 36)
                                        icon: result.page.icon
                                        iconRotation: result.page.iconRotation || 0
                                    }
                                    Item {
                                        anchors { left: disc.right; leftMargin: button.between(10, 11); right: tail.left; rightMargin: 10; top: parent.top; bottom: parent.bottom }
                                        StyledText { // What you typed in the accent
                                            id: label
                                            y: (parent.height - height - where.height * button.grow) / 2
                                            width: parent.width
                                            textFormat: Text.StyledText
                                            text: panel.marked(result.modelData.label)
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            color: Appearance.colors.colOnLayer1
                                            elide: Text.ElideRight
                                        }
                                        StyledText {
                                            id: where
                                            y: label.y + label.height
                                            width: parent.width
                                            opacity: button.grow
                                            visible: opacity > 0
                                            text: result.modelData.where
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colSubtextGlass
                                            elide: Text.ElideRight
                                        }
                                    }
                                    Row { // Its page, or a keybind's keys
                                        id: tail
                                        anchors { right: parent.right; rightMargin: button.between(result.modelData.keybind ? 8 : 14, panel.endWidth); verticalCenter: parent.verticalCenter }
                                        spacing: 3
                                        StyledText { // The same name twice on a page: its section tells them apart
                                            visible: !result.modelData.keybind && !result.lit && panel.width > 320
                                            text: result.modelData.twice && result.modelData.section !== "" ? result.modelData.section : result.page.name
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            color: Appearance.colors.colSubtextGlass
                                        }
                                        Repeater {
                                            model: result.modelData.keys ?? []
                                            delegate: KeyChip {
                                                required property string modelData
                                                implicitHeight: 22
                                                key: HyprlandKeybinds.chipText(modelData)
                                                symbol: HyprlandKeybinds.chipIcon(modelData)
                                            }
                                        }
                                    }
                                    MaterialSymbol { // Enter opens the chosen one
                                        anchors { right: parent.right; rightMargin: (panel.endWidth - width) / 2; verticalCenter: parent.verticalCenter }
                                        visible: opacity > 0
                                        opacity: button.grow
                                        text: "keyboard_return"
                                        iconSize: 17
                                        color: Appearance.colors.colPrimary
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    // A result's name with what you typed in bold accent (its first place, any case), as rich text
    function marked(label) {
        const esc = t => t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const q = query.trim();
        const at = q ? label.toLowerCase().indexOf(q.toLowerCase()) : -1;
        if (at < 0) return esc(label);
        return esc(label.slice(0, at)) + `<font color="${Appearance.colors.colPrimary}"><b>` + esc(label.slice(at, at + q.length))
            + "</b></font>" + esc(label.slice(at + q.length));
    }
}
