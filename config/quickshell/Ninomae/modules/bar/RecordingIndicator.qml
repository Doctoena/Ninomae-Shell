pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick

// The screen recorder on the bar (services/ScreenRecorder.qml), on a segment lit in red (BarContent): the count before
// it starts (a click cancels), then a live dot, the time, the sound's level line, Pause and Stop. Saved, a tick pops in
// with "Saved · 1:12" in the accent for a moment, then the capsule fades and closes up. The notification (Play, Trim,
// Show in folder) is the service's
MouseArea {
    id: root
    readonly property string phase: ScreenRecorder.state
    readonly property real fullWidth: row.implicitWidth + 4 + 8
    property bool closing: false
    implicitWidth: closing ? 0 : fullWidth
    implicitHeight: 36 // As every part of the bar
    clip: true
    opacity: closing ? 0 : 1
    Behavior on implicitWidth { // Only into Saved and closing: not while the time ticks
        enabled: root.phase === "saved"
        NumberAnimation { duration: 380; easing.type: Easing.InOutCubic }
    }
    Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.InQuad } }
    hoverEnabled: true
    cursorShape: root.phase === "counting" ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: if (phase === "counting") ScreenRecorder.cancel()
    Timer { // Saved: a moment to read it, then it closes
        running: root.phase === "saved" && !root.closing
        interval: 1600
        onTriggered: root.closing = true
    }
    Timer { // Closed up: done with it
        running: root.closing
        interval: 400
        onTriggered: { ScreenRecorder.dismiss(); root.closing = false; }
    }

    HoverLine { shown: root.containsMouse && root.phase === "counting"; capsule: true }

    component Disc: RippleButton { // A round button on the capsule: Pause and Stop drawn (exactly centred), Play from the icon font
        id: disc
        property string symbol // "pause", "stop" or "play_arrow"
        property bool solid: false
        implicitWidth: 22
        implicitHeight: 22
        buttonRadius: 11
        padding: 0
        horizontalPadding: 0
        colBackground: solid ? Appearance.colors.colError : Appearance.ink(0.08)
        colBackgroundHover: solid ? ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colOnError, 0.88) : Appearance.ink(0.15)
        readonly property color ink: solid ? Appearance.colors.colOnError : Appearance.colors.colOnLayer0
        contentItem: Item {
            Rectangle { // Stop: a rounded square
                visible: disc.symbol === "stop"
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 1.5
                color: disc.ink
            }
            Row { // Pause: two bars
                visible: disc.symbol === "pause"
                anchors.centerIn: parent
                spacing: 3
                Repeater {
                    model: 2
                    Rectangle { width: 2.5; height: 9; radius: 1.25; color: disc.ink }
                }
            }
            MaterialSymbol {
                visible: disc.symbol === "play_arrow"
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "play_arrow"
                iconSize: 15
                fill: 1
                color: disc.ink
            }
        }
    }

    Row {
        id: row
        x: 4 // The disc concentric with the segment's round end
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7

        // Counting: the number in a red disc
        Rectangle {
            visible: root.phase === "counting"
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 11
            color: Appearance.colors.colError
            Rectangle { // Starting (the count done, the recorder not yet): a dot
                visible: ScreenRecorder.count === 0
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: Appearance.colors.colOnError
            }
            StyledText {
                anchors.centerIn: parent
                text: ScreenRecorder.count > 0 ? ScreenRecorder.count : ""
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.Bold
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colOnError
            }
        }
        StyledText {
            visible: root.phase === "counting"
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: 6
            text: ScreenRecorder.count > 0 ? Translation.tr("Recording soon") : Translation.tr("Starting")
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }

        // Recording: a live dot (a pause sign while paused), the time, the level line or "Paused", Pause, Stop
        Item {
            visible: root.phase === "recording"
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            Rectangle { // A soft ring round the dot
                anchors.centerIn: parent
                width: 22
                height: 22
                radius: 11
                color: ColorUtils.transparentize(Appearance.colors.colError, ScreenRecorder.paused ? 0.88 : 0.78)
            }
            Rectangle { // The dot, dimming briefly with each second (only as the second turns, no steady animation)
                visible: !ScreenRecorder.paused
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: Appearance.colors.colError
                opacity: ScreenRecorder.seconds % 2 === 0 ? 1 : 0.45
                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutQuad } }
            }
            Row { // Paused: two bars in red
                visible: ScreenRecorder.paused
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: 2
                    Rectangle { width: 2.5; height: 8; radius: 1.25; color: Appearance.colors.colError }
                }
            }
        }
        StyledText {
            visible: root.phase === "recording"
            anchors.verticalCenter: parent.verticalCenter
            text: ScreenRecorder.clock(ScreenRecorder.seconds)
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.Bold
            font.family: Appearance.font.family.numbers
            font.features: { "tnum": 1 }
            color: ScreenRecorder.paused ? Appearance.colors.colSubtextGlass : Appearance.colors.colOnLayer0
        }
        Row { // The sound's level line: the last moments, older ones fainter, the newest on the right
            id: levelLine
            visible: root.phase === "recording" && !ScreenRecorder.paused && Config.options.recorder.sound !== "none"
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
                model: 8 // Fixed bars that read their value, not rebuilt with each new level
                Rectangle {
                    required property int index
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 4 + (ScreenRecorder.levels[index] ?? 0) * 10
                    radius: 1.5
                    color: Appearance.colors.colError
                    opacity: 0.35 + 0.65 * index / 7
                }
            }
        }
        StyledText {
            visible: root.phase === "recording" && ScreenRecorder.paused
            anchors.verticalCenter: parent.verticalCenter
            text: Translation.tr("Paused")
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colError
        }
        Row {
            visible: root.phase === "recording"
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Disc {
                symbol: ScreenRecorder.paused ? "play_arrow" : "pause"
                onClicked: ScreenRecorder.togglePause()
                StyledToolTip { text: ScreenRecorder.paused ? Translation.tr("Go on") : Translation.tr("Pause") }
            }
            Disc {
                symbol: "stop"
                solid: true
                onClicked: ScreenRecorder.stop()
                StyledToolTip { text: Translation.tr("Stop and save") }
            }
        }

        // Saved: a tick that pops in, "Saved · 1:12"
        Rectangle {
            visible: root.phase === "saved"
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 11
            color: Appearance.colors.colPrimary
            scale: visible ? 1 : 0.4
            Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2 } }
            MaterialSymbol { anchors.centerIn: parent; text: "check"; iconSize: 14; color: Appearance.colors.colOnPrimary }
        }
        StyledText {
            visible: root.phase === "saved"
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: 6
            text: Translation.tr("Saved · %1").arg(ScreenRecorder.clock(ScreenRecorder.saved?.seconds ?? 0))
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
    }
}
