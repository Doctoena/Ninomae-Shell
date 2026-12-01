import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
// One row of the on-screen display (the drawer draws the background). With a level (showBar, O2b): one capsule that
// lights up to the level, as the Downloads banner fills (in the accent while on, quiet while off): the icon on a
// round, the name · which device it is (detail) on one line, the value at the end (valueText, a percentage by
// default). Readable at a glance, and not a slider (the pop-up can't be dragged). Past full (a volume boost,
// value > 1) it turns red. Without a bar (Caps Lock) it's compact (C3): in a well, a ring round the icon, the name,
// and the shell's switch for on or off, only as wide as that
Item {
    id: root
    property real value: 0
    required property string icon
    required property string name
    property string detail: "" // The device ("VIRTUOSO MAX", "Built-in display"), or "Muted"
    property string valueText: Math.round(value * 100) + "%"
    property bool active: true
    property bool showBar: true
    property bool rotateIcon: false
    property bool scaleIcon: false
    readonly property bool boosted: value > 1.005
    readonly property color accent: boosted ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color levelColour: active ? accent : Appearance.colors.colSubtextGlass
    readonly property bool compact: !showBar
    implicitWidth: compact ? row.implicitWidth + 24 : Appearance.sizes.osdWidth + 120 // Room for the device beside the name
    implicitHeight: compact ? 50 : 52

    // ── With a level: the capsule that lights up to it ──
    Item {
        id: capsule
        visible: !root.compact
        anchors.fill: parent
        readonly property real level: Math.min(1, Math.max(0, root.value))
        Rectangle { // The track
            anchors.fill: parent
            radius: height / 2
            color: Appearance.recess(0.3)
            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }
        }
        Item { // Lit up to the level (never shorter than the icon's round)
            width: Math.max(capsule.height, capsule.width * capsule.level)
            height: parent.height
            Behavior on width { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
            LitCapsule {
                anchors.fill: parent
                colour: root.levelColour
                strength: root.active ? 2.4 : 0.6
                Behavior on colour { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            }
        }
        Rectangle { // The icon on its round (brightness turns and grows it with the level)
            id: disc
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 40; height: 40; radius: 20
            color: root.active ? root.accent : ColorUtils.transparentize(Appearance.colors.colInk, 0.92)
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            MaterialSymbol {
                anchors {
                    centerIn: parent
                    alignWhenCentered: !root.rotateIcon
                }
                color: root.active ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtextGlass
                renderType: Text.QtRendering
                text: root.icon
                fill: root.active ? 1 : 0
                iconSize: 16 + 3 * (root.scaleIcon ? Math.min(1, root.value) : 1)
                rotation: 180 * (root.rotateIcon ? Math.min(1, root.value) : 0)
                Behavior on iconSize { animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this) }
                Behavior on rotation { animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this) }
            }
        }
        RowLayout {
            anchors { left: disc.right; leftMargin: 10; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 6
            StyledText {
                color: Appearance.colors.colInk
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                text: root.name
            }
            StyledText { // The device
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: ColorUtils.transparentize(Appearance.colors.colInk, 0.35)
                font.pixelSize: Appearance.font.pixelSize.smaller
                text: root.detail !== "" ? "· " + root.detail : ""
            }
            StyledText {
                color: root.boosted ? root.accent : root.active ? Appearance.colors.colInk : Appearance.colors.colSubtextGlass
                font.pixelSize: Appearance.font.pixelSize.normal
                font.family: Appearance.font.family.numbers
                font.variableAxes: ({}) // Not Roboto Flex's tuning
                font.weight: Font.Bold
                text: root.valueText
            }
        }
    }

    // ── Compact (Caps Lock): in a well, a ring round the icon, the name, a switch ──
    GlassWell {
        visible: root.compact
        anchors.fill: parent
    }
    RowLayout {
        id: row
        visible: root.compact
        anchors { fill: parent; leftMargin: 8; rightMargin: 12 }
        spacing: 12
        Item {
            implicitWidth: 34
            implicitHeight: implicitWidth
            UsageRing { // Full while on
                anchors.fill: parent
                size: parent.implicitWidth
                stroke: 3
                fraction: root.active ? 1 : 0
                colour: root.levelColour
                icon: ""
            }
            MaterialSymbol {
                anchors.centerIn: parent
                color: root.levelColour
                text: root.icon
                fill: root.active ? 1 : 0
                iconSize: 21
                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            }
        }
        StyledText {
            color: Appearance.colors.colOnLayer0
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            text: root.name
        }
        StyledSwitch { // On or off, as the shell's switch (shown, not clicked: the key sets it)
            enabled: false
            sizeScale: 0.7
            checked: root.active
        }
    }
}
