import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

/**
 * A level's figure in the control centre and Settings: the number with its `unit` small after it, centred in a pill of fixed
 * `width`, every digit as wide, so it never moves as the level changes. Pointed at, the pill grows in softly behind
 * it with a fine rim and the number turns the accent; clicked, it's typed in (all selected): the pill tinted in the
 * accent with an accent rim. Enter or clicking away keeps it, Esc doesn't, Up and Down step it. accepted(newValue).
 */
Item {
    id: root
    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property int decimals: 0
    property string unit: ""
    property bool dimmed: false // Muted
    property string zeroText: "" // Said instead of 0, where 0 means something ("Same")
    readonly property bool saysZero: zeroText !== "" && value === 0 && !typing
    // Joined to the slider's capsule before it (Settings): the pill always there, 5 px corners where they meet
    property bool joined: false
    readonly property bool typing: field.typing
    readonly property bool pointed: hover.hovered && !typing
    signal accepted(real newValue)
    Layout.alignment: Qt.AlignVCenter
    property real minWidth: 64
    implicitWidth: Math.max(minWidth, Math.ceil(field.implicitWidth + 20)) // A long unit widens it. Whole pixels: a fraction upset a row's layout
    implicitHeight: joined ? 32 : 30
    opacity: dimmed && !hover.hovered && !typing ? Appearance.fadePast : 1
    Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
    HoverHandler { id: hover; cursorShape: Qt.IBeamCursor }
    TapHandler { onTapped: field.edit() }

    Rectangle { // The pill: grows in when pointed at (joined: always there, brighter), tinted while typing
        anchors.fill: parent
        radius: height / 2
        topLeftRadius: root.joined ? 5 : radius
        bottomLeftRadius: topLeftRadius
        color: root.typing ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
            : Appearance.ink(root.joined ? (root.pointed ? 0.1 : 0.06) : 0.07)
        border { width: 1; color: root.typing ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45)
            : Appearance.ink(root.joined && root.pointed ? 0.16 : 0.1) }
        opacity: root.joined || root.pointed || root.typing ? 1 : 0
        scale: root.joined || root.pointed || root.typing ? 1 : 0.86
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Behavior on scale { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    }
    NumberField {
        id: field
        anchors.centerIn: parent
        opacity: root.saysZero ? 0 : 1
        plain: true
        boxless: true
        tabular: true
        textSize: 14
        textWeight: Font.DemiBold
        textColor: root.pointed ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
        Behavior on textColor { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        unit: root.unit
        value: root.value
        from: root.from
        to: root.to
        stepSize: root.stepSize
        decimals: root.decimals
        onAccepted: newValue => root.accepted(newValue)
    }
    StyledText {
        anchors.centerIn: parent
        visible: root.saysZero
        text: root.zeroText
        font.pixelSize: field.textSize
        font.weight: field.textWeight
        color: field.textColor
    }
}
