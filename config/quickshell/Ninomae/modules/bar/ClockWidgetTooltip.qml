import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
// The bar clock's drawer, in one well, 444 wide. The centrepiece is a dial of the whole day
// (midnight at the bottom, noon at the top) set into a round seat cut into a long glass bar: by day the daylight lit and
// the part gone solid, by night the night since sunset; sunrise and sunset as notches, now as a dot; inside, the
// greeting, the time, the date and what's coming (the first rain or snow in the hours below). The bar's halves read out
// from the dial, matched: a disc, a big value, a caption and a bar with now on it. Left the weather now on today's low
// to high, right (lit) the next sunset or sunrise on the daylight or the night so far. Under it the next twelve hours in
// one strip (only now lit, tomorrow named at midnight, rain and snow as a capsule at the hour's foot, the temperatures
// as a lit line) and four facts as joined segments (the fourth strong sun, else tomorrow). Then what's coming up in your
// calendars: the next three events this week as one-line rows in one piece (the next lit, how long until it), a click
// opening the calendar on its day, and the events pinned in the calendar to count down to. With weather off, the dial
// in its seat and those below it alone, the drawer as narrow as the seat.
BarDrawerPopup {
    id: root
    // Whole minutes: with second precision (lock screen, or the seconds option) nothing below re-runs each second
    readonly property real nowMs: Math.floor(DateTime.clock.date.getTime() / 60000) * 60000
    readonly property date now: new Date(nowMs)
    readonly property int currentHour: now.getHours()
    readonly property real nowH: currentHour + now.getMinutes() / 60
    readonly property string greeting: {
        if (currentHour < 6) return Translation.tr("Good night");
        if (currentHour < 12) return Translation.tr("Good morning");
        if (currentHour < 18) return Translation.tr("Good afternoon");
        return Translation.tr("Good evening");
    }
    function clockTime(date) { return Qt.locale().toString(date, DateTime.is12Hour ? "h:mm AP" : "HH:mm"); }
    function hourLabel(date) { return DateTime.is12Hour ? String(date.getHours() % 12 || 12) : Qt.locale().toString(date, "HH"); }
    function timeOnly(date) { return DateTime.is12Hour ? `${date.getHours() % 12 || 12}:${String(date.getMinutes()).padStart(2, "0")}` : Qt.locale().toString(date, "HH:mm"); }
    function hourTime(h) { const d = new Date(now); d.setHours(Math.floor(h), Math.round(h % 1 * 60), 0, 0); return timeOnly(d); } // 17.22 → "5:13"
    function hoursOf(date) { return date.getHours() + date.getMinutes() / 60; }
    function sameDay(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
    function duration(ms) { return CalendarService.soon(ms); } // "1 h 28 min", "28 min": as the calendar says it
    function degrees(text) { const match = String(text ?? "").match(/^(-?\d+)/); return match ? parseInt(match[1]) : NaN; }

    // ═══════ The sun ═══════
    readonly property var sunEvents: Weather.data.sunEvents ?? []
    // Today's sunrise and sunset in hours (a guess at 6 and 18 until the weather has loaded, or with it off)
    readonly property real riseH: { const e = sunEvents.find(e => e.sunrise && sameDay(e.time, now)); return e ? hoursOf(e.time) : 6; }
    readonly property real setH: { const e = sunEvents.find(e => !e.sunrise && sameDay(e.time, now)); return e ? hoursOf(e.time) : 18; }
    readonly property bool night: nowH < riseH || nowH >= setH
    readonly property var nextSunEvent: sunEvents.find(e => e.time > now) ?? null
    readonly property bool nextIsSunrise: nextSunEvent ? nextSunEvent.sunrise : night

    // ═══════ Weather ═══════
    readonly property bool weatherOn: Weather.enabled
    readonly property int temp: degrees(Weather.data.temp)
    readonly property int high: degrees(Weather.data.high)
    readonly property int low: degrees(Weather.data.low)
    // The fetch holds 12 hours from when it ran: the ones still ahead (the current hour counts as now)
    readonly property var hours: (Weather.data.hourly ?? []).filter(h => h.time.getTime() + 3600000 > nowMs).slice(0, 12)
    function isSnow(icon) { return /snow|hail/.test(icon); }
    // What's coming: the first rain, snow or storm likely in the hours ahead
    readonly property var wetHour: hours.find(h => h.pop >= 30) ?? null
    readonly property string nextLine: {
        if (!wetHour) return "";
        const what = wetHour.icon === "thunderstorm" ? Translation.tr("Storms") : isSnow(wetHour.icon) ? Translation.tr("Snow") : Translation.tr("Rain");
        return wetHour === hours[0] ? Translation.tr("%1 now").arg(what) : Translation.tr("%1 from %2").arg(what).arg(Qt.locale().toString(wetHour.time, DateTime.is12Hour ? "h AP" : "HH:00"));
    }
    readonly property string nextIcon: !wetHour ? "" : wetHour.icon === "thunderstorm" ? "thunderstorm" : isSnow(wetHour.icon) ? "ac_unit" : "umbrella"
    // The fourth fact: strong sun, else tomorrow's high and low (rain is in the dial and the strip already)
    readonly property var lastFact: {
        const uv = Weather.data.uv ?? 0;
        if (Weather.data.isDay && uv >= 3) {
            const level = uv >= 11 ? Translation.tr("extreme") : uv >= 8 ? Translation.tr("very high") : uv >= 6 ? Translation.tr("high") : Translation.tr("moderate");
            return { icon: "light_mode", value: Translation.tr("UV %1").arg(uv), name: level, warning: uv >= 8 };
        }
        const next = (Weather.data.daily ?? {})[Qt.formatDate(new Date(nowMs + 86400000), "yyyy-MM-dd")];
        return next ? { icon: next.icon, value: `${degrees(next.high)}° / ${degrees(next.low)}°`, name: Translation.tr("tomorrow"), warning: false }
                    : { icon: "event", value: "--", name: Translation.tr("tomorrow"), warning: false };
    }
    readonly property var compass: ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
    readonly property var facts: [
        // The arrow points the way the wind blows: from WSW, so toward ENE
        { icon: "north", turn: (Math.max(0, compass.indexOf(Weather.data.windDir)) * 22.5 + 180) % 360,
          value: Weather.data.wind || "--", name: Translation.tr("from %1").arg(Weather.data.windDir || "--"), warning: false },
        { icon: "water_drop", value: Weather.data.humidity || "--", name: Translation.tr("humidity"), warning: false },
        { icon: "thermostat", value: isNaN(degrees(Weather.data.tempFeelsLike)) ? "--" : degrees(Weather.data.tempFeelsLike) + "°", name: Translation.tr("feels like"), warning: false },
        lastFact
    ]

    // The content lives as long as the bar, so refresh on opening (skipped while the data is fresh)
    onWantedChanged: if (wanted) Weather.getData()

    // ═══════ Your calendars: the next three events in the week ahead (today's all day ones too) ═══════
    readonly property real dayStartMs: new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    readonly property bool showEvents: Config.options.calendar.clockEvents // Settings → Calendar: off, none of this
    readonly property var upcoming: {
        if (!showEvents) return [];
        const until = dayStartMs + 8 * 86400000;
        return CalendarService.shown.filter(e => (e.allDay ? e.last >= dayStartMs : e.end > nowMs) && e.first < until)
            .sort((a, b) => (a.allDay ? a.first : a.start) - (b.allDay ? b.first : b.start)).slice(0, 3);
    }
    function dayWord(ms) {
        const n = Math.round((new Date(ms).setHours(0, 0, 0, 0) - dayStartMs) / 86400000);
        return n <= 0 ? Translation.tr("Today") : n === 1 ? Translation.tr("Tomorrow") : Qt.locale().toString(new Date(ms), "dddd");
    }
    function eventWhen(e) { // "Today · 2:30 – 3:30 PM", "Friday · All day"
        if (e.allDay) {
            const days = Math.round((e.last - e.first) / 86400000) + 1;
            return `${dayWord(Math.max(e.first, dayStartMs))} · ${days > 1 ? Translation.tr("%1 days").arg(days) : Translation.tr("All day")}`;
        }
        return `${dayWord(e.start)} · ${clockTime(new Date(e.start))} – ${clockTime(new Date(e.end))}`;
    }
    function untilWords(e) { // "Now", "40 min", "3 h", else nothing (the day says it)
        if (e.allDay) return e.first <= dayStartMs ? Translation.tr("Today") : "";
        if (e.start <= nowMs) return Translation.tr("Now");
        return e.start - nowMs < 12 * 3600000 ? duration(e.start - nowMs) : "";
    }

    readonly property color accent: Appearance.colors.colPrimary
    function tint(alpha) { return Qt.rgba(accent.r, accent.g, accent.b, alpha); }

    Item { // Fixed-width wrapper: the drawer sizes itself from this (a layout ignores a set implicitWidth)
        id: wrap
        readonly property real seat: 196 // The dial's round seat
        readonly property real inner: 420 // Inside the well's padding
        implicitWidth: (root.weatherOn ? inner : seat) + 24
        implicitHeight: mainCol.implicitHeight + 28 + 6 // The well's padding (more on top, round the dial), then breathing room
        GlassWell {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: mainCol.implicitHeight + 28
        }
        ColumnLayout {
            id: mainCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12; topMargin: 16 }
            spacing: 12

            // ═══════ The bar with the dial set into it ═══════
            Item {
                id: barRow
                Layout.fillWidth: true
                implicitHeight: wrap.seat
                // What shows of each half beside the seat: the words sit in its middle
                readonly property real shown: width / 2 - wrap.seat / 2

                BarSegment { // The weather now
                    visible: root.weatherOn
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    width: parent.width / 2 - 16
                    height: 136
                    roundStart: true
                    cap: 18
                    SideStack {
                        x: barRow.shown / 2 - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        textWidth: barRow.shown - 16
                        glyph: Weather.data.icon || "cloud"
                        value: isNaN(root.temp) ? "--°" : root.temp + "°"
                        caption: Weather.data.condition || Translation.tr("Unknown")
                        showBar: !isNaN(root.high) && !isNaN(root.low) && root.high > root.low
                        lo: root.low + "°"
                        hi: root.high + "°"
                        at: isNaN(root.temp) ? -1 : (root.temp - root.low) / (root.high - root.low)
                    }
                }

                BarSegment { // The next sunset or sunrise, lit
                    visible: root.weatherOn && root.nextSunEvent !== null
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: parent.width / 2 - 16
                    height: 136
                    roundEnd: true
                    lit: true
                    cap: 18
                    SideStack {
                        x: parent.width - barRow.shown / 2 - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        lit: true
                        textWidth: barRow.shown - 16
                        glyph: root.nextIsSunrise ? "wb_twilight" : "nights_stay"
                        value: root.nextSunEvent ? root.timeOnly(root.nextSunEvent.time) : ""
                        suffix: root.nextSunEvent && DateTime.is12Hour ? Qt.locale().toString(root.nextSunEvent.time, "AP") : ""
                        caption: !root.nextSunEvent ? "" : (root.nextIsSunrise ? Translation.tr("sunrise in %1") : Translation.tr("sunset in %1"))
                            .arg(root.duration(root.nextSunEvent.time.getTime() - root.nowMs))
                        // The night since sunset (or the daylight since sunrise), now on it
                        lo: root.hourTime(root.night ? root.setH : root.riseH)
                        hi: root.nextSunEvent ? root.timeOnly(root.nextSunEvent.time) : "" // The same time as above it
                        at: !root.night ? (root.nowH - root.riseH) / (root.setH - root.riseH)
                            : ((root.nowH < root.riseH ? root.nowH + 24 : root.nowH) - root.setH) / (root.riseH + 24 - root.setH)
                    }
                }

                Rectangle { // The dial's seat: a disc of the drawer's own dark, cut into the bar
                    anchors.centerIn: parent
                    width: wrap.seat
                    height: wrap.seat
                    radius: wrap.seat / 2
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.03)
                    border { width: 1; color: Appearance.ink(0.12) }
                    // Its light follows the rim (a straight edge light read as the top cut off): drawn on the dial
                }

                // ═══════ The dial ═══════
                Item {
                    id: dial
                    anchors.centerIn: parent
                    width: wrap.seat
                    height: wrap.seat
                    readonly property real ringR: 80
                    readonly property real stroke: 9
                    function ang(h) { return h / 24 * Math.PI * 2 + Math.PI / 2; } // Midnight at the bottom, noon at the top
                    Canvas {
                        anchors.fill: parent
                        // Redrawn each minute, when the sun's times arrive, and when the colours change
                        readonly property var paintKey: [root.nowMs, root.riseH, root.setH, root.accent, Appearance.colors.colInk]
                        onPaintKeyChanged: requestPaint()
                        onPaint: {
                            const c = getContext("2d");
                            c.reset();
                            const cx = width / 2, cy = height / 2, r = dial.ringR, s = dial.stroke;
                            const glow = c.createRadialGradient(cx, cy, r * 0.2, cx, cy, width / 2);
                            glow.addColorStop(0, root.tint(root.night ? 0.1 : 0.16));
                            glow.addColorStop(0.75, root.tint(0.04));
                            glow.addColorStop(1, root.tint(0));
                            c.beginPath(); c.arc(cx, cy, width / 2, 0, Math.PI * 2); c.fillStyle = glow; c.fill();
                            const rim = c.createLinearGradient(0, 0, width, 0); // The seat's light, round its top, brightest in the middle
                            rim.addColorStop(0.2, Qt.rgba(1, 1, 1, 0)); rim.addColorStop(0.5, Qt.rgba(1, 1, 1, 0.35)); rim.addColorStop(0.8, Qt.rgba(1, 1, 1, 0));
                            c.beginPath(); c.arc(cx, cy, width / 2 - 1.5, Math.PI * 1.2, Math.PI * 1.8);
                            c.strokeStyle = rim; c.lineWidth = 1; c.lineCap = "butt"; c.stroke();
                            c.lineCap = "round";
                            c.beginPath(); c.arc(cx, cy, r, 0, Math.PI * 2);
                            c.strokeStyle = Appearance.ink(0.07); c.lineWidth = s; c.stroke();
                            // By day the daylight, by night the night (before sunrise, since the evening before)
                            const before = root.nowH < root.riseH;
                            const from = !root.night ? root.riseH : before ? root.setH - 24 : root.setH;
                            const to = !root.night ? root.setH : before ? root.riseH : root.riseH + 24;
                            const nowAt = root.nowH;
                            c.beginPath(); c.arc(cx, cy, r, dial.ang(from), dial.ang(to));
                            c.strokeStyle = root.tint(0.28); c.lineWidth = s; c.stroke();
                            c.beginPath(); c.arc(cx, cy, r, dial.ang(from), dial.ang(nowAt));
                            c.strokeStyle = root.tint(0.22); c.lineWidth = s * 2.2; c.stroke(); // Its glow
                            c.beginPath(); c.arc(cx, cy, r, dial.ang(from), dial.ang(nowAt));
                            c.strokeStyle = root.accent; c.lineWidth = s; c.stroke();
                            for (const h of [root.riseH, root.setH]) { // Sunrise and sunset, notches across the ring
                                const t = dial.ang(h), n = s / 2 + 3;
                                c.beginPath();
                                c.moveTo(cx + (r - n) * Math.cos(t), cy + (r - n) * Math.sin(t));
                                c.lineTo(cx + (r + n) * Math.cos(t), cy + (r + n) * Math.sin(t));
                                c.strokeStyle = Appearance.ink(0.75); c.lineWidth = 2.5; c.stroke();
                            }
                            for (let h = 0; h < 24; h++) { // Hour dots, bigger every six
                                const t = dial.ang(h), big = h % 6 === 0;
                                c.beginPath(); c.arc(cx + (r - s - 5) * Math.cos(t), cy + (r - s - 5) * Math.sin(t), big ? 1.8 : 1, 0, Math.PI * 2);
                                c.fillStyle = Appearance.ink(big ? 0.45 : 0.18); c.fill();
                            }
                            const t = dial.ang(nowAt); // Now
                            c.beginPath(); c.arc(cx + r * Math.cos(t), cy + r * Math.sin(t), s * 0.8, 0, Math.PI * 2);
                            c.fillStyle = Appearance.colors.colInk; c.fill();
                            c.beginPath(); c.arc(cx + r * Math.cos(t), cy + r * Math.sin(t), s * 0.4, 0, Math.PI * 2);
                            c.fillStyle = root.accent; c.fill();
                        }
                    }
                    Column {
                        anchors.centerIn: parent
                        spacing: 0
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 4
                            bottomPadding: 2
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.night ? "dark_mode" : "light_mode"
                                iconSize: 13
                                fill: 1
                                color: root.accent
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.greeting
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: Font.Medium
                                color: root.accent
                            }
                        }
                        RowLayout {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 3
                            StyledText {
                                text: DateTime.timeNoAmPm // AM/PM goes beside it, small
                                font.family: Appearance.font.family.expressive
                                font.pixelSize: 40
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                visible: text !== ""
                                Layout.alignment: Qt.AlignBottom
                                Layout.bottomMargin: 8
                                text: DateTime.amPm
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.locale().toString(root.now, DateTime.monthFirst ? "dddd, MMM d" : "dddd, d MMM")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtextGlass
                        }
                        Row { // What's coming
                            visible: root.weatherOn && root.nextLine !== ""
                            anchors.horizontalCenter: parent.horizontalCenter
                            topPadding: 4
                            spacing: 4
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.nextIcon
                                iconSize: 13
                                color: root.accent
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.nextLine
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: Font.DemiBold
                                color: root.accent
                            }
                        }
                    }
                }
            }

            // ═══════ The next twelve hours, one strip ═══════
            BarSegment {
                id: strip
                visible: root.weatherOn && root.hours.length > 0
                Layout.fillWidth: true
                implicitHeight: 104
                roundStart: true
                roundEnd: true
                cap: 16
                readonly property real colW: (width - 16) / Math.max(1, root.hours.length)
                function colX(i) { return 8 + i * colW; }
                Rectangle { // Now, the only hour lit
                    x: strip.colX(0)
                    y: 6
                    width: strip.colW
                    height: strip.height - 12
                    radius: 12
                    color: root.tint(0.26)
                    border { width: 1; color: root.tint(0.5) }
                }
                Repeater {
                    model: root.hours
                    Item { // One hour: its time, its sky and its rain chance
                        id: hourCol
                        required property var modelData
                        required property int index
                        readonly property bool tomorrow: index > 0 && modelData.time.getHours() === 0
                        x: strip.colX(index)
                        width: strip.colW
                        height: strip.height
                        Rectangle { // Rain or snow likely: a capsule at its foot, filled to the chance
                            visible: hourCol.modelData.pop >= 30 && hourCol.index > 0
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
                            width: parent.width - 10
                            height: 4
                            radius: 2
                            color: Appearance.ink(0.08)
                            Rectangle {
                                width: parent.width * hourCol.modelData.pop / 100
                                height: parent.height
                                radius: 2
                                color: Appearance.colors.colTertiary
                            }
                        }
                        Rectangle { // Midnight: a fine line before tomorrow's first hour
                            visible: hourCol.tomorrow
                            x: -0.5
                            y: 10
                            width: 1
                            height: parent.height - 20
                            color: Appearance.ink(0.16)
                        }
                        Column {
                            width: parent.width
                            y: 9
                            spacing: 2
                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: hourCol.index === 0 ? Translation.tr("Now") : hourCol.tomorrow ? Qt.locale().toString(hourCol.modelData.time, "ddd") : root.hourLabel(hourCol.modelData.time)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                font.weight: hourCol.index === 0 || hourCol.tomorrow ? Font.DemiBold : Font.Normal
                                color: hourCol.index === 0 ? Appearance.colors.colOnLayer0 : hourCol.tomorrow ? root.accent : Appearance.colors.colSubtextGlass
                            }
                            MaterialSymbol {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: hourCol.modelData.icon
                                iconSize: 15
                                fill: 1
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: hourCol.modelData.pop >= 30 ? hourCol.modelData.pop + "%" : " "
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: Appearance.colors.colTertiary
                            }
                        }
                    }
                }
                Canvas { // The temperatures as a lit line with a soft fill under it
                    id: graph
                    anchors.fill: parent
                    readonly property var temps: root.hours.map(h => root.degrees(h.temp))
                    readonly property real lo: Math.min(...temps)
                    readonly property real hi: Math.max(...temps)
                    readonly property real gTop: 62
                    readonly property real gBottom: strip.height - 18 // Above the rain capsules
                    function xAt(i) { return strip.colX(i) + strip.colW / 2; }
                    function yAt(t) { return hi === lo ? (gTop + gBottom) / 2 : gBottom - (t - lo) / (hi - lo) * (gBottom - gTop); }
                    readonly property var paintKey: [temps, width, root.accent, Appearance.colors.colInk]
                    onPaintKeyChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d");
                        c.reset();
                        if (temps.length < 2) return;
                        const a = root.accent;
                        const trace = () => temps.forEach((t, i) => i === 0 ? c.moveTo(xAt(i), yAt(t)) : c.lineTo(xAt(i), yAt(t)));
                        c.beginPath(); trace();
                        c.lineTo(xAt(temps.length - 1), gBottom + 8); c.lineTo(xAt(0), gBottom + 8); c.closePath();
                        const fill = c.createLinearGradient(0, gTop, 0, gBottom + 8);
                        fill.addColorStop(0, root.tint(0.22)); fill.addColorStop(1, root.tint(0));
                        c.fillStyle = fill; c.fill();
                        c.beginPath(); trace();
                        c.strokeStyle = a; c.lineWidth = 2; c.lineJoin = "round"; c.stroke();
                        temps.forEach((t, i) => {
                            c.beginPath(); c.arc(xAt(i), yAt(t), i === 0 ? 3.5 : 2.5, 0, Math.PI * 2);
                            c.fillStyle = i === 0 ? Appearance.colors.colInk : a; c.fill();
                        });
                    }
                }
                Repeater { // The numbers, only where they change
                    model: root.hours
                    StyledText {
                        required property var modelData
                        required property int index
                        readonly property int t: root.degrees(modelData.temp)
                        visible: index === 0 || t !== root.degrees(root.hours[index - 1].temp)
                        x: graph.xAt(index) - width / 2
                        y: graph.yAt(t) - height - 2
                        text: t + "°"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }

            // ═══════ Wind, humidity, feels like, and rain/snow or UV: joined segments ═══════
            RowLayout {
                visible: root.weatherOn
                Layout.fillWidth: true
                spacing: 3
                Repeater {
                    model: root.facts
                    BarSegment {
                        id: fact
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1 // Four equal parts
                        implicitHeight: 38
                        roundStart: index === 0
                        roundEnd: index === root.facts.length - 1
                        cap: 16
                        Column {
                            anchors.centerIn: parent
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 4
                                MaterialSymbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: fact.modelData.icon
                                    iconSize: 14
                                    fill: 1
                                    rotation: fact.modelData.turn ?? 0
                                    color: fact.modelData.warning ? Appearance.colors.colError : root.accent
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: fact.modelData.value
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: Font.DemiBold
                                    color: fact.modelData.warning ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                                }
                            }
                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: fact.modelData.name
                                font.pixelSize: 11
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                }
            }

            // ═══════ Coming up: one-line rows in one piece, the next lit ═══════
            BarSegment {
                visible: root.showEvents && CalendarService.setUp && CalendarService.loadedOnce
                Layout.fillWidth: true
                implicitHeight: rows.implicitHeight + 8
                roundStart: true
                roundEnd: true
                cap: 16
                Column {
                    id: rows
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                    Repeater {
                        model: root.upcoming.length > 0 ? root.upcoming : [null]
                        Item {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property var event: modelData
                            readonly property bool lit: index === 0 && event !== null
                            readonly property string until: event ? root.untilWords(event) : ""
                            readonly property color tone: event ? event.colour : root.accent
                            width: parent.width
                            height: 36
                            Rectangle { // The next one lit, the others light up on hover
                                anchors.fill: parent
                                visible: row.lit || area.containsMouse
                                radius: 13
                                color: row.lit ? ColorUtils.transparentize(row.tone, Appearance.m3colors.darkmode ? 0.8 : 0.86) : Appearance.ink(0.06)
                                border { width: row.lit ? 1 : 0; color: ColorUtils.transparentize(row.tone, 0.55) }
                            }
                            Rectangle { // A hairline between rows (none against the lit one)
                                visible: row.index > 1
                                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14; rightMargin: 14 }
                                height: 1
                                color: Appearance.ink(0.08)
                            }
                            MouseArea { // Opens the calendar, on its day
                                id: area
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (row.event) CalendarService.openOn(new Date(row.event.first));
                                    else GlobalStates.calendarOpen = true;
                                }
                            }
                            Rectangle { // Its calendar's colour
                                visible: row.event !== null
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8
                                height: 8
                                radius: 4
                                color: row.tone
                            }
                            MaterialSymbol {
                                visible: row.event === null
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: "calendar_month"
                                iconSize: 16
                                color: root.accent
                            }
                            Row {
                                x: 28
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - x - (untilChip.visible ? untilChip.width + 16 : 10)
                                spacing: 8
                                StyledText {
                                    id: rowTitle
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, parent.width * 0.55)
                                    elide: Text.ElideRight
                                    text: row.event ? (row.event.label ?? row.event.title) : Translation.tr("Nothing coming up this week")
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: row.lit ? Font.DemiBold : Font.Medium
                                    color: Appearance.colors.colOnLayer0
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - rowTitle.width - parent.spacing
                                    elide: Text.ElideRight
                                    text: row.event ? root.eventWhen(row.event) + (row.event.place ? " · " + row.event.place : "") : Translation.tr("Open the calendar")
                                    font.pixelSize: 11
                                    color: Appearance.colors.colSubtextGlass
                                }
                            }
                            Rectangle { // How long until (the next one's in the accent)
                                id: untilChip
                                visible: row.until !== ""
                                anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                                width: untilText.implicitWidth + 14
                                height: 22
                                radius: 11
                                color: row.lit ? root.accent : Appearance.ink(0.1)
                                StyledText {
                                    id: untilText
                                    anchors.centerIn: parent
                                    text: row.until
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: row.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                                }
                            }
                        }
                    }
                }
            }
            // ═══════ Countdowns: the events pinned in the calendar, capsules ═══════
            Flow {
                visible: root.showEvents && CalendarService.countdowns.length > 0
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: CalendarService.countdowns.slice(0, 4)
                    Rectangle {
                        id: countdown
                        required property var modelData
                        width: Math.min(countdownRow.implicitWidth + 24, parent.width)
                        height: 30
                        radius: 15
                        color: countdownArea.containsMouse ? Appearance.ink(0.1) : Appearance.ink(0.07)
                        border { width: 1; color: Appearance.ink(0.1) }
                        Row {
                            id: countdownRow
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "hourglass_top"
                                iconSize: 15
                                color: countdown.modelData.colour
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 220)
                                elide: Text.ElideRight
                                text: countdown.modelData.title
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: CalendarService.countdownText(countdown.modelData)
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                        MouseArea {
                            id: countdownArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: CalendarService.openOn(new Date(countdown.modelData.day))
                        }
                    }
                }
            }
        }
    }

    // A side of the bar beside the dial: a disc, a big value, a caption and a bar with its ends named, now on it
    component SideStack: ColumnLayout {
        id: side
        property bool lit: false
        property string glyph
        property string value
        property string suffix: ""
        property string caption
        property real textWidth: 120 // What shows of its half beside the dial
        property bool showBar: true
        property string lo
        property string hi
        property real at: -1 // Where now is along the bar (0–1), or none
        spacing: 2
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 26
            implicitHeight: 26
            radius: 13
            color: side.lit ? root.accent : Appearance.ink(0.12)
            MaterialSymbol {
                anchors.centerIn: parent
                text: side.glyph
                iconSize: 16
                fill: 1
                color: side.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 2
            spacing: 3
            StyledText {
                text: side.value
                font.pixelSize: 26
                font.family: Appearance.font.family.numbers
                font.variableAxes: Appearance.font.variableAxes.numbersLight
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                visible: side.suffix !== ""
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 5
                text: side.suffix
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtextGlass
            }
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: side.textWidth
            elide: Text.ElideRight
            text: side.caption
            font.pixelSize: Appearance.font.pixelSize.smallest
            fontSizeMode: Text.HorizontalFit // A long time left ("sunset in 2 h 40 min") a touch smaller, not cut off
            minimumPixelSize: 10
            font.weight: Font.DemiBold
            color: side.lit ? root.accent : Appearance.colors.colOnLayer0
        }
        Item {
            visible: side.showBar
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 5
            implicitWidth: 88
            implicitHeight: 20
            StyledText {
                anchors { left: parent.left; top: parent.top }
                text: side.lo
                font.pixelSize: 11
                color: Appearance.colors.colSubtextGlass
            }
            StyledText {
                anchors { right: parent.right; top: parent.top }
                text: side.hi
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            Rectangle {
                id: track
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 5
                radius: 2.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: root.tint(0.3) }
                    GradientStop { position: 1; color: root.accent }
                }
            }
            Rectangle {
                visible: side.at >= 0
                x: track.width * Math.max(0, Math.min(1, side.at)) - width / 2
                anchors.verticalCenter: track.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: Appearance.colors.colInk
                border { width: 2; color: Appearance.colors.colLayer0 }
            }
        }
    }
}
