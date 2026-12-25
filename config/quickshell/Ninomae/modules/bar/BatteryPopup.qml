import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
// The bar battery's drawer, in one well:
// - A glass capsule filled to the charge, brightest at its leading edge: the state's icon and the percentage on the
//   fill, quarter marks on the empty part, and a seat at the far end with the time left or to full and the clock time
//   it lands on
// - The state lit beside the last 12 hours: its disc, the watts and for how long. The graph washes the plugged-in
//   stretches, now as a dot, and under it the same hours as joined blocks, on battery or plugged in
// - What's known as joined pieces: health with a little bar (when the firmware reports it), voltage, the chemistry
BarDrawerPopup {
    id: root
    // Unix seconds in whole minutes: with second precision (lock screen) the graph doesn't redraw each second
    readonly property real now: Math.floor(DateTime.clock.date.getTime() / 60000) * 60
    readonly property real span: Battery.historySpan
    readonly property bool low: Battery.isLowAndUnplugged
    readonly property color accent: low ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color inkOnAccent: low ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    readonly property string stateText: {
        if (Battery.isFullyCharged) return Translation.tr("Full");
        if (Battery.isCharging) return Translation.tr("Charging");
        if (Battery.isPluggedIn) return Translation.tr("Not charging");
        return Translation.tr("On battery");
    }
    readonly property string stateIcon: {
        if (Battery.isFullyCharged) return "check";
        if (Battery.isCharging) return "bolt";
        if (Battery.isPluggedIn) return "power";
        return low ? "battery_alert" : "battery_std";
    }
    readonly property string techShort: {
        const tech = Battery.technology.toLowerCase();
        if (tech.includes("lithium-ion")) return "Li-ion";
        if (tech.includes("lithium-polymer")) return "Li-Po";
        return Battery.technology;
    }
    // The time left or to full, "1h 4m", and the clock time it lands on; none when full or unknown
    readonly property real timeSeconds: Battery.isFullyCharged ? 0 : Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty
    readonly property string timeFigure: timeSeconds > 0 ? Battery.formatTime(timeSeconds) : ""
    readonly property string landsAt: {
        if (timeSeconds <= 0) return "";
        const at = Qt.locale().toString(new Date((root.now + timeSeconds) * 1000), DateTime.is12Hour ? "h:mm AP" : "HH:mm");
        return (Battery.isCharging ? Translation.tr("full at %1") : Translation.tr("empty at %1")).arg(at);
    }
    readonly property string sinceText: {
        if (!(Battery.pluggedSince > 0)) return "";
        const elapsed = root.now - Battery.pluggedSince;
        return elapsed < 60 ? Translation.tr("just now") : Translation.tr("for %1").arg(Battery.formatTime(elapsed));
    }
    // The span as blocks, [{ a, b, on }] in unix seconds: from the log's changes, then the live state (the log lags by
    // minutes). Where the log starts inside the span, the blocks start with it
    readonly property var spans: {
        const from = root.now - root.span;
        const changes = Battery.historyChanges.filter(c => c.t > from && c.t < root.now);
        let state = Battery.historyStartPlugged;
        const last = changes.length ? changes[changes.length - 1].plugged : state;
        if (last !== null && last !== Battery.isPluggedIn)
            changes.push({ t: Math.max(from, Math.min(root.now, Battery.pluggedSince > 0 ? Battery.pluggedSince : root.now)), plugged: Battery.isPluggedIn });
        const out = [];
        let start = from;
        for (const c of changes) {
            if (state !== null && c.t > start) out.push({ a: start, b: c.t, on: state });
            start = Math.max(start, c.t);
            state = c.plugged;
        }
        if (state !== null && root.now > start) out.push({ a: start, b: root.now, on: state });
        return out.filter(s => s.b - s.a >= 60);
    }
    readonly property var facts: [
        { icon: "electric_meter", value: Battery.voltage > 0 ? Battery.voltage.toFixed(1) + " V" : "", name: Translation.tr("voltage") },
        { icon: "science", value: techShort, name: Translation.tr("cells") }
    ].filter(f => f.value !== "")

    Item { // Fixed-width wrapper: the drawer sizes itself from this (a layout ignores a set implicitWidth)
        implicitWidth: 340
        implicitHeight: well.implicitHeight + 6 // Bottom breathing room
        Item {
            id: well
            anchors { left: parent.left; right: parent.right; top: parent.top }
            implicitHeight: wellCol.implicitHeight + 24
            GlassWell {
                anchors.fill: parent
            }
            ColumnLayout {
                id: wellCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 10

                // ═══════ The charge: a capsule filled to it, the time in a seat at the far end ═══════
                BarSegment {
                    id: capsule
                    Layout.fillWidth: true
                    height: 58
                    roundStart: true
                    roundEnd: true
                    readonly property real seatWidth: seat.visible ? 96 : 0
                    // Wide enough for the icon and figure at any charge
                    readonly property real fillWidth: Math.max(figure.implicitWidth + figure.x + 18, (width - 2) * Math.min(1, Battery.percentage))
                    Repeater { // Quarter marks on the empty part, clear of the seat
                        model: [0.25, 0.5, 0.75]
                        Rectangle {
                            required property real modelData
                            visible: x > capsule.fillWidth + 6 && x < capsule.width - capsule.seatWidth - 6
                            x: capsule.width * modelData
                            anchors.verticalCenter: parent.verticalCenter
                            width: 1
                            height: capsule.height * 0.3
                            color: Appearance.ink(0.16)
                        }
                    }
                    Rectangle {
                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 1 }
                        width: capsule.fillWidth
                        radius: height / 2
                        Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: ColorUtils.transparentize(root.accent, 0.45) }
                            GradientStop { position: Math.max(0.5, 1 - 26 / Math.max(1, capsule.fillWidth)); color: ColorUtils.transparentize(root.accent, 0.05) }
                            GradientStop { position: 1; color: Qt.lighter(root.accent, 1.25) } // The leading edge
                        }
                    }
                    Row {
                        id: figure
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.stateIcon
                            iconSize: 21
                            fill: 1
                            color: root.inkOnAccent
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Battery.percent
                            font.family: Appearance.font.family.expressive
                            font.pixelSize: 30
                            font.weight: Font.DemiBold
                            color: root.inkOnAccent
                        }
                        StyledText {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            text: "%"
                            font.pixelSize: 13
                            color: root.inkOnAccent
                        }
                    }
                    Rectangle { // The seat: how long, and when
                        id: seat
                        visible: root.timeFigure !== ""
                        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 1 }
                        width: 96
                        radius: height / 2
                        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.45)
                        border { width: 1; color: Appearance.ink(0.1) }
                        Column {
                            anchors.centerIn: parent
                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.timeFigure
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.landsAt
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: root.accent
                            }
                        }
                    }
                }

                // ═══════ The state, lit, beside the last 12 hours: the graph over its blocks ═══════
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    BarSegment {
                        Layout.fillHeight: true
                        implicitWidth: 82
                        roundStart: true
                        cap: 18
                        lit: true
                        tone: root.accent
                        topRightRadius: 4
                        bottomRightRadius: 4
                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 8
                            spacing: 3
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 28
                                height: 28
                                radius: 14
                                color: root.accent
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: root.stateIcon
                                    iconSize: 17
                                    fill: 1
                                    color: root.inkOnAccent
                                }
                            }
                            StyledText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: root.stateText
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                visible: Battery.energyRate > 0.01
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: (Battery.isCharging ? "+" : "−") + Battery.energyRate.toFixed(1) + " W"
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: root.accent
                            }
                            StyledText {
                                visible: root.sinceText !== ""
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: root.sinceText
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                    ColumnLayout {
                        id: history
                        Layout.fillWidth: true
                        spacing: 3
                        // Graph, washes and blocks share one time axis; the graph is inset so the dot for now fits
                        readonly property real inset: 7
                        function xAt(t) {
                            return inset + (width - inset * 2) * Math.max(0, Math.min(1, (t - (root.now - root.span)) / root.span));
                        }
                        BarSegment {
                            Layout.fillWidth: true
                            height: 68
                            roundEnd: true
                            cap: 18
                            bottomRightRadius: 4
                            clip: true
                            Repeater { // Plugged in: washed
                                model: root.spans.filter(s => s.on)
                                Rectangle {
                                    required property var modelData
                                    x: modelData.a <= root.now - root.span ? 1 : history.xAt(modelData.a)
                                    width: (modelData.b >= root.now ? parent.width - 1 : history.xAt(modelData.b)) - x
                                    y: 1
                                    height: parent.height - 2
                                    color: ColorUtils.transparentize(root.accent, 0.92)
                                }
                            }
                            LineGraph {
                                id: graph
                                anchors { fill: parent; topMargin: 12; bottomMargin: 4; leftMargin: history.inset; rightMargin: history.inset }
                                guides: false
                                // The log plus a live point for now; the sample from before the span starts at the left edge
                                points: {
                                    const from = root.now - root.span;
                                    return Battery.history.concat([{ t: root.now, v: Battery.percentage }])
                                        .map(s => Qt.point(Math.max(0, (s.t - from) / root.span), s.v));
                                }
                                color: root.accent
                                emptyText: Translation.tr("No history yet")
                                Rectangle { // Now
                                    visible: graph.lineShown
                                    x: graph.width - width / 2
                                    y: 2 + (graph.height - 4) * (1 - Math.min(1, Battery.percentage)) - height / 2
                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: Appearance.colors.colInk
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: root.accent
                                    }
                                }
                            }
                            StyledText {
                                x: 12
                                y: 5
                                text: Translation.tr("%1h ago").arg(root.span / 3600)
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                        Item { // The same hours as blocks: on battery, plugged in
                            Layout.fillWidth: true
                            implicitHeight: 22
                            visible: root.spans.length > 0
                            Repeater {
                                model: root.spans
                                BarSegment {
                                    id: block
                                    required property var modelData
                                    required property int index
                                    readonly property bool first: index === 0
                                    readonly property bool last: index === root.spans.length - 1
                                    readonly property real from: first && modelData.a <= root.now - root.span ? 0 : history.xAt(modelData.a)
                                    readonly property real to: last ? history.width : history.xAt(modelData.b)
                                    x: from + (first ? 0 : 1.5)
                                    width: Math.max(0, to - from - (first ? 0 : 1.5) - (last ? 0 : 1.5))
                                    height: 22
                                    roundEnd: last
                                    cap: 11
                                    lit: modelData.on
                                    tone: root.accent
                                    readonly property string words: (modelData.on ? Translation.tr("Plugged in %1") : Translation.tr("On battery %1"))
                                        .arg(Battery.formatTime(modelData.b - modelData.a))
                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 4
                                        visible: block.width > 22
                                        MaterialSymbol {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: block.modelData.on ? "power" : "battery_std"
                                            iconSize: 13
                                            fill: 1
                                            color: block.modelData.on ? root.accent : Appearance.colors.colSubtextGlass
                                        }
                                        StyledText { // Just the icon when the block's too narrow for its words
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: block.width > implicitWidth + 30
                                            text: block.words
                                            font.pixelSize: Appearance.font.pixelSize.smallest
                                            color: Appearance.colors.colOnLayer0
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ═══════ Health as a little bar (when it's known), voltage, chemistry: joined ═══════
                RowLayout {
                    id: factsRow
                    visible: Battery.healthKnown || root.facts.length > 0
                    Layout.fillWidth: true
                    spacing: 3
                    readonly property int count: (Battery.healthKnown ? 1 : 0) + root.facts.length
                    BarSegment {
                        visible: Battery.healthKnown
                        Layout.fillWidth: true
                        Layout.preferredWidth: 2
                        height: 34
                        roundStart: true
                        roundEnd: factsRow.count === 1
                        cap: 18
                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                            spacing: 7
                            MaterialSymbol {
                                text: "monitor_heart"
                                iconSize: 16
                                fill: 1
                                color: root.accent
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Translation.tr("Health")
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colOnLayer0
                                    }
                                    StyledText {
                                        text: Battery.healthPercent.toFixed(0) + "%"
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        font.weight: Font.DemiBold
                                        color: Appearance.colors.colOnLayer0
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 3
                                    radius: 1.5
                                    color: Appearance.ink(0.1)
                                    Rectangle {
                                        width: parent.width * Math.min(1, Battery.healthPercent / 100)
                                        height: parent.height
                                        radius: 2
                                        color: root.accent
                                    }
                                }
                            }
                        }
                    }
                    Repeater {
                        model: root.facts
                        BarSegment {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            height: 34
                            roundStart: index === 0 && !Battery.healthKnown
                            roundEnd: index === root.facts.length - 1
                            cap: 18
                            Row {
                                anchors.centerIn: parent
                                spacing: 7
                                MaterialSymbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.icon
                                    iconSize: 16
                                    fill: 1
                                    color: root.accent
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    StyledText {
                                        text: modelData.value
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        font.weight: Font.DemiBold
                                        color: Appearance.colors.colOnLayer0
                                    }
                                    StyledText {
                                        text: modelData.name
                                        font.pixelSize: Appearance.font.pixelSize.smallest
                                        color: Appearance.colors.colSubtextGlass
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
