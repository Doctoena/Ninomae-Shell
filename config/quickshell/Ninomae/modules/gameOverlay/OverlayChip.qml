import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// A glass button on the in-game overlay's side panels: a round with its icon (its tooltip says what it does), or a
// capsule when it has a name
RippleButton {
    id: root
    property string iconName
    property string label: ""
    property string tip: ""
    implicitWidth: label === "" ? implicitHeight : row.implicitWidth + 26
    implicitHeight: 34
    padding: 0
    horizontalPadding: 0 // The style's own is padding + 2
    buttonRadius: height / 2
    colBackground: Qt.rgba(1, 1, 1, 0.05)
    colBackgroundHover: Qt.rgba(1, 1, 1, 0.1)
    colRipple: Qt.rgba(1, 1, 1, 0.16)
    contentItem: Item {
        Rectangle { // Its fine rim
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.1) }
        }
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 5
            MaterialSymbol {
                text: root.iconName
                iconSize: 18
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                visible: root.label !== ""
                text: root.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer0
            }
        }
    }
    StyledToolTip {
        extraVisibleCondition: root.hovered && root.tip !== ""
        text: root.tip
    }
}
