import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
// One choice in a row of them (ConfigSelectionArray, W4a): a segment of the row's capsule (`segmented`), or a glass
// capsule of its own. The chosen one is lit: tinted in the accent with an accent rim and a light along its top, its
// icon filled and its name in the accent (a check for a text-only choice).
GroupButton {
    id: root
    property bool segmented: true
    property real minWidth: 0
    horizontalPadding: 14
    verticalPadding: 6
    bounce: false
    baseHeight: 20 + verticalPadding * 2 // 32: the same with or without an icon, so a row of choices lines up
    baseWidth: Math.max(minWidth, contentItem.implicitWidth + horizontalPadding * 2)
    property string buttonIcon
    readonly property bool hasIcon: buttonIcon.length > 0
    buttonRadius: height / 2
    leftRadius: height / 2
    rightRadius: height / 2
    buttonRadiusPressed: height / 2
    colBackground: toggled ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : segmented ? ColorUtils.transparentize(Appearance.colors.colInk, 1) : Appearance.ink(0.04)
    colBackgroundHover: toggled ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.74) : Appearance.ink(0.08)
    colBackgroundActive: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
    colBackgroundToggled: colBackground
    colBackgroundToggledHover: colBackgroundHover
    colBackgroundToggledActive: colBackgroundActive
    Rectangle { // Its rim: the accent when chosen, glass when it's a capsule of its own
        anchors.fill: parent
        radius: height / 2
        color: "transparent"
        visible: root.toggled || !root.segmented
        border { width: 1; color: root.toggled ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) : Appearance.ink(0.1) }
        EdgeLight {
            visible: root.toggled
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 14; rightMargin: 14 }
            strength: 0.4
        }
    }
    contentItem: Item {
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol {
                visible: root.hasIcon || root.toggled
                Layout.alignment: Qt.AlignVCenter
                text: root.hasIcon ? root.buttonIcon : "check"
                iconSize: Appearance.font.pixelSize.large
                fill: root.toggled ? 1 : 0
                color: root.toggled ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            }
            StyledText {
                visible: root.buttonText?.length > 0
                Layout.alignment: Qt.AlignVCenter
                text: root.buttonText
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: root.toggled ? Font.DemiBold : Font.Normal
                color: root.toggled ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            }
        }
    }
}
