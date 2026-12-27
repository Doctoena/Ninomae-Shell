import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

// The clock drawer's dial, in its round seat: a whole day, midnight at the bottom and noon at the top. By day the
// daylight lit and the part gone solid, by night the night since sunset; sunrise and sunset as notches, now as a dot, the
// events of the next 24 hours along the outside. Inside, the greeting, the time, the date and what's coming (the first
// rain or snow). Pointing at the ring, or dragging round it, chooses an hour of those 24 (root.clock.pointed): a knob sits on
// it and the middle says when it is. A click there opens what's on then. `clock`: the drawer (ClockWidgetTooltip)
Item {
    id: root
    required property var clock
    readonly property real ringR: 80
    readonly property real stroke: 9
    function ang(h) { return h / 24 * Math.PI * 2 + Math.PI / 2; } // Midnight at the bottom, noon at the top
    width: 196
    height: 196

    Rectangle { // The seat: a disc of the drawer's own dark, cut into the bar
        anchors.fill: parent
        radius: width / 2
        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.03)
        border { width: 1; color: Appearance.ink(0.12) }
        // Its light follows the rim (a straight edge light read as the top cut off): drawn below
    }
    Canvas {
        anchors.fill: parent
        readonly property var arcs: root.clock.arcsBetween(root.clock.nowMs, root.clock.nowMs + 86400000)
        // Redrawn each minute, when the sun's times arrive, and when the colours change
        readonly property var paintKey: [root.clock.nowMs, root.clock.riseH, root.clock.setH, root.clock.accent, Appearance.colors.colInk, arcs]
        onPaintKeyChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            const cx = width / 2, cy = height / 2, r = root.ringR, s = root.stroke;
            const glow = c.createRadialGradient(cx, cy, r * 0.2, cx, cy, width / 2);
            glow.addColorStop(0, root.clock.tint(root.clock.night ? 0.1 : 0.16));
            glow.addColorStop(0.75, root.clock.tint(0.04));
            glow.addColorStop(1, root.clock.tint(0));
            c.beginPath(); c.arc(cx, cy, width / 2, 0, Math.PI * 2); c.fillStyle = glow; c.fill();
            const rim = c.createLinearGradient(0, 0, width, 0); // The seat's light, round its top, brightest in the middle
            rim.addColorStop(0.2, Qt.rgba(1, 1, 1, 0)); rim.addColorStop(0.5, Qt.rgba(1, 1, 1, 0.35)); rim.addColorStop(0.8, Qt.rgba(1, 1, 1, 0));
            c.beginPath(); c.arc(cx, cy, width / 2 - 1.5, Math.PI * 1.2, Math.PI * 1.8);
            c.strokeStyle = rim; c.lineWidth = 1; c.lineCap = "butt"; c.stroke();
            c.lineCap = "round";
            c.beginPath(); c.arc(cx, cy, r, 0, Math.PI * 2);
            c.strokeStyle = Appearance.ink(0.07); c.lineWidth = s; c.stroke();
            // By day the daylight, by night the night (before sunrise, since the evening before)
            const before = root.clock.nowH < root.clock.riseH;
            const from = !root.clock.night ? root.clock.riseH : before ? root.clock.setH - 24 : root.clock.setH;
            const to = !root.clock.night ? root.clock.setH : before ? root.clock.riseH : root.clock.riseH + 24;
            const nowAt = root.clock.nowH;
            c.beginPath(); c.arc(cx, cy, r, root.ang(from), root.ang(to));
            c.strokeStyle = root.clock.tint(0.28); c.lineWidth = s; c.stroke();
            c.beginPath(); c.arc(cx, cy, r, root.ang(from), root.ang(nowAt));
            c.strokeStyle = root.clock.tint(0.22); c.lineWidth = s * 2.2; c.stroke(); // Its glow
            c.beginPath(); c.arc(cx, cy, r, root.ang(from), root.ang(nowAt));
            c.strokeStyle = root.clock.accent; c.lineWidth = s; c.stroke();
            for (const h of [root.clock.riseH, root.clock.setH]) { // Sunrise and sunset, notches across the ring
                const t = root.ang(h), n = s / 2 + 3;
                c.beginPath();
                c.moveTo(cx + (r - n) * Math.cos(t), cy + (r - n) * Math.sin(t));
                c.lineTo(cx + (r + n) * Math.cos(t), cy + (r + n) * Math.sin(t));
                c.strokeStyle = Appearance.ink(0.75); c.lineWidth = 2.5; c.stroke();
            }
            for (let h = 0; h < 24; h++) { // Hour dots, bigger every six
                const t = root.ang(h), big = h % 6 === 0;
                c.beginPath(); c.arc(cx + (r - s - 5) * Math.cos(t), cy + (r - s - 5) * Math.sin(t), big ? 1.8 : 1, 0, Math.PI * 2);
                c.fillStyle = Appearance.ink(big ? 0.45 : 0.18); c.fill();
            }
            for (const a of arcs) { // What's on in the next 24 hours, outside the ring in its calendar's colour
                c.beginPath(); c.arc(cx, cy, r + 11, root.ang(a.from), root.ang(a.to));
                c.strokeStyle = a.colour; c.lineWidth = 4; c.stroke();
            }
            const t = root.ang(nowAt); // Now
            c.beginPath(); c.arc(cx + r * Math.cos(t), cy + r * Math.sin(t), s * 0.8, 0, Math.PI * 2);
            c.fillStyle = Appearance.colors.colInk; c.fill();
            c.beginPath(); c.arc(cx + r * Math.cos(t), cy + r * Math.sin(t), s * 0.4, 0, Math.PI * 2);
            c.fillStyle = root.clock.accent; c.fill();
        }
    }
    Item { // The hour pointed at: a knob on the ring
        anchors.centerIn: parent
        opacity: root.clock.pointedTime ? 1 : 0
        visible: opacity > 0
        rotation: turn
        property real turn: 0
        readonly property real hour: root.clock.pointedTime ? root.clock.hoursOf(root.clock.pointedTime) : root.clock.nowH
        onHourChanged: turn = root.ang(hour) * 180 / Math.PI
        Component.onCompleted: turn = root.ang(hour) * 180 / Math.PI
        Behavior on rotation { RotationAnimation { duration: Appearance.durations.quick; direction: RotationAnimation.Shortest; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Rectangle {
            x: root.ringR - 9
            y: -9
            width: 18
            height: 18
            radius: 9
            color: root.clock.accent
            Rectangle {
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: Appearance.colors.colLayer0
            }
        }
    }

    Column {
        visible: !root.clock.pointedTime
        anchors.centerIn: parent
        spacing: 0
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 4
            bottomPadding: 2
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: root.clock.night ? "dark_mode" : "light_mode"
                iconSize: 13
                fill: 1
                color: root.clock.accent
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.clock.greeting
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.weight: Font.Medium
                color: root.clock.accent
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
            text: Qt.locale().toString(root.clock.now, DateTime.monthFirst ? "dddd, MMM d" : "dddd, d MMM")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
        Row { // What's coming
            visible: root.clock.weatherOn && root.clock.nextLine !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 4
            spacing: 4
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: root.clock.nextIcon
                iconSize: 13
                color: root.clock.accent
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.clock.nextLine
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.weight: Font.DemiBold
                color: root.clock.accent
            }
        }
    }
    Column { // The hour pointed at
        visible: !!root.clock.pointedTime
        anchors.centerIn: parent
        spacing: 1
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.clock.pointedTime ? Translation.tr("In %1").arg(root.clock.duration(root.clock.pointedTime.getTime() - root.clock.nowMs)) : ""
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.weight: Font.Medium
            color: root.clock.accent
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.clock.pointedTime ? Qt.locale().toString(root.clock.pointedTime, DateTime.is12Hour ? "h AP" : "HH:mm") : ""
            font.family: Appearance.font.family.expressive
            font.pixelSize: 36
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.clock.pointedTime ? Qt.locale().toString(root.clock.pointedTime, DateTime.monthFirst ? "dddd, MMM d" : "dddd, d MMM") : ""
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        readonly property real reach: Math.hypot(mouseX - width / 2, mouseY - height / 2)
        readonly property bool onRing: reach > root.ringR - 20 && reach <= width / 2
        cursorShape: root.clock.pointedEvent ? Qt.PointingHandCursor : Qt.ArrowCursor
        function follow() {
            if (!pressed && !onRing) { root.clock.dialPointed = -1; return; }
            const h = Math.round((Math.atan2(mouseY - height / 2, mouseX - width / 2) - Math.PI / 2) / (Math.PI * 2) * 24);
            const ahead = ((h - root.clock.currentHour) % 24 + 24) % 24;
            root.clock.dialPointed = ahead > 0 ? ahead : -1; // This hour: now
        }
        onPositionChanged: follow()
        onPressed: follow()
        onClicked: if (root.clock.pointedEvent) root.clock.openEvent(root.clock.pointedEvent)
        onReleased: if (!containsMouse) root.clock.dialPointed = -1
        onExited: if (!pressed) root.clock.dialPointed = -1
    }
}
