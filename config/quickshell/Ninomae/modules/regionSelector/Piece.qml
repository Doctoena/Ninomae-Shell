import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * A button in the selector's bars: a plain icon, a name beside it when `label` is set, a round shade under the
 * pointer. The one in use (`chosen`) has a soft tint of the accent. `solid` fills it in the accent (Copy), `open`
 * keeps the shade while what it opens shows.
 */
Rectangle {
    id: root
    property string icon
    property string label: ""
    property string tip: ""
    property bool chosen: false
    property bool solid: false
    property bool open: false
    property bool enabledLook: true
    signal clicked()
    readonly property bool hovered: mouse.containsMouse && enabledLook
    readonly property color colContent: solid ? Appearance.colors.colOnPrimary : chosen ? Appearance.colors.colPrimary : Appearance.colors.colInk
    implicitHeight: 42
    implicitWidth: label !== "" ? content.implicitWidth + 30 : 42
    radius: height / 2
    color: solid ? (hovered ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
        : chosen ? Qt.alpha(Appearance.colors.colPrimary, hovered ? 0.3 : 0.24)
        : Appearance.ink(hovered || open ? 0.1 : 0)
    opacity: enabledLook ? 1 : Appearance.fadeOff
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    Row {
        id: content
        anchors.centerIn: parent
        spacing: 7
        MaterialSymbol {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            iconSize: 20
            fill: root.solid || root.chosen ? 1 : 0
            color: root.colContent
        }
        StyledText {
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: root.solid ? Font.DemiBold : Font.Medium
            color: root.colContent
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
        extraVisibleCondition: mouse.containsMouse && root.tip !== "" && !root.open
        text: root.tip
    }
}
