pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

/**
 * One row of a tray icon's menu, on the menu's entries card, 36 px. The row you're on is the menu's gliding solid
 * accent row (SysTrayMenu), its name and arrow in the ink for it; a submenu has a ›. On/off entries are switches, the row lit while
 * it's on; choices radio buttons, on the right. "Quit" / "Exit" are red (in a submenu: the top level's is at the
 * menu's foot). Entries the app greys out stay dim.
 */
RippleButton {
    id: root
    required property QsMenuEntry menuEntry
    property bool forceIconColumn: false
    readonly property bool hasIcon: menuEntry.icon.length > 0
    readonly property bool isCheck: menuEntry.buttonType === QsMenuButtonType.CheckBox
    readonly property bool isRadio: menuEntry.buttonType === QsMenuButtonType.RadioButton
    signal dismiss()
    signal openSubmenu(handle: QsMenuHandle, title: string)
    readonly property bool danger: /^(quit|exit)\b/i.test(menuEntry.text ?? "")
    readonly property bool lit: hovered && enabled
    readonly property color accent: danger ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color inkOnAccent: danger ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary

    enabled: menuEntry.enabled !== false
    opacity: enabled ? 1 : Appearance.fadeOff
    implicitWidth: Math.max(240, contentItem.implicitWidth + 28)
    implicitHeight: 36

    buttonRadius: height / 2
    colBackground: "transparent"
    colBackgroundHover: "transparent" // The menu's capsule lights it
    colRipple: ColorUtils.transparentize(accent, 0.8)

    LitCapsule { // A switch that's on lights its row
        z: -0.5 // Over the background, under the row
        anchors { fill: parent; margins: 1 }
        visible: root.isCheck && root.menuEntry.checkState === Qt.Checked
        strength: 0.9
    }

    releaseAction: () => {
        if (menuEntry.hasChildren) {
            root.openSubmenu(root.menuEntry, root.menuEntry.text);
            return;
        }
        menuEntry.triggered();
        if (!root.isCheck && !root.isRadio) root.dismiss(); // A switch or choice stays open to see it change
    }
    altAction: (event) => { // Not hog right-click
        event.accepted = false;
    }
    contentItem: RowLayout {
        id: contentItem
        anchors {
            verticalCenter: parent.verticalCenter
            left: parent.left
            right: parent.right
            leftMargin: 14
            rightMargin: 10
        }
        spacing: 10
        Item { // The entry's own icon, when the app sends one (a column for all when any has one)
            visible: root.hasIcon || root.forceIconColumn
            implicitWidth: 18
            implicitHeight: 18
            Loader {
                anchors.centerIn: parent
                active: root.hasIcon
                sourceComponent: IconImage {
                    asynchronous: true
                    source: root.menuEntry.icon
                    implicitSize: 18
                    mipmap: true
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: root.menuEntry.text
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: root.lit ? root.inkOnAccent : root.danger ? ColorUtils.mix(root.accent, Appearance.colors.colInk, 0.75) : Appearance.colors.colOnLayer3
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Loader { // On / off: a switch; one of a few choices: a radio button (made only for those rows)
            active: root.isCheck || root.isRadio
            visible: active
            sourceComponent: root.isCheck ? switchComponent : radioComponent
        }
        MaterialSymbol { // A submenu, or (on the row you're on) where a click goes
            visible: root.menuEntry.hasChildren || (root.lit && !root.isCheck && !root.isRadio)
            text: root.menuEntry.hasChildren ? "chevron_right" : "arrow_forward"
            iconSize: 17
            color: root.lit ? root.inkOnAccent : Appearance.colors.colSubtext
        }
    }
    Component {
        id: switchComponent
        StyledSwitch {
            sizeScale: 0.45
            enabled: false // The row toggles it
            checked: root.menuEntry.checkState === Qt.Checked
        }
    }
    Component {
        id: radioComponent
        StyledRadioButton {
            enabled: false
            padding: 0
            checked: root.menuEntry.checkState === Qt.Checked
        }
    }
}
