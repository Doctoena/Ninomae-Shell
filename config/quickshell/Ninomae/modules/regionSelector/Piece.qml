import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * A flat button in the selector's panels: an icon, a name beside it when `label` is set. Pieces side by side join:
 * 3 px apart, the inner corners small and the row's ends round (`first`, `last`). The chosen one is solid in the
 * accent. `dot` puts a dot of that colour in place of the icon (the inks).
 */
Rectangle {
    id: root
    property string icon
    property string label: ""
    property string tip: ""
    property bool chosen: false
    property bool first: true
    property bool last: true
    property bool enabledLook: true
    property color dot: "transparent"
    signal clicked()
    readonly property bool hovered: mouse.containsMouse
    implicitHeight: 44
    implicitWidth: label !== "" ? content.implicitWidth + 32 : 44
    topLeftRadius: first ? height / 2 : 6
    bottomLeftRadius: first ? height / 2 : 6
    topRightRadius: last ? height / 2 : 6
    bottomRightRadius: last ? height / 2 : 6
    color: chosen ? (hovered ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary) : Appearance.ink(hovered ? 0.11 : 0.07)
    opacity: enabledLook ? 1 : Appearance.fadeOff
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    Row {
        id: content
        anchors.centerIn: parent
        spacing: 7
        MaterialSymbol {
            visible: root.icon !== "" && root.dot.a === 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            iconSize: 20
            fill: root.chosen ? 1 : 0
            color: root.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colInk
        }
        Rectangle {
            visible: root.dot.a > 0
            anchors.verticalCenter: parent.verticalCenter
            width: root.chosen ? 22 : 18
            height: width
            radius: width / 2
            color: root.dot
            border { width: root.chosen ? 2 : 1; color: root.chosen ? Appearance.colors.colOnPrimary : Appearance.ink(0.25) }
        }
        StyledText {
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: root.chosen ? Font.DemiBold : Font.Medium
            color: root.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colInk
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.enabledLook) root.clicked()
    }
    StyledToolTip {
        extraVisibleCondition: mouse.containsMouse && root.tip !== ""
        text: root.tip
    }
}
