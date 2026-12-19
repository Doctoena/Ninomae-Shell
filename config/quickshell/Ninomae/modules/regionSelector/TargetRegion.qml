pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import Quickshell
import Quickshell.Widgets

// A window, popup or picture a click would take, outlined faintly (outlineOpacity). The one under the cursor is lit:
// tinted in the accent with a thick accent edge, its name (a picture: "Picture") in a chip in its top left. With
// Settings' showLabel, every window's name shows there
Item {
    id: root
    required property var clientDimensions
    property bool isPicture: false
    property bool targeted: false
    property real outlineOpacity: 1
    property string name: ""
    property string iconName: "" // A window's: its class, looked up as an app icon
    property real radius: Appearance.rounding.verysmall
    property bool showLabel: Config.options.regionSelector.targetRegions.showLabel
    readonly property color colAccent: isPicture ? Appearance.colors.colTertiary : Appearance.colors.colPrimary
    z: 2
    visible: opacity > 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    x: clientDimensions.at[0]
    y: clientDimensions.at[1]
    width: clientDimensions.size[0]
    height: clientDimensions.size[1]

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: ColorUtils.transparentize(root.colAccent, root.targeted ? 0.85 : 1)
        border.width: root.targeted ? 3 : 1
        border.color: root.targeted ? root.colAccent
            : root.isPicture ? ColorUtils.transparentize(root.colAccent, 1 - root.outlineOpacity)
            : ColorUtils.transparentize("white", 1 - root.outlineOpacity * 0.8)
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    }

    Rectangle { // Its name, in its top left
        id: label
        visible: (root.targeted || (root.showLabel && !root.isPicture)) && root.width >= width + 24 && root.height >= height + 24
        x: 12
        y: 12
        width: labelRow.implicitWidth + 22
        height: 30
        radius: 15
        color: root.targeted ? root.colAccent : ColorUtils.transparentize(Appearance.colors.colLayer0, 0.04)
        Row {
            id: labelRow
            anchors.centerIn: parent
            spacing: 7
            IconImage {
                visible: root.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 16
                source: label.visible && root.iconName !== "" ? Quickshell.iconPath(AppSearch.guessIcon(root.iconName), "image-missing") : "" // Looked up only when its name shows
            }
            MaterialSymbol {
                visible: root.isPicture
                anchors.verticalCenter: parent.verticalCenter
                text: "image"
                iconSize: 16
                fill: 1
                color: root.targeted ? Appearance.m3colors.m3onTertiary : Appearance.colors.colInk
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.isPicture ? Translation.tr("Picture") : root.name
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: !root.targeted ? Appearance.colors.colInk : root.isPicture ? Appearance.m3colors.m3onTertiary : Appearance.colors.colOnPrimary
            }
        }
    }
}
