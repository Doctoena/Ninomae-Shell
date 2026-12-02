import qs.modules.common
import QtQuick

/**
 * A slider's value beside it, in a lit chip (Settings' slider rows, the control centre's): the number with its `unit`
 * after, typed in on a click anywhere on it. Pointed at, the chip brightens and the number turns the accent; typing,
 * it's brightest with a fine rim. accepted(newValue) when a typed value is kept.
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
    opacity: dimmed && !active ? 0.6 : 1
    HoverHandler { id: hover; cursorShape: Qt.IBeamCursor }
    TapHandler { onTapped: field.edit() }
    LitCapsule {
        anchors.fill: parent
        strength: field.typing ? 2.4 : hover.hovered ? 1.8 : 0.75
        Behavior on strength { NumberAnimation { duration: 120 } }
    }
    Rectangle { // The rim while typing
        anchors.fill: parent
        radius: height / 2
        color: "transparent"
        border { width: 1; color: Appearance.colors.colPrimary }
        opacity: field.typing ? 0.7 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    NumberField {
        id: field
        anchors.centerIn: parent
        plain: true
        boxless: true
        textSize: root.textSize
        textColor: root.active ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
        unit: root.unit
        value: root.value
        from: root.from
        to: root.to
        stepSize: root.stepSize
        decimals: root.decimals
        onAccepted: newValue => root.accepted(newValue)
    }
}
