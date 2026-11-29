import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
// A power menu action: a big tile (a round card: icon on a round + label, its key as a chip in the corner) or, with
// `compact`, a piece of the glass strip under the tiles (the menu sets its corners).
// Hover or keyboard focus, as the rest of the shell shows "active" (M1): the tile is a lit capsule, its round solid,
// its name white; lit in the error red for the ones that end the session, whose round is red at rest too (M1a).
// While `countdown` > 0 the action is about to run: a tile shows the seconds in its badge with a ring running out
// around it and says what's happening; the strip's piece shows the number and a bar. `dimmed`: another one is
// counting down
RippleButton {
    id: button
    property string buttonIcon
    property bool compact: false
    property bool keyboardDown: false
    property bool destructive: false // Ends the session: lit in the error colour instead of the accent
    property int countdown: 0
    property int countdownFrom: 5
    property string keyHint: "" // Its letter, in a tile's corner
    property string pendingText: "" // What a tile says while counting down ("Shutting down")
    property bool dimmed: false // Another action is counting down
    readonly property bool pending: countdown > 0
    // 1 → 0 over the countdown: the ring and the bar
    property real timeFraction: 1
    onPendingChanged: pending ? drain.restart() : drain.stop()
    NumberAnimation {
        id: drain
        target: button
        property: "timeFraction"
        from: 1
        to: 0
        duration: button.countdownFrom * 1000
    }
    opacity: dimmed ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: 180 } }
    readonly property color accent: destructive ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color onAccent: destructive ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    readonly property bool active: button.focus || button.hovered || button.down || button.keyboardDown || button.pending

    implicitWidth: compact ? compactRow.implicitWidth + 32 : 128
    implicitHeight: compact ? 44 : 120
    // A tile's corners: a round card (the strip's pieces set their own). A press squeezes it
    readonly property real cardRadius: 24
    padding: 0
    horizontalPadding: 0 // The style's own is padding + 2
    buttonRadius: cardRadius // The ripple's clip
    buttonRadiusTopLeft: cardRadius
    buttonRadiusTopRight: cardRadius
    buttonRadiusBottomLeft: cardRadius
    buttonRadiusBottomRight: cardRadius
    scale: (button.down || button.keyboardDown) ? 0.97 : 1
    Behavior on scale {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    colBackground: Qt.rgba(1, 1, 1, 0.035)
    colBackgroundHover: Qt.rgba(1, 1, 1, 0.07)
    colRipple: ColorUtils.transparentize(button.accent, 0.75)
    background.implicitWidth: implicitWidth
    background.implicitHeight: implicitHeight
    // A tile: faint glass at rest, clear while active (its lit capsule shows). A strip piece: clear on the strip's
    // glass, a light tint of its colour while active
    buttonColor: !compact ? (active ? "transparent" : colBackground)
        : active ? ColorUtils.transparentize(button.accent, pending ? 0.8 : 0.9) : "transparent"
    Behavior on buttonColor {
        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
    }

    readonly property color colContent: active ? (compact ? button.accent : "white") : Appearance.colors.colOnLayer1

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            keyboardDown = true;
            button.clicked();
            event.accepted = true;
        }
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            keyboardDown = false;
            event.accepted = true;
        }
    }

    contentItem: Item {
        Rectangle { // A tile at rest: its fine rim
            anchors.fill: parent
            visible: !button.compact && !button.active
            radius: button.cardRadius
            color: "transparent"
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.08) }
        }
        LitCapsule { // A tile while active: lit in its colour (red for the ones that end the session)
            anchors.fill: parent
            visible: !button.compact && button.active
            radius: button.cardRadius
            colour: button.accent
            strength: button.pending ? 2.4 : 1.8
        }
        Rectangle { // A tile's key, a chip in its corner
            visible: !button.compact && button.keyHint !== "" && !button.pending
            anchors { top: parent.top; right: parent.right; topMargin: 9; rightMargin: 9 }
            implicitWidth: Math.max(implicitHeight, keyText.implicitWidth + 10)
            implicitHeight: 18
            radius: height / 2
            color: ColorUtils.transparentize("black", 0.7)
            border { width: 1; color: ColorUtils.transparentize("white", 0.86) }
            opacity: button.active ? 1 : 0.7
            StyledText {
                id: keyText
                anchors.centerIn: parent
                text: button.keyHint
                font.pixelSize: 10
                font.weight: Font.Bold
                color: Appearance.colors.colSubtext
            }
        }
        // Tile: a round with the icon (or the countdown), the label underneath
        ColumnLayout {
            visible: !button.compact
            anchors.centerIn: parent
            spacing: 12
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 52
                implicitHeight: 52
                radius: width / 2
                scale: button.active ? 1.06 : 1
                Behavior on scale {
                    animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
                }
                // At rest a tint of its colour (clearly red for the ones that end the session), solid while active
                color: button.active ? button.accent : ColorUtils.transparentize(button.accent, button.destructive ? 0.62 : 0.82)
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
                Shape { // Counting down: a ring around the badge that runs out
                    visible: button.pending
                    anchors.centerIn: parent
                    width: 66
                    height: 66
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: ColorUtils.mix(button.accent, "white", 0.3)
                        strokeWidth: 3
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 33; centerY: 33; radiusX: 31; radiusY: 31
                            startAngle: -90
                            sweepAngle: 360 * button.timeFraction
                        }
                    }
                }
                MaterialSymbol {
                    visible: !button.pending
                    anchors.centerIn: parent
                    text: button.buttonIcon
                    iconSize: 26
                    fill: button.active ? 1 : 0
                    color: button.active ? button.onAccent : ColorUtils.mix(button.accent, "white", button.destructive ? 0.15 : 0.3)
                    Behavior on fill { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }
                }
                StyledText {
                    visible: button.pending
                    anchors.centerIn: parent
                    text: button.countdown
                    font.pixelSize: Appearance.font.pixelSize.huge
                    font.family: Appearance.font.family.numbers
                    font.weight: Font.DemiBold
                    color: button.onAccent
                }
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: button.pending && button.pendingText !== "" ? button.pendingText : button.buttonText
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.Medium
                color: button.colContent
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
        }
        // Wide button: icon (or the countdown) + label in a row
        RowLayout {
            id: compactRow
            visible: button.compact
            anchors.centerIn: parent
            spacing: 8
            Item {
                implicitWidth: 20
                implicitHeight: 20
                MaterialSymbol {
                    visible: !button.pending
                    anchors.centerIn: parent
                    text: button.buttonIcon
                    iconSize: 20
                    color: button.accent
                }
                StyledText {
                    visible: button.pending
                    anchors.centerIn: parent
                    text: button.countdown
                    font.family: Appearance.font.family.numbers
                    font.weight: Font.DemiBold
                    color: button.accent
                }
            }
            StyledText {
                text: button.buttonText
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: Font.Medium
                color: button.colContent
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
        }
        // A strip piece's time left: a bar along the bottom that runs out (a tile has its ring)
        Rectangle {
            visible: button.pending && button.compact
            anchors { left: parent.left; bottom: parent.bottom; leftMargin: 10; bottomMargin: 4 }
            width: (parent.width - 20) * button.timeFraction
            height: 3
            radius: 2
            color: button.accent
        }
    }
}
