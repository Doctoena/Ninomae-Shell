import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A level's figure in the control centre (L2): the number with its `unit` small after it, centred in a pill of fixed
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
    property string unit: ""
    property bool dimmed: false // Muted
    readonly property bool typing: field.typing
    readonly property bool pointed: hover.hovered && !typing
    signal accepted(real newValue)
    Layout.alignment: Qt.AlignVCenter
    implicitWidth: 64
    implicitHeight: 30
    opacity: dimmed && !hover.hovered && !typing ? 0.55 : 1
    Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
    HoverHandler { id: hover; cursorShape: Qt.IBeamCursor }
    TapHandler { onTapped: field.edit() }

    Rectangle { // The pill: grows in when pointed at, tinted while typing
        anchors.fill: parent
        radius: height / 2
        color: root.typing ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86) : Appearance.ink(0.07)
        border { width: 1; color: root.typing ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) : Appearance.ink(0.1) }
        opacity: root.pointed || root.typing ? 1 : 0
        scale: root.pointed || root.typing ? 1 : 0.86
        Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Behavior on scale { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    }
    NumberField {
        id: field
        anchors.centerIn: parent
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
        onAccepted: newValue => root.accepted(newValue)
    }
}
