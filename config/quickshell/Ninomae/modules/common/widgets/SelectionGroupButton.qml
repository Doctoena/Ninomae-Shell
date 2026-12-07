import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
// One choice in a row of them (ConfigSelectionArray, Aa): a segment of the row's capsule (`segmented`), or a glass
// capsule of its own. The chosen one is solid accent with dark text and the switch's soft glow round it, as a switch
// that's on. `buttonText` can carry <b> (the Units row's "<b>°C</b> Celsius").
GroupButton {
    id: root
    property bool segmented: true
    property real minWidth: 0
    horizontalPadding: 14
    verticalPadding: 0
    bounce: false
    // No spring on the size: it follows the row's width at once (stretched to the control column, the segments
    // sprang after every change of it, lagging and warping as the window was dragged or resized)
    enableImplicitWidthAnimation: false
    enableImplicitHeightAnimation: false
    baseHeight: 30 // A switch's height, in the capsule too (it's 36 round it)
    baseWidth: Math.max(minWidth, contentItem.implicitWidth + horizontalPadding * 2)
    property string buttonIcon
    readonly property bool hasIcon: buttonIcon.length > 0
    buttonRadius: height / 2
    leftRadius: height / 2
    rightRadius: height / 2
    buttonRadiusPressed: height / 2
    colBackground: segmented ? ColorUtils.transparentize(Appearance.colors.colInk, 1) : Appearance.ink(0.04)
    colBackgroundHover: Appearance.ink(0.08)
    colBackgroundActive: Appearance.ink(0.12)
    colBackgroundToggled: Appearance.colors.colPrimary
    colBackgroundToggledHover: Appearance.colors.colPrimaryHover
    colBackgroundToggledActive: Appearance.colors.colPrimaryActive
    readonly property color ink: toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
    background: Item {
        Rectangle { // The switch's glow, chosen
            anchors { fill: parent; margins: -3 }
            radius: height / 2
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
            opacity: root.toggled ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.color
            // A capsule of its own has a glass rim when not chosen
            border { width: !root.segmented && !root.toggled ? 1 : 0; color: Appearance.ink(0.1) }
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            EdgeLight {
                visible: root.toggled
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: parent.radius; rightMargin: parent.radius }
                strength: 0.6
            }
        }
    }
    contentItem: Item {
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 5
            MaterialSymbol {
                visible: root.hasIcon
                Layout.alignment: Qt.AlignVCenter
                text: root.buttonIcon
                iconSize: Appearance.font.pixelSize.normal
                fill: root.toggled ? 1 : 0
                color: root.ink
            }
            StyledText {
                visible: root.buttonText?.length > 0
                Layout.alignment: Qt.AlignVCenter
                text: root.buttonText
                textFormat: root.buttonText.includes("<") ? Text.StyledText : Text.PlainText
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: root.toggled ? Font.DemiBold : Font.Medium
                color: root.ink
            }
        }
    }
}
