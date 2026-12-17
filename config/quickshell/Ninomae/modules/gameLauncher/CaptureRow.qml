import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * A row of the list beside a large screenshot or clip: its thumb (the default slot), the day bold with the time
 * beside it, then a quiet detail line. The rows sit 2 px apart as one stack, round only at its top and foot
 * (`first`, `last`). The one showing is tinted, with a lit edge just outside the stack.
 */
Item {
    id: row
    property bool selected: false
    property bool first: false
    property bool last: false
    property string title
    property string aside // Beside the title, quieter (the time)
    property string detail
    default property alias thumb: thumbSlot.data
    signal clicked()
    height: 64
    readonly property bool hovered: rowHover.hovered
    readonly property real _top: first ? 18 : 5
    readonly property real _foot: last ? 18 : 5
    Rectangle {
        anchors.fill: parent
        topLeftRadius: row._top; topRightRadius: row._top
        bottomLeftRadius: row._foot; bottomRightRadius: row._foot
        color: row.selected ? ColorUtils.transparentize(Appearance.colors.colPrimary, rowHover.hovered ? 0.72 : 0.8)
            : Appearance.ink(rowHover.hovered ? 0.08 : 0.045)
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    Rectangle { // The lit edge, in the list's left margin (the list leaves room for it)
        visible: row.selected
        x: -9
        anchors.verticalCenter: parent.verticalCenter
        width: 3; height: parent.height - 20
        radius: 1.5
        color: Appearance.colors.colPrimary
    }
    Item { id: thumbSlot; x: 6; y: 6; width: 92; height: 52 }
    Column {
        anchors { left: thumbSlot.right; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        spacing: 3
        Row {
            width: parent.width
            spacing: 6
            StyledText {
                id: titleText
                width: Math.min(implicitWidth, parent.width - (asideText.visible ? asideText.implicitWidth + 6 : 0))
                elide: Text.ElideRight
                text: row.title
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: row.selected ? Font.DemiBold : Font.Medium
                color: row.selected ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.4) : Appearance.colors.colOnLayer3
            }
            StyledText {
                id: asideText
                anchors.baseline: titleText.baseline
                visible: text !== ""
                text: row.aside
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: row.selected ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.2) : Appearance.colors.colSubtext
            }
        }
        StyledText {
            width: parent.width
            elide: Text.ElideRight
            visible: text !== ""
            text: row.detail
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtext
        }
    }
    HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: row.clicked() }
}
