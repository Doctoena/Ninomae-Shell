import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/**
 * A dropdown (W4a): a glass capsule with ⇕ in the accent, and a list of neutral rows on a raised
 * surface where the current option is the accent one (its name in accent, a check in an accent squircle),
 * as active items are everywhere else. options: [{ displayName, value }]. value picks the one shown (numbers match within
 * 0.001, so a scale of 1.0 finds 1); fallbackText shows when none matches, e.g. a scale Hyprland rounded.
 * `lit` (a Settings row's): a lit chip like the text boxes (ChipField), an `icon` for what it sets, its name bold and an
 * arrow that turns over while open; open, it brightens a little, with a fine rim and the switch's glow. In an
 * `insetLists` window its chip is the controls' capsule instead (InsetCapsule), 32 px as a CapsuleSlider.
 */
ComboBox {
    id: root
    property var options: []
    property var value // Not currentValue: ComboBox has its own (read-only)
    property string fallbackText: ""
    property bool lit: false
    property string icon: "" // With `lit`
    property bool glow: true // With `lit`: false is a quiet glass capsule till it's opened (an app on the default output)
    property bool accentText: false // With `lit`: its icon and name in the accent (an app sent to another output)
    property bool iconOnly: false // With `lit` and `icon`: a round button of just its icon, its list as wide as ever
    readonly property bool open: popup.visible
    readonly property bool inset: lit && (QsWindow.window?.glass ?? Window.window?.glass ?? false)
        && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    signal selected(var newValue)

    function matches(a, b) {
        return a === b || (typeof a === "number" && typeof b === "number" && Math.abs(a - b) < 0.001);
    }

    model: options
    textRole: "displayName"
    valueRole: "value"
    currentIndex: options.findIndex(o => matches(o.value, root.value))
    displayText: currentIndex >= 0 ? currentText : fallbackText
    // One width for every menu in a section (so they line up), wider when the text needs it
    property real minimumWidth: 160
    implicitWidth: iconOnly ? implicitHeight : Math.max(minimumWidth, contentItem.implicitWidth + (lit ? 24 : 8)) // `lit`: room for its bold text
    implicitHeight: inset ? 32 : lit ? 36 : 38
    readonly property int rowHeight: 34 // A row of the list (2 px apart)

    indicator: MaterialSymbol {
        visible: !root.iconOnly
        x: root.width - width - 12
        y: (root.availableHeight - height) / 2
        text: root.lit ? "expand_more" : "unfold_more"
        color: root.lit ? (root.hovered || root.open ? Appearance.colors.colPrimary : Appearance.colors.colSubtext) : Appearance.colors.colPrimary
        iconSize: 18
        rotation: root.lit && root.open ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }
    contentItem: StyledText {
        visible: !root.iconOnly
        leftPadding: root.lit && root.icon !== "" ? 36 : 16
        rightPadding: 36
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: root.displayText
        color: root.lit && root.accentText ? Appearance.colors.colPrimary : root.lit ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnLayer2
        font.pixelSize: root.lit ? 14 : Appearance.font.pixelSize.small
        font.weight: root.lit ? Font.DemiBold : Font.Normal
    }
    MaterialSymbol { // `lit`: what it sets
        visible: root.lit && root.icon !== ""
        anchors { left: parent.left; leftMargin: root.iconOnly ? (root.width - width) / 2 : 12; verticalCenter: parent.verticalCenter }
        text: root.icon
        iconSize: 17
        fill: root.open || root.accentText ? 1 : 0
        color: root.open || root.accentText ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
    }
    background: root.inset ? insetBackground : root.lit ? litBackground : glassBackground
    InsetCapsule {
        id: insetBackground
        visible: root.inset
        hovered: root.hovered
        active: root.open
    }
    Item { // `lit`: the chip, as a text box's
        id: litBackground
        visible: root.lit && !root.inset
        Rectangle { // The switch's glow, open
            anchors { fill: parent; margins: -3 }
            radius: height / 2
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
            opacity: root.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        Rectangle { // Quiet (glow: false): glass, a shade lighter when pointed at
            visible: !root.glow && !root.open
            anchors.fill: parent
            radius: height / 2
            color: Appearance.ink(root.hovered ? 0.08 : 0.04)
            border { width: 1; color: Appearance.ink(0.1) }
        }
        LitCapsule {
            visible: root.glow || root.open
            anchors.fill: parent
            strength: root.open ? 1.3 : root.hovered ? 1.05 : 0.75
            Behavior on strength { NumberAnimation { duration: 120 } }
        }
        Rectangle { // The rim, open
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.3) }
            opacity: root.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
    }
    Rectangle { // A glass capsule, a shade lighter when pointed at or open
        id: glassBackground
        visible: !root.lit
        radius: height / 2
        color: Appearance.ink(root.down || root.popup.visible || root.hovered ? 0.08 : 0.04)
        border { width: 1; color: root.popup.visible ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) : Appearance.ink(0.1) }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }
    popup: Popup {
        y: root.height + 4
        width: Math.max(root.width, 200) // A narrow menu's list still fits its longer options
        x: root.width - width // Lined up with its right end
        // Opens upward when the list wouldn't fit below (a menu near the bottom of the screen)
        onAboutToShow: {
            const win = root.Window.window;
            const below = win ? win.height - root.mapToItem(null, 0, root.height).y : Infinity;
            // From the option count: the list may not have laid out its rows yet
            const h = Math.min(root.options.length * (root.rowHeight + 2), 300) + 2 * padding;
            y = below < h + 12 ? -h - 4 : root.height + 4;
        }
        padding: 5
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 }
            NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 120; easing.type: Easing.OutCubic }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 90 }
        }
        background: Rectangle { // A step up from what it opens over, with a hairline edge
            color: Appearance.m3colors.m3surfaceContainer
            radius: Appearance.rounding.normal
            border.width: 1
            border.color: ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.4)
        }
        contentItem: ListView {
            clip: true
            spacing: 2
            implicitHeight: Math.min(contentHeight, 300)
            model: root.options
            delegate: Rectangle {
                id: popupItem
                required property var modelData
                required property int index
                readonly property bool current: root.currentIndex === index
                width: ListView.view.width
                height: root.rowHeight
                radius: Appearance.rounding.segment
                // Neutral; hovered a step up. The current one is the accent's: its name and its check
                color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHighest, popupMouseArea.containsMouse ? 0 : 1) // Fades its own tint, not black
                Behavior on color { ColorAnimation { duration: 120 } }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 7
                    spacing: 8
                    StyledText {
                        Layout.fillWidth: true
                        text: popupItem.modelData.displayName
                        elide: Text.ElideRight
                        color: popupItem.current ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer2
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: popupItem.current ? Font.DemiBold : Font.Normal
                    }
                    Rectangle { // The accent squircle, as an active item's
                        visible: popupItem.current
                        implicitWidth: 22; implicitHeight: 22
                        radius: Appearance.rounding.chip
                        color: Appearance.colors.colPrimary
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "check"
                            color: Appearance.colors.colOnPrimary
                            iconSize: 15
                        }
                    }
                }
                MouseArea {
                    id: popupMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.popup.close();
                        root.selected(popupItem.modelData.value);
                    }
                }
            }
        }
    }
}
