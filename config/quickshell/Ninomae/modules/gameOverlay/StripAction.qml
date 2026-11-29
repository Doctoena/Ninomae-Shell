import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// One of the actions in a glass capsule (GlassStrip): its icon, if any, and name; lit, the one you'd most likely
// want. `first` and `last` round its ends
RippleButton {
    id: root
    property string symbol
    property string label
    property string tip: ""
    property bool lit: false
    property color colour: Appearance.colors.colPrimary
    property color ink: "white"
    property bool first: false
    property bool last: false
    implicitHeight: 38
    implicitWidth: row.implicitWidth + 30
    padding: 0
    horizontalPadding: 0 // The style's own is padding + 2
    buttonRadius: height / 2
    buttonRadiusLeft: first || lit ? height / 2 : 0
    buttonRadiusRight: last || lit ? height / 2 : 0
    colBackground: "transparent"
    colBackgroundHover: Qt.rgba(1, 1, 1, 0.08)
    colRipple: Qt.rgba(1, 1, 1, 0.16)
    contentItem: Item {
        LitCapsule {
            anchors.fill: parent
            visible: root.lit
            colour: root.colour
            strength: 1.8
        }
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol {
                visible: root.symbol !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.symbol
                iconSize: 17
                color: root.ink
            }
            StyledText {
                visible: root.label !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.label
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: Font.Medium
                color: root.ink
            }
        }
    }
    StyledToolTip {
        extraVisibleCondition: root.hovered && root.tip !== ""
        text: root.tip
    }
}
