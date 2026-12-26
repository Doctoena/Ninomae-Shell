import qs.modules.common
import qs.modules.common.functions
import QtQuick

/**
 * A slider's value beside it, in a lit chip (Settings' slider rows, the control centre's): the number with its `unit`
 * after, typed in on a click anywhere on it, the number bold as a text box's (ChipField). Pointed at, the chip
 * brightens and the number turns the accent; typing, it brightens a little more (more washed the number out), with a
 * fine rim and the switch's glow. accepted(newValue) when a typed value is kept.
 */
Item {
    id: root
    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property int decimals: 0
    property string unit: ""
    property int textSize: 15
    property int minWidth: 64 // So a column of them lines up
    property bool dimmed: false // Muted: as the slider's fill
    readonly property bool typing: field.typing
    readonly property bool active: hover.hovered || field.typing
    signal accepted(real newValue)
    implicitWidth: Math.max(minWidth, field.implicitWidth + 8)
    implicitHeight: 32
    opacity: dimmed && !active ? Appearance.fadePast : 1
    HoverHandler { id: hover; cursorShape: Qt.IBeamCursor }
    TapHandler { onTapped: field.edit() }
    Rectangle { // The switch's glow, typing
        anchors { fill: parent; margins: -3 }
        radius: height / 2
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
        opacity: field.typing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    LitCapsule {
        anchors.fill: parent
        strength: field.typing ? 1.3 : hover.hovered ? 1.05 : 0.75
        Behavior on strength { NumberAnimation { duration: 120 } }
    }
    Rectangle { // The rim while typing
        anchors.fill: parent
        radius: height / 2
        color: "transparent"
        border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.3) }
        opacity: field.typing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    NumberField {
        id: field
        anchors.centerIn: parent
        plain: true
        boxless: true
        textSize: root.textSize
        textColor: hover.hovered && !field.typing ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
        textWeight: Font.Bold
        unit: root.unit
        value: root.value
        from: root.from
        to: root.to
        stepSize: root.stepSize
        decimals: root.decimals
        onAccepted: newValue => root.accepted(newValue)
    }
}
