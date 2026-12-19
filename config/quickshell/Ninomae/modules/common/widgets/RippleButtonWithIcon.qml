import QtQuick
import Quickshell
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
RippleButton {
    id: buttonWithIconRoot
    // In a glass window: the soft card with a fine rim and a top light (GlassFinish). In an `insetLists` window
    // (Settings, the control centre) a flat piece instead, as the rows' chips
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    readonly property bool asPiece: glass && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    property string nerdIcon
    property string materialIcon
    property bool materialIconFill: true
    property string mainText: "Button text"
    property Component mainContentComponent: Component {
        StyledText {
            visible: text !== ""
            text: buttonWithIconRoot.mainText
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
    }
    implicitHeight: glass ? 38 : 35
    horizontalPadding: glass ? 14 : 10
    // In a glass window: a glass capsule, the icon in the accent
    buttonRadius: glass ? height / 2 : Appearance.rounding.container
    colBackground: asPiece ? Appearance.ink(0.07) : glass ? Appearance.ink(0.04) : Appearance.m3colors.m3surfaceContainerHigh
    colBackgroundHover: asPiece ? Appearance.ink(0.11) : glass ? Appearance.ink(0.09) : Appearance.m3colors.m3surfaceContainerHighest
    colRipple: glass ? Appearance.colors.colWellRowActive : Appearance.m3colors.m3surfaceContainerHighest
    GlassFinish {
        visible: buttonWithIconRoot.glass && !buttonWithIconRoot.asPiece
        radius: buttonWithIconRoot.buttonRadius
        leftRadius: buttonWithIconRoot._radiusLeft // As the ripple's: a joined pair sets 4 where they meet
        rightRadius: buttonWithIconRoot._radiusRight
        hovered: buttonWithIconRoot.hovered
    }
    contentItem: RowLayout {
        Item {
            Layout.fillWidth: false
            implicitWidth: Math.max(materialIconLoader.implicitWidth, nerdIconLoader.implicitWidth)
            Loader {
                id: materialIconLoader
                anchors.centerIn: parent
                active: !nerdIcon
                sourceComponent: MaterialSymbol {
                    text: buttonWithIconRoot.materialIcon
                    iconSize: Appearance.font.pixelSize.larger
                    color: buttonWithIconRoot.glass ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                    fill: buttonWithIconRoot.materialIconFill ? 1 : 0
                }
            }
            Loader {
                id: nerdIconLoader
                anchors.centerIn: parent
                active: nerdIcon
                sourceComponent: StyledText {
                    text: buttonWithIconRoot.nerdIcon
                    font.pixelSize: Appearance.font.pixelSize.larger
                    font.family: Appearance.font.family.iconNerd
                    color: Appearance.colors.colOnLayer1
                }
            }
        }
        Loader {
            Layout.fillWidth: true
            sourceComponent: buttonWithIconRoot.mainContentComponent
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
