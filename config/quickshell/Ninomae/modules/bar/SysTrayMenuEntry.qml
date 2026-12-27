pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

/**
 * One row of a tray icon's menu, on the menu's entries card, 32 px. The row you're on is the menu's gliding solid
 * accent row (SysTrayMenu), its name and arrow in the ink for it; a submenu has a ›. On/off entries are switches, the row lit while
 * it's on; choices radio buttons, on the right. "Quit" / "Exit" are red (in a submenu: the top level's is at the
 * menu's foot). Entries the app greys out stay dim. One of Steam's games has its icon, or its first letter, and says
 * when it isn't ready to play. Pointed at, what a click does.
 */
RippleButton {
    id: root
    required property QsMenuEntry menuEntry
    property bool forceIconColumn: false
    property string symbol: "" // For an entry that comes without an icon (SysTrayMenu)
    property bool isGame: false
    property var game: null // { icon, state }, null when it isn't known
    readonly property bool missing: game?.state === "missing"
    readonly property string note: {
        if (!isGame) return "";
        const state = game?.state ?? "";
        if (lit && ["", "waiting", "missing"].includes(state)) return missing ? Translation.tr("Install") : Translation.tr("Play");
        return ({ missing: Translation.tr("Not installed"), installing: Translation.tr("Installing"),
            updating: Translation.tr("Updating"), waiting: Translation.tr("Update waiting") })[state] ?? "";
    }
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
    // Without what only shows on the row you're on, nor the note: the menu would change its width as you go. The name gives way
    implicitWidth: Math.max(240, contentItem.implicitWidth + 28 - (noteText.visible ? noteText.implicitWidth + 10 : 0)
        - (arrow.visible && !menuEntry.hasChildren ? arrow.implicitWidth + 10 : 0))
    implicitHeight: 32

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
            visible: root.hasIcon || root.isGame || root.forceIconColumn
            implicitWidth: 20
            implicitHeight: 20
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
            MaterialSymbol {
                visible: root.symbol !== "" && !root.isGame
                anchors.centerIn: parent
                text: root.symbol
                iconSize: 18
                fill: 1
                color: root.lit ? root.inkOnAccent : Appearance.colors.colSubtextGlass
            }
            Loader {
                anchors.fill: parent
                active: root.isGame
                sourceComponent: ClippingRectangle {
                    radius: 6
                    color: root.lit ? ColorUtils.transparentize(root.inkOnAccent, 0.85) : Appearance.ink(0.12)
                    StyledText {
                        visible: picture.status !== Image.Ready
                        anchors.centerIn: parent
                        text: (root.menuEntry.text ?? "").charAt(0).toUpperCase()
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: Font.DemiBold
                        color: root.lit ? root.inkOnAccent : Appearance.colors.colOnLayer0
                    }
                    Image {
                        id: picture
                        anchors.fill: parent
                        asynchronous: true
                        mipmap: true
                        source: root.game?.icon ? "file://" + root.game.icon : ""
                    }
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
        StyledText { // A game that isn't ready, or what a click on it does
            id: noteText
            visible: root.note !== ""
            text: root.note
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: root.lit ? root.inkOnAccent : Appearance.colors.colSubtextGlass
        }
        Loader { // On / off: a switch; one of a few choices: a radio button (made only for those rows)
            active: root.isCheck || root.isRadio
            visible: active
            sourceComponent: root.isCheck ? switchComponent : radioComponent
        }
        MaterialSymbol { // A submenu, or (on the row you're on) where a click goes
            id: arrow
            visible: root.menuEntry.hasChildren || (root.lit && !root.isCheck && !root.isRadio)
            text: root.menuEntry.hasChildren ? "chevron_right" : !root.isGame ? "arrow_forward" : root.missing ? "download" : "play_arrow"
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
