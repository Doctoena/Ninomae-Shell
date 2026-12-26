import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

/**
 * What Settings' search found: a frame that grows down round the header's search and Close, which stay where they are
 * on top of it, with the results joined on under them. A result is its page's icon, its name and its page (a keybind:
 * its keys). The `selected` one opens up to say exactly where it is, with an Enter piece at its end, under Close.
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

    readonly property real pad: 8 // From the pieces to the frame
    readonly property real gap: 3 // Between pieces
    readonly property real rowHeight: 38
    readonly property real tallHeight: 54 // The chosen one's
    readonly property real roundness: headHeight / 2 // The outer corners, the search box's own
    // From the count, not the rows: they pass their height between them as the chosen one changes
    readonly property real listHeight: results.length === 0 ? tallHeight : results.length * (rowHeight + gap) - gap + tallHeight - rowHeight
    readonly property real shownHeight: Math.min(listHeight, maxHeight - headHeight - gap - pad * 2)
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
    height: headHeight + pad * 2 + (shownHeight + gap) * reveal
    function toTop() { list.contentY = 0; }
    onSelectedChanged: { // Up / Down past the edge: scroll it into view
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
        anchors { fill: parent; topMargin: panel.pad + panel.headHeight + panel.gap; leftMargin: panel.pad; rightMargin: panel.pad; bottomMargin: panel.pad }
        clip: true
        FlatPiece { // Nothing found
            visible: panel.results.length === 0
            width: parent.width
            height: panel.tallHeight
            bottomLeftRadius: panel.roundness
            bottomRightRadius: panel.roundness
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
                        readonly property real endRadius: index === panel.results.length - 1 ? panel.roundness : 5
                        width: parent.width
                        height: button.height
                        RippleButton {
                            id: button
                            property real grow: result.lit ? 1 : 0 // Opened up: all of it moves by this
                            Behavior on grow { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            function between(small, tall) { return small + (tall - small) * grow; }
                            padding: 0
                            horizontalPadding: 0 // The style adds 2 to it: the pieces line up with the search and Close
                            width: parent.width
                            height: between(panel.rowHeight, panel.tallHeight)
                            colBackground: "transparent"
                            colBackgroundHover: "transparent"
                            colRipple: "transparent"
                            onClicked: panel.chosen(result.modelData)
                            contentItem: Item {
                                FlatPiece {
                                    id: body
                                    width: parent.width - (panel.endWidth + panel.gap) * button.grow
                                    height: parent.height
                                    lit: result.lit
                                    hovered: button.hovered
                                    bottomLeftRadius: result.endRadius
                                    bottomRightRadius: button.between(result.endRadius, 5)
                                    PageDisc {
                                        id: disc
                                        anchors { left: parent.left; leftMargin: button.between(6, 9); verticalCenter: parent.verticalCenter }
                                        width: button.between(26, 36)
                                        icon: result.page.icon
                                        iconRotation: result.page.iconRotation || 0
                                    }
                                    Item {
                                        id: words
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
                                        anchors { right: parent.right; rightMargin: result.modelData.keybind ? 8 : 14; verticalCenter: parent.verticalCenter }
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
                                }
                                FlatPiece { // Enter opens the chosen one
                                    anchors { left: body.right; leftMargin: panel.gap }
                                    visible: button.grow > 0
                                    opacity: button.grow
                                    width: panel.endWidth
                                    height: parent.height
                                    lit: true
                                    hovered: button.hovered
                                    bottomRightRadius: result.endRadius
                                    MaterialSymbol {
                                        anchors.centerIn: parent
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
