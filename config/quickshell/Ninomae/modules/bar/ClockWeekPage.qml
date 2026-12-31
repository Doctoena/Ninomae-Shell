import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick

// The clock drawer's week: today and the six days after as plain rows with fine lines between, each with its weather, its temperatures on the
// week's own scale (from icy to warm) and what's on. The chosen day is opened up on a card: its hours and its events on them
// (ClockWeekGraph), and under those the picked event with what you can do with it. A click on its row goes back to
// today. `clock`: the drawer (ClockWidgetTooltip)
Item {
    id: root
    required property var clock
    readonly property var days: {
        const list = [], t = new Date(clock.dayStartMs);
        for (let i = 0; i < 7; i++) {
            const date = new Date(t.getFullYear(), t.getMonth(), t.getDate() + i);
            list.push({ ms: date.getTime(), date: date, forecast: clock.weatherOn ? Weather.forecastOn(CalendarService.key(date)) : null,
                        events: clock.hasEvents ? CalendarService.eventsOn(date) : [] });
        }
        return list;
    }
    readonly property var temps: days.filter(d => d.forecast).map(d => [clock.degrees(d.forecast.low), clock.degrees(d.forecast.high)])
    readonly property real coldest: Math.min(...temps.map(t => t[0]))
    readonly property real warmest: Math.max(...temps.map(t => t[1]))
    readonly property real rowHeight: 34
    readonly property real openHeight: height - 6 * (rowHeight + 3)

    // A temperature's own colour: icy, then the plain ink around freezing, then warm
    readonly property bool dark: Appearance.m3colors.darkmode
    readonly property color cold: clock.cold
    readonly property color mild: dark ? "#eceaf2" : "#8d8a99"
    readonly property color warm: dark ? "#ffc27a" : "#d07a1c"
    function shade(degrees) {
        const c = String(Weather.data.temp).endsWith("F") ? (degrees - 32) / 1.8 : degrees;
        const to = c < 0 ? cold : warm, k = Math.min(1, Math.abs(c) / (c < 0 ? 10 : 20));
        return Qt.rgba(mild.r + (to.r - mild.r) * k, mild.g + (to.g - mild.g) * k, mild.b + (to.b - mild.b) * k, 1);
    }
    // The event told about under the hours: the one clicked, else the day's first not over yet
    function pickedOf(events) { return events.find(e => clock.eventKey(e) === clock.pickedKey) ?? events.find(e => e.allDay || e.end > clock.nowMs) ?? events[0] ?? null; }

    Column {
        width: parent.width
        spacing: 3
        Repeater {
            model: 7
            Rectangle {
                id: day
                required property int index
                readonly property var info: root.days[index]
                readonly property var forecast: info.forecast
                readonly property var events: info.events
                readonly property bool open: info.ms === root.clock.chosenMs
                width: root.width
                height: open ? root.openHeight : root.rowHeight
                Behavior on height { NumberAnimation { duration: Appearance.durations.normal; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel } }
                clip: height !== root.rowHeight
                radius: Math.min(18, height / 2)
                color: open ? root.clock.tint(Appearance.m3colors.darkmode ? 0.18 : 0.12) : Appearance.ink(area.containsMouse ? 0.06 : 0)
                Rectangle { // Between two closed days
                    visible: !day.open && day.index > 0 && root.days[day.index - 1].ms !== root.clock.chosenMs
                    x: 14
                    y: -2
                    width: parent.width - 28
                    height: 1
                    color: Appearance.ink(0.07)
                }
                Item {
                    width: parent.width
                    height: root.rowHeight
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clock.choose(day.open ? root.clock.dayStartMs : day.info.ms)
                    }
                    StyledText {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: day.index === 0 ? Translation.tr("Today") : Qt.locale().toString(day.info.date, "ddd d")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    Item { // The weather: its icon, the low and the high with the day's stretch of the week's temperatures between
                        id: weather
                        visible: !!day.forecast
                        readonly property real lo: root.clock.degrees(day.forecast?.low)
                        readonly property real hi: root.clock.degrees(day.forecast?.high)
                        readonly property real span: Math.max(1, root.warmest - root.coldest)
                        height: parent.height
                        readonly property int pop: day.forecast?.pop ?? 0
                        Rectangle { // Rain or snow likely: a line under its icon, filled to the chance
                            visible: weather.pop >= 30
                            x: 70
                            y: 25
                            width: 18
                            height: 3
                            radius: 1.5
                            color: Appearance.ink(0.12)
                            Rectangle {
                                width: parent.width * weather.pop / 100
                                height: 3
                                radius: 1.5
                                color: root.cold
                            }
                        }
                        MaterialSymbol {
                            x: 70
                            anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: weather.pop >= 30 ? -3 : 0 }
                            text: day.forecast?.icon ?? ""
                            iconSize: 18
                            fill: 1
                            color: Appearance.colors.colOnLayer0
                        }
                        StyledText {
                            x: 94
                            width: 30
                            horizontalAlignment: Text.AlignRight
                            anchors.verticalCenter: parent.verticalCenter
                            text: day.forecast?.low ?? ""
                            font.pixelSize: 11
                            color: Appearance.colors.colSubtextGlass
                        }
                        Rectangle {
                            x: 132
                            anchors.verticalCenter: parent.verticalCenter
                            width: 70
                            height: 6
                            radius: 3
                            color: Appearance.ink(0.1)
                            Rectangle {
                                x: (weather.lo - root.coldest) / weather.span * parent.width
                                width: Math.max(6, (weather.hi - weather.lo) / weather.span * parent.width)
                                height: 6
                                radius: 3
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: root.shade(weather.lo) }
                                    GradientStop { position: 1; color: root.shade(weather.hi) }
                                }
                            }
                            Rectangle { // Now
                                visible: day.index === 0 && !isNaN(root.clock.temp)
                                x: Math.max(0, Math.min(1, (root.clock.temp - root.coldest) / weather.span)) * parent.width - 5
                                y: -2
                                width: 10
                                height: 10
                                radius: 5
                                color: Appearance.colors.colOnLayer0
                                border { width: 2; color: Appearance.colors.colLayer0 }
                            }
                        }
                        StyledText {
                            x: 210
                            anchors.verticalCenter: parent.verticalCenter
                            text: day.forecast?.high ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                        }
                    }
                    StyledText { // The day's weather in words: while it's open, or with no events to show
                        visible: day.open || !root.clock.hasEvents
                        x: day.forecast ? 250 : 80
                        width: (addChip.visible ? addChip.x : parent.width) - x - 8
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: (day.forecast?.condition ?? "") + (weather.pop >= 30 ? ` · ${weather.pop}%` : "")
                        font.pixelSize: 11
                        color: Appearance.colors.colSubtextGlass
                    }
                    Row { // What's on: two in their colours, or the first and how many more
                        id: pills
                        visible: !day.open
                        readonly property int count: day.events.length
                        readonly property real room: parent.width - (day.forecast ? 250 : 80) - 7
                        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Repeater {
                            model: day.events.slice(0, pills.count > 2 ? 1 : 2)
                            Rectangle {
                                id: pill
                                required property var modelData
                                readonly property real most: pills.count === 1 ? pills.room : pills.count === 2 ? (pills.room - 4) / 2 : pills.room - 34
                                width: Math.min(most, pillName.implicitWidth + (pillTime.visible ? pillTime.width + 5 : 0) + 18)
                                height: 22
                                radius: 11
                                color: Qt.alpha(modelData.colour, 0.28)
                                StyledText {
                                    id: pillName
                                    x: 9
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: pill.width - 18 - (pillTime.visible ? pillTime.width + 5 : 0)
                                    elide: Text.ElideRight
                                    text: pill.modelData.label ?? pill.modelData.title
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer0
                                }
                                StyledText { // When it starts, if that leaves its name room
                                    id: pillTime
                                    visible: text !== "" && Math.min(pillName.implicitWidth, 60) + implicitWidth + 23 <= pill.most
                                    anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
                                    text: pill.modelData.allDay || pill.modelData.start < day.info.ms ? "" : root.clock.shortTime(new Date(pill.modelData.start))
                                    font.pixelSize: 11
                                    color: Appearance.colors.colOnLayer0
                                    opacity: 0.8
                                }
                            }
                        }
                        Rectangle {
                            visible: pills.count > 2
                            width: 30
                            height: 22
                            radius: 11
                            color: Appearance.ink(0.12)
                            StyledText {
                                anchors.centerIn: parent
                                text: "+" + (pills.count - 1)
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                        }
                    }
                    ClockChip {
                        id: addChip
                        visible: day.open && root.clock.hasEvents && CalendarService.writable.length > 0
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        symbol: "add"
                        label: Translation.tr("Add")
                        onClicked: {
                            CalendarService.addOn(day.info.date);
                            root.clock.dismissed();
                        }
                    }
                }
                Loader { // Its hours and its events, while it's open or closing
                    y: root.rowHeight
                    width: parent.width
                    height: root.openHeight - y
                    active: day.open || day.height > root.rowHeight + 1
                    opacity: Math.max(0, Math.min(1, (day.height - root.rowHeight) / Math.max(1, root.openHeight - root.rowHeight)))
                    sourceComponent: Item {
                        id: opened
                        readonly property var picked: root.pickedOf(day.events)
                        ClockWeekGraph {
                            visible: !!day.forecast
                            width: parent.width
                            height: parent.height - (line.active ? 41 : 4)
                            clock: root.clock
                            dayMs: day.info.ms
                            events: day.events
                            pickedKey: opened.picked ? root.clock.eventKey(opened.picked) : ""
                            onPicked: key => root.clock.pickedKey = key
                        }
                        Loader {
                            id: line
                            active: !!day.forecast && !!opened.picked
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 5 }
                            height: 30
                            sourceComponent: ClockEventLine {
                                clock: root.clock
                                event: opened.picked
                                color: "transparent" // The day's card is round it already
                            }
                        }
                        Loader { // No forecast: the events alone
                            active: !day.forecast && root.clock.hasEvents
                            anchors { fill: parent; margins: 5; topMargin: 0 }
                            sourceComponent: ClockEventLines {
                                clock: root.clock
                                events: day.events
                                title: day.events.length === 0 ? Translation.tr("Nothing on this day") : ""
                                lines: 4
                            }
                        }
                    }
                }
            }
        }
    }
}
