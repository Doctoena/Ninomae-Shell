import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * The search's Emoji segment (V5a): every emoji in a grid on a card, filtered as you type, the chosen one solid
 * accent and named in a capsule under the card with Copy. With nothing typed, the ones copied lately come first on
 * a Recent line. The keys come from the search field: the arrows walk both as one grid, Enter copies.
 */
ColumnLayout {
    id: root
    property string query: ""
    signal closeRequested()
    spacing: 8

    readonly property int columns: 9
    readonly property bool typing: query.trim() !== ""
    // Each line: the emoji, its name, then keywords ("😀 grinning face · face smile happy…")
    readonly property var emojis: typing ? Emojis.search(query.trim()) : Emojis.list
    readonly property var recent: typing ? [] : Emojis.recent
    readonly property bool hasRecent: recent.length > 0
    readonly property int offset: hasRecent ? columns : 0 // The Recent line takes a whole line of places
    readonly property int count: emojis.length
    property int pos: 0 // The chosen place: the Recent line's, then the grid's
    onEmojisChanged: pos = 0
    readonly property string chosenLine: (pos < offset ? recent[pos] : emojis[pos - offset]) ?? ""
    readonly property string chosenEmoji: chosenLine.match(/^\s*(\S+)/)?.[1] ?? ""
    readonly property string chosenName: { // Its name comes before the " · " and the keywords
        const rest = chosenLine.replace(/^\s*\S+\s+/, "");
        return rest.includes(" · ") ? rest.split(" · ")[0] : rest.split(" ").slice(0, 4).join(" ");
    }

    function move(dx, dy) {
        if (root.count === 0) return;
        let t = root.pos + dx + dy * root.columns;
        if (root.hasRecent && t >= root.recent.length && t < root.offset) // The Recent line's empty places
            t = dx > 0 ? root.offset : root.recent.length - 1;
        root.pos = Math.max(0, Math.min(root.offset + root.count - 1, t));
        if (root.pos >= root.offset) grid.positionViewAtIndex(root.pos - root.offset, GridView.Contain);
    }
    function activate() {
        if (root.chosenEmoji === "") return;
        Quickshell.clipboardText = root.chosenEmoji;
        Emojis.remember(root.chosenEmoji);
        root.closeRequested();
    }

    component Head: StyledText { // A part's name, small accent capitals like the results' sections
        Layout.leftMargin: 10
        Layout.topMargin: 6
        Layout.bottomMargin: 2
        font.pixelSize: Appearance.font.pixelSize.smallest
        font.weight: Font.DemiBold
        font.letterSpacing: 1.1
        color: Appearance.colors.colPrimary
    }
    component Cell: Item {
        id: cell
        property string line
        property int place
        readonly property bool chosen: root.pos === place
        implicitWidth: grid.cellWidth
        implicitHeight: grid.cellHeight
        Rectangle {
            visible: cell.chosen
            anchors { fill: parent; margins: 4 }
            radius: 16
            color: Appearance.colors.colPrimary
            Rectangle { z: -1; anchors { fill: parent; margins: -3 } radius: 19; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) }
        }
        Text {
            anchors.centerIn: parent
            text: cell.line.match(/^\s*(\S+)/)?.[1] ?? ""
            font.pixelSize: 26
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.pos = cell.place
            onClicked: {
                root.pos = cell.place;
                root.activate();
            }
        }
    }

    Rectangle { // The card
        visible: root.count > 0
        Layout.fillWidth: true
        implicitHeight: cardColumn.implicitHeight + 12
        radius: 18
        color: Appearance.ink(0.035)
        border { width: 1; color: Appearance.ink(0.08) }
        ColumnLayout {
            id: cardColumn
            x: 6; y: 6
            width: parent.width - 12
            spacing: 0
            Head { visible: root.hasRecent; text: Translation.tr("Recent").toUpperCase() }
            Row {
                visible: root.hasRecent
                Repeater {
                    model: root.recent
                    Cell {
                        required property string modelData
                        required property int index
                        line: modelData
                        place: index
                    }
                }
            }
            Rectangle {
                visible: root.hasRecent
                Layout.fillWidth: true
                Layout.leftMargin: 10; Layout.rightMargin: 10; Layout.topMargin: 4
                implicitHeight: 1
                color: Appearance.ink(0.06)
            }
            Head { visible: root.hasRecent; text: Translation.tr("All").toUpperCase() }
            GridView {
                id: grid
                Layout.fillWidth: true
                // Five lines, four under the Recent one
                implicitHeight: Math.min(Math.ceil(root.count / root.columns), root.hasRecent ? 4 : 5) * cellHeight
                cellWidth: width / root.columns
                cellHeight: 54
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.emojis
                delegate: Cell {
                    required property string modelData
                    required property int index
                    width: grid.cellWidth
                    height: grid.cellHeight
                    line: modelData
                    place: index + root.offset
                }
            }
        }
    }
    Rectangle { // The chosen one, named, and Copy
        visible: root.count > 0
        Layout.fillWidth: true
        implicitHeight: 44
        radius: height / 2
        color: Appearance.ink(0.04)
        border { width: 1; color: Appearance.ink(0.1) }
        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 16 }
            spacing: 10
            Text {
                text: root.chosenEmoji
                font.pixelSize: 20
            }
            StyledText {
                Layout.fillWidth: true
                text: root.chosenName.charAt(0).toUpperCase() + root.chosenName.slice(1)
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer3
            }
            StyledText {
                text: Translation.tr("Copy") + "  ↵"
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colPrimary
            }
        }
    }
}
