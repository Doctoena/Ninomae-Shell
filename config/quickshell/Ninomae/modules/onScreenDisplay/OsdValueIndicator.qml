import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
// One row of the on-screen display (the drawer draws the background), in the shell's flat pieces. With a level
// (showBar): a piece with the icon on a solid disc (a glow ring round it while on), the name over which device it is
// (detail), and a run of steps lit to the level (the newest solid with a glow), then the figure in its own pill joined
// to the end, as the slider rows in Settings and the control centre end. Readable at a glance, and not a slider (the
// pop-up can't be dragged). Past full (a volume boost, value > 1) it turns red. Without a bar (Caps Lock) it's
// compact: one piece with the disc, the name and the shell's switch for on or off, only as wide as that
Item {
    id: root
    property real value: 0
    required property string icon
    required property string name
    property string detail: "" // The device ("VIRTUOSO MAX", "Built-in display"), or "Muted"
    property bool active: true
    property bool showBar: true
    property bool rotateIcon: false
    property bool scaleIcon: false
    property bool joinedBelow: false // A piece under it (the volume protection warning): the bottom corners meet it
    readonly property bool boosted: value > 1.005
    readonly property color accent: boosted ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color sub: Appearance.colors.colSubtextGlass
    readonly property bool compact: !showBar
    readonly property int steps: 15
    readonly property int litSteps: Math.round(Math.min(1, Math.max(0, value)) * steps)
    implicitWidth: compact ? compactRow.implicitWidth + 30 : Appearance.sizes.osdWidth + 216 // Room for the device under the name
    implicitHeight: 56

    component Piece: Rectangle {
        property real roundLeft: 6
        property real roundRight: 6
        topLeftRadius: roundLeft
        bottomLeftRadius: root.joinedBelow ? 6 : roundLeft
        topRightRadius: roundRight
        bottomRightRadius: root.joinedBelow ? 6 : roundRight
        color: Appearance.ink(0.045)
        border { width: 1; color: Appearance.ink(0.08) }
    }
    // The icon on a solid disc while on (a glow ring round it), quiet while off. Brightness turns and grows the icon
    component Disc: Item {
        implicitWidth: 38
        implicitHeight: 38
        Rectangle {
            anchors { fill: parent; margins: -4 }
            radius: width / 2
            color: ColorUtils.transparentize(root.accent, 0.8)
            opacity: root.active ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: root.active ? root.accent : Appearance.ink(0.08)
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            MaterialSymbol {
                anchors {
                    centerIn: parent
                    alignWhenCentered: !root.rotateIcon
                }
                color: root.active ? Appearance.colors.colOnPrimary : root.sub
                renderType: Text.QtRendering
                text: root.icon
                fill: root.active ? 1 : 0
                iconSize: 15 + 3 * (root.scaleIcon ? Math.min(1, root.value) : 1)
                rotation: 180 * (root.rotateIcon ? Math.min(1, root.value) : 0)
                Behavior on iconSize { animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this) }
                Behavior on rotation { animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this) }
            }
        }
    }

    // ── With a level: the piece with the steps, the figure's pill joined on ──
    Row {
        visible: !root.compact
        anchors.fill: parent
        spacing: 3
        Piece {
            id: main
            width: parent.width - figure.width - parent.spacing
            height: parent.height
            roundLeft: height / 2
            Disc {
                id: disc
                x: 9
                anchors.verticalCenter: parent.verticalCenter
            }
            Column {
                anchors { left: disc.right; leftMargin: 13; right: stepRow.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    color: Appearance.colors.colInk
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    text: root.name
                }
                StyledText { // The device
                    visible: text !== ""
                    width: parent.width
                    elide: Text.ElideRight
                    color: root.sub
                    font.pixelSize: 11
                    text: root.detail
                }
            }
            Rectangle { // The newest step's glow (one, gliding to it)
                x: stepRow.x + Math.max(0, root.litSteps - 1) * (6 + stepRow.spacing) - 3
                y: stepRow.y - 3
                width: 12
                height: 24
                radius: 6
                color: ColorUtils.transparentize(root.accent, 0.75)
                opacity: root.active && root.litSteps > 0 ? 1 : 0
                Behavior on x { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
            }
            Row { // Lit to the level: the newest step solid, the rest of the lit ones softer
                id: stepRow
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 3
                Repeater {
                    model: root.steps
                    Rectangle {
                        required property int index
                        width: 6
                        height: 18
                        radius: 3
                        color: index >= root.litSteps ? Appearance.ink(0.08)
                            : !root.active ? Appearance.ink(0.3)
                            : index === root.litSteps - 1 ? root.accent : ColorUtils.transparentize(root.accent, 0.4)
                        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                    }
                }
            }
        }
        Piece { // The figure, the % a size down; tinted while on
            id: figure
            width: 75
            height: parent.height
            roundRight: height / 2
            color: root.active ? ColorUtils.transparentize(root.accent, 0.84) : Appearance.ink(0.06)
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            Row {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -2
                spacing: 1
                StyledText {
                    id: number
                    color: root.active ? root.accent : root.sub
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.family: Appearance.font.family.numbers
                    font.variableAxes: Appearance.font.variableAxes.numbersBold
                    text: Math.round(root.value * 100)
                }
                StyledText {
                    anchors.baseline: number.baseline
                    color: root.active ? ColorUtils.transparentize(root.accent, 0.25) : root.sub
                    font.pixelSize: 11
                    text: "%"
                }
            }
        }
    }

    // ── Compact (Caps Lock): one piece with the disc, the name and a switch ──
    Piece {
        visible: root.compact
        anchors.fill: parent
        roundLeft: height / 2
        roundRight: height / 2
        RowLayout {
            id: compactRow
            anchors { fill: parent; leftMargin: 9; rightMargin: 16 }
            spacing: 13
            Disc {}
            StyledText {
                color: Appearance.colors.colInk
                font.pixelSize: Appearance.font.pixelSize.normal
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
}
