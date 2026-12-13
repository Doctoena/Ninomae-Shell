import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * Two weeks of days to click, as the New event card's: the month over them with ‹ ›, the weekdays' names, the chosen
 * day lit, today ringed, a dot under a day with events, days gone by dimmed. picked(day) says which was clicked.
 */
Column {
    id: root
    property var chosen // The day lit
    property var today
    property int weekStart: Config.options.calendar.weekStart
    property real discSize: 30
    signal picked(var day)

    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); }
    function weekOf(d) { return addDays(d, -((d.getDay() - weekStart + 7) % 7)); }
    property var start: weekOf(chosen) // The first of the two weeks shown
    readonly property real cell: width / 7
    spacing: 2

    Item {
        width: parent.width
        height: 26
        StyledText {
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            text: {
                const b = root.addDays(root.start, 13);
                return root.start.getMonth() === b.getMonth() ? Qt.formatDate(root.start, "MMMM yyyy")
                    : `${Qt.formatDate(root.start, "MMM")} – ${Qt.formatDate(b, "MMM yyyy")}`;
            }
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colSubtextGlass
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            Step { symbol: "chevron_left"; onClicked: root.start = root.addDays(root.start, -14) }
            Step { symbol: "chevron_right"; onClicked: root.start = root.addDays(root.start, 14) }
        }
    }
    Row {
        Repeater {
            model: 7
            StyledText {
                required property int index
                width: root.cell
                horizontalAlignment: Text.AlignHCenter
                text: Qt.locale().dayName((root.weekStart + index) % 7, Locale.ShortFormat)
                font.pixelSize: 10
                color: Appearance.colors.colSubtextGlass
            }
        }
    }
    Grid {
        columns: 7
        Repeater {
            model: 14
            RippleButton {
                id: disc
                required property int index
                readonly property var date: root.addDays(root.start, index)
                readonly property bool isChosen: CalendarService.sameDay(date, root.chosen)
                readonly property bool isToday: CalendarService.sameDay(date, root.today)
                implicitWidth: root.cell
                implicitHeight: root.discSize + 4
                padding: 0
                colBackground: "transparent"
                colBackgroundHover: "transparent"
                colRipple: "transparent"
                rippleEnabled: false
                onClicked: root.picked(date)
                Rectangle {
                    anchors.centerIn: parent
                    width: root.discSize
                    height: root.discSize
                    radius: root.discSize / 2
                    color: disc.isChosen ? Appearance.colors.colPrimary : disc.hovered ? Appearance.ink(0.1) : "transparent"
                    border { width: disc.isToday && !disc.isChosen ? 1.5 : 0; color: Appearance.colors.colOnLayer0 }
                }
                Rectangle { // A day with events
                    visible: CalendarService.eventsOn(disc.date).length > 0
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                    width: 4
                    height: 4
                    radius: 2
                    color: disc.isChosen ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                }
                contentItem: StyledText {
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: disc.date.getDate()
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: disc.isChosen ? Font.Bold : Font.Normal
                    color: disc.isChosen ? Appearance.colors.colOnPrimary
                        : ColorUtils.transparentize(Appearance.colors.colOnLayer0, disc.date < root.today ? 0.55 : 0)
                }
            }
        }
    }

    component Step: RippleButton {
        property string symbol
        implicitWidth: 26
        implicitHeight: 26
        buttonRadius: 13
        padding: 0
        colBackground: "transparent"
        colBackgroundHover: Appearance.ink(0.12)
        colRipple: Appearance.ink(0.2)
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: parent.symbol
            iconSize: 18
            color: Appearance.colors.colOnLayer0
        }
    }
}
