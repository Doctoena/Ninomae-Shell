import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * A day's forecast, small: its icon and high (`withLow`: high / low), with the condition and the chance of rain in a
 * tooltip. Shows for today and the six days after, while weather is on (the bar's weather setting).
 */
Item {
    id: root
    property var day
    property bool withLow: false
    property color colour: Appearance.colors.colOnLayer0
    readonly property var forecast: Weather.enabled && day ? Weather.forecastOn(CalendarService.key(day)) : null
    visible: forecast !== null
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    width: implicitWidth
    height: implicitHeight
    Row {
        id: row
        spacing: 3
        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.forecast?.icon ?? ""
            iconSize: 16
            fill: 1
            color: root.colour
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.withLow ? `${root.forecast?.high ?? ""} / ${root.forecast?.low ?? ""}` : (root.forecast?.high ?? "")
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: root.colour
        }
    }
    MouseArea { // Hover only: clicks go to the day under it
        id: hover
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        StyledToolTip {
            extraVisibleCondition: hover.containsMouse
            text: root.forecast ? Translation.tr("%1, %2 / %3, %4 % chance of rain").arg(root.forecast.condition)
                .arg(root.forecast.high).arg(root.forecast.low).arg(root.forecast.pop) : ""
        }
    }
}
