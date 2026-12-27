import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

// Events under the clock drawer's pages: a small line naming them, then a joined line each (ClockEventLine), `events`
// with their buttons and as many of `coming` ([{ event, ms: its day }]) as fill it up to `lines`. More scroll. A click on
// one coming up is `picked`. `clock`: the drawer (ClockWidgetTooltip)
Item {
    id: root
    required property var clock
    property var events: []
    property var coming: []
    property int lines: 3
    property string title
    property string note
    signal picked(var event, real ms)
    readonly property var items: events.map(e => ({ event: e, ms: 0 })).concat(coming.slice(0, Math.max(0, lines - events.length)))
    function heightOf(n) { return 18 + (n > 0 ? n * 33 - 3 : 0); }
    implicitHeight: heightOf(lines)
    StyledText {
        x: 8
        text: root.title
        font.pixelSize: 11
        color: Appearance.colors.colSubtextGlass
    }
    StyledText {
        anchors { right: parent.right; rightMargin: 8 }
        text: root.note
        font.pixelSize: 11
        color: Appearance.colors.colSubtextGlass
    }
    StyledFlickable {
        y: 18
        width: parent.width
        height: parent.height - y
        clip: true
        contentHeight: column.implicitHeight
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: column
            width: parent.width
            spacing: 3
            Repeater {
                id: list
                model: root.items
                ClockEventLine {
                    required property var modelData
                    required property int index
                    width: column.width
                    clock: root.clock
                    event: modelData.event
                    day: modelData.ms ? Qt.locale().toString(new Date(modelData.ms), "ddd d") : ""
                    away: modelData.ms ? root.clock.daysWords(Math.round((modelData.ms - root.clock.dayStartMs) / 86400000)) : ""
                    topLeftRadius: index === 0 ? 15 : 5
                    topRightRadius: topLeftRadius
                    bottomLeftRadius: index === list.count - 1 ? 15 : 5
                    bottomRightRadius: bottomLeftRadius
                    onClicked: root.picked(event, modelData.ms)
                }
            }
        }
    }
}
