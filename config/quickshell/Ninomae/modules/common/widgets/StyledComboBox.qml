import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/**
 * A dropdown: a glass capsule with ⇕ in the accent, and a list of neutral rows on a raised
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
    // A piece (the launcher's lit look): no rim, joined to the pieces beside it (their sides 5 px round, -1 for round)
    property bool piece: false
    property real pieceLeftRadius: -1
    property real pieceRightRadius: -1
    readonly property bool open: popup.visible
    readonly property bool inset: lit && (QsWindow.window?.glass ?? Window.window?.glass ?? false)
        && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    // A `pieceRows` window (the control centre): a piece, its icon in a disc
    readonly property bool discIcon: inset && (QsWindow.window?.pieceRows ?? Window.window?.pieceRows ?? false) && icon !== "" && !iconOnly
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
    implicitHeight: discIcon ? 34 : inset ? 32 : lit ? 36 : 38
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
        leftPadding: root.discIcon ? 40 : root.lit && root.icon !== "" ? 36 : 16
        rightPadding: 36
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: root.displayText
        color: root.lit && root.accentText ? Appearance.colors.colPrimary : root.lit ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnLayer2
        font.pixelSize: root.discIcon ? Appearance.font.pixelSize.small : root.lit ? 14 : Appearance.font.pixelSize.small
        font.weight: root.lit && !root.discIcon ? Font.DemiBold : Font.Normal
    }
    Rectangle { // `discIcon`: the icon's disc
        visible: root.discIcon
        anchors { left: parent.left; leftMargin: 3; verticalCenter: parent.verticalCenter }
        width: 28; height: 28; radius: 14
        color: root.open || root.accentText ? Appearance.colors.colPrimary : Appearance.ink(0.1)
    }
    MaterialSymbol { // `lit`: what it sets
        visible: root.lit && root.icon !== ""
        anchors { left: parent.left; leftMargin: root.iconOnly ? (root.width - width) / 2 : root.discIcon ? 3 + (28 - width) / 2 : 12; verticalCenter: parent.verticalCenter }
        text: root.icon
        iconSize: root.discIcon ? 16 : 17
        fill: root.open || root.accentText ? 1 : 0
        color: root.discIcon ? (root.open || root.accentText ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1)
            : root.open || root.accentText ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
    }
    background: root.discIcon ? pieceBackground : root.inset ? insetBackground : root.lit ? litBackground : glassBackground
    Rectangle { // `discIcon`: a piece
        id: pieceBackground
        visible: root.discIcon
        anchors.fill: parent
        radius: height / 2
        color: root.open ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(root.hovered ? 0.11 : 0.07)
    }
    InsetCapsule {
        id: insetBackground
        visible: root.inset && !root.discIcon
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
        topLeftRadius: root.pieceLeftRadius >= 0 ? root.pieceLeftRadius : radius; bottomLeftRadius: topLeftRadius
        topRightRadius: root.pieceRightRadius >= 0 ? root.pieceRightRadius : radius; bottomRightRadius: topRightRadius
        color: root.piece ? (root.popup.visible ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(root.down || root.hovered ? 0.08 : 0.045))
            : Appearance.ink(root.down || root.popup.visible || root.hovered ? 0.08 : 0.04)
        border { width: root.piece ? 0 : 1; color: root.popup.visible ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) : Appearance.ink(0.1) }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }
    popup: Popup {
        id: menu
        readonly property real windowScale: root.QsWindow.window?.uiScale ?? 1
        y: root.height + 4
        width: Math.max(root.width, 200) // A narrow menu's list still fits its longer options
        x: root.width - width // Lined up with its right end
        // On its own layer, so a window drawn a size up (the control centre's uiScale) scales it to match, from the
        // corner by the box
        scale: windowScale
        transformOrigin: y < 0 ? Popup.BottomRight : Popup.TopRight
        // Opens upward when the list wouldn't fit below (a menu near the bottom of the screen)
        onAboutToShow: {
            const win = root.Window.window;
            const below = win ? win.height - root.mapToItem(null, 0, root.height).y : Infinity;
            // From the option count: the list may not have laid out its rows yet
            const h = Math.min(root.options.length * (root.rowHeight + 2), 300) + 2 * padding;
            y = below < h * windowScale + 12 ? -h - 4 : root.height + 4;
        }
        padding: 10 // The well's 6 and 4 round the rows
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 }
            NumberAnimation { property: "scale"; from: 0.96 * menu.windowScale; to: menu.windowScale; duration: 120; easing.type: Easing.OutCubic }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 90 }
        }
        // As Settings' search menu: glass, the options in a well, the chosen one lit. Near solid: Hyprland's blur is
        // behind the window, so what the menu opens over would show through sharp
        background: Rectangle {
            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.04)
            radius: Appearance.rounding.large
            border { width: 1; color: Appearance.ink(0.12) }
            EdgeLight {
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 24; rightMargin: 24 }
                strength: 0.3
            }
            GlassWell {
                anchors { fill: parent; margins: 6 }
                radius: Appearance.rounding.large - 6
            }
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
                radius: Appearance.rounding.inWell
                // The current one lit in the accent with its check; the rest soft when pointed at
                color: current ? (popupMouseArea.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
                    : popupMouseArea.containsMouse ? Appearance.colors.colWellRowHover : ColorUtils.transparentize(Appearance.colors.colWellRowHover, 1)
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
                        color: popupItem.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: popupItem.current ? Font.DemiBold : Font.Normal
                    }
                    MaterialSymbol { // Its check
                        visible: popupItem.current
                        Layout.rightMargin: 3
                        text: "check"
                        color: Appearance.colors.colOnPrimary
                        iconSize: 17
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
