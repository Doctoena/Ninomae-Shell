import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// The welcome window's choices: joined pieces 2 px apart, round only at the ends, the chosen one tinted with its words
// in the accent. Set `option` to read and write a setting, or `currentValue` and handle `selected`. `tall`: the
// size of a row of its own (the Basics step's two pages), across the width
RowLayout {
    id: root
    property var options: []
    property string option: ""
    property var currentValue: option !== "" ? Config.get(option) : null
    property bool tall: false
    signal selected(var value)
    spacing: 2
    Repeater {
        model: root.options
        RippleButton {
            id: choice
            required property var modelData
            required property int index
            readonly property bool chosen: modelData.value === root.currentValue
            readonly property real end: height / 2
            Layout.fillWidth: root.tall
            implicitHeight: root.tall ? 40 : 30
            implicitWidth: choiceRow.implicitWidth + (root.tall ? 32 : 24)
            padding: 0
            horizontalPadding: 0
            buttonRadiusLeft: index === 0 ? end : 4
            buttonRadiusRight: index === root.options.length - 1 ? end : 4
            colBackground: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.72) : Appearance.ink(0.07)
            colBackgroundHover: chosen ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.66) : Appearance.ink(0.11)
            colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
            onClicked: {
                if (root.option !== "") Config.set(root.option, modelData.value);
                root.selected(modelData.value);
            }
            contentItem: Item {
                Row {
                    id: choiceRow
                    anchors.centerIn: parent
                    spacing: 6
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: (choice.modelData.icon ?? "") !== ""
                        text: choice.modelData.icon ?? ""
                        iconSize: root.tall ? 18 : 15
                        fill: choice.chosen ? 1 : 0
                        color: choice.chosen ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: choice.modelData.displayName
                        font.pixelSize: root.tall ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.smaller
                        font.weight: choice.chosen ? Font.DemiBold : Font.Normal
                        color: choice.chosen ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                    }
                }
            }
        }
    }
}
