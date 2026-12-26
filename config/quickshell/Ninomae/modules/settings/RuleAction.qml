import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/** A small round action on a window rule or its kind (Settings → Windows): dim till it's `lit` (pointed at). */
Item {
    id: ruleAction
    property string symbol
    property string tip
    property bool lit: false
    signal clicked()
    implicitWidth: 30
    implicitHeight: 30
    Rectangle { anchors.fill: parent; radius: width / 2; color: Appearance.ink(actionArea.containsMouse ? 0.1 : 0) }
    MaterialSymbol {
        anchors.centerIn: parent
        text: ruleAction.symbol
        iconSize: 18
        color: actionArea.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
        opacity: ruleAction.lit ? 1 : 0.3
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    MouseArea { id: actionArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ruleAction.clicked() }
    StyledToolTip { text: ruleAction.tip; extraVisibleCondition: actionArea.containsMouse }
}
