import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

/**
 * One of Launch options' settings under the columns: a card with what it is over its value, which opens its menu when
 * clicked anywhere, a tip on hover if it has one. Without options it's for something else in it (a text box), which
 * gets the click (`clicked`) and says when it's typed into (`active`).
 */
Rectangle {
    id: setting
    property string label
    property string tip: ""
    property bool active: false
    property alias options: valueMenu.options
    property alias value: valueMenu.value
    property alias fallbackText: valueMenu.fallbackText
    readonly property bool hasMenu: options.length > 0
    signal selected(var v)
    signal clicked()
    Layout.fillWidth: true
    Layout.preferredWidth: 1 // Even widths
    implicitHeight: 54
    radius: 14
    color: active ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.88) : Appearance.ink(area.pressed ? 0.16 : hover.hovered ? 0.13 : 0.08)
    border { width: active ? 1 : 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) }
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    HoverHandler { id: hover; cursorShape: setting.hasMenu ? Qt.PointingHandCursor : Qt.IBeamCursor }
    MenuCardArea {
        id: area
        menu: valueMenu
        onClicked: if (!setting.hasMenu) setting.clicked()
    }
    StyledText {
        x: 14; y: 8
        text: setting.label
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
    StyledComboBox {
        id: valueMenu
        visible: setting.hasMenu
        x: 2; y: 23
        width: parent.width - 4
        implicitHeight: 28
        piece: true; bare: true
        onSelected: v => setting.selected(v)
    }
    StyledToolTip { text: setting.tip; extraVisibleCondition: setting.tip !== "" && hover.hovered && !valueMenu.open }
}
