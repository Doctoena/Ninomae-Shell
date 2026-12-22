import QtQuick
import QtQuick.Window
import QtQuick.Controls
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
 * arrow that turns over while open. In an `insetLists` window its chip is the controls' capsule instead (InsetCapsule),
 * 32 px as a CapsuleSlider.
 * It's as wide as the option showing (not one width for all: short ones left dead space). Open, the chip grows into its
 * list as one lit piece: the chip's value on top (at the foot when it opens upward), then the options, each with a radio
 * ring at the end, the chosen one tinted in the accent with a fine rim and a dot in its ring.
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
    function valueIndex() { return options.findIndex(o => matches(o.value, root.value)); }
    currentIndex: valueIndex()
    // ComboBox picks the first option itself when a list arrives (one loaded in the background, the keyboard layouts),
    // which cut the link to the value and showed the wrong one: linked again whenever the list changes
    onCountChanged: Qt.callLater(() => { root.currentIndex = Qt.binding(() => root.valueIndex()); })
    displayText: currentIndex >= 0 ? currentText : fallbackText
    // minimumWidth can make it wider
    property real minimumWidth: 0
    leftPadding: 0 // The style's own kept room for the arrow besides the text's padding: short text was cut off
    rightPadding: 0
    FontMetrics { id: textMetrics; font: root.contentItem.font }
    readonly property real longestText: Math.max(textMetrics.advanceWidth(fallbackText),
        ...options.map(o => textMetrics.advanceWidth(String(o.displayName ?? ""))))
    // The closed lit chip's fine glass rim (LitCapsule's border at that strength: a light theme's accent is stronger, so less)
    function glassRim(strength) {
        return ColorUtils.transparentize(Appearance.colors.colPrimary, 1 - 0.25 * (Appearance.m3colors.darkmode ? strength : 0.45));
    }
    readonly property real textPadding: (discIcon ? 40 : lit && icon !== "" ? 36 : 16) + 36
    // As wide as the one showing (sized for the longest option, short ones sat in a box of dead space). A Settings
    // section's are matched to the widest (ConfigComboBox). The open list is as wide as its options need
    readonly property real chipText: textMetrics.advanceWidth(displayText)
    readonly property real naturalWidth: iconOnly ? implicitHeight : Math.ceil(chipText + textPadding + (lit ? 6 : 2))
    implicitWidth: iconOnly ? implicitHeight : Math.max(minimumWidth, naturalWidth)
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
        leftPadding: root.textPadding - 36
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
        // Grown out of the chip: over it, its own width (wider when an option needs it, lined up with its right end)
        readonly property real listHeight: Math.min(root.options.length * (root.rowHeight + 2) - 2, 300) + 12
        readonly property real fullWidth: Math.max(root.width, Math.min(root.longestText + 76, 360))
        property bool upward: false
        property real reveal: 0 // 0 = the chip, 1 = the whole list: the piece unrolls out of the chip and back
        width: root.width + (fullWidth - root.width) * reveal
        x: root.width - width
        y: upward ? root.height - height : 0
        height: root.height + listHeight * reveal
        padding: 0
        clip: true
        // Opens upward when the list wouldn't fit below (a menu near the bottom of the window)
        onAboutToShow: {
            const win = root.Window.window;
            const below = win ? win.height - root.mapToItem(null, 0, 0).y : Infinity;
            upward = below < root.height + listHeight + 8;
        }
        // Quick to start, soft to settle. It starts over the chip, so it only needs a moment to fade in
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 70 }
            NumberAnimation { property: "reveal"; from: 0; to: 1; duration: 230; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel }
        }
        exit: Transition {
            NumberAnimation { property: "reveal"; to: 0; duration: 150; easing.type: Easing.OutCubic }
            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation { property: "opacity"; to: 0; duration: 60 }
            }
        }
        // One piece, near solid (Hyprland's blur is behind the window, so what it opens over would show through
        // sharp), the closed chip's fine glass rim, the chip's part tinted
        background: Item {
            Rectangle {
                anchors.fill: parent
                radius: Math.min(root.height / 2, 18)
                color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.03)
                border { width: 1; color: root.glassRim(0.75) }
            }
            Rectangle { // The chip's part: tinted in the accent, as the chosen row (its outer corners the piece's)
                readonly property real r: Math.min(root.height / 2, 18) - 1
                x: 1; width: parent.width - 2
                y: menu.upward ? parent.height - root.height : 1
                height: root.height - 1
                topLeftRadius: menu.upward ? 0 : r; topRightRadius: topLeftRadius
                bottomLeftRadius: menu.upward ? r : 0; bottomRightRadius: bottomLeftRadius
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
            }
            EdgeLight {
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1; leftMargin: 28; rightMargin: 28 }
                strength: 0.45
            }
            Rectangle { // Between the chip's part and the list
                x: 14; width: parent.width - 28; height: 1
                y: menu.upward ? parent.height - root.height : root.height
                color: Appearance.ink(0.1)
            }
        }
        contentItem: Item {
            Item { // The chip's part: what it sets, the value, the arrow turned over
                id: menuHead
                x: parent.width - width // Right over the chip (the piece can be wider), so nothing moves as it opens
                width: root.width
                height: root.height
                y: menu.upward ? parent.height - height : 0
                MaterialSymbol {
                    visible: root.icon !== ""
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.icon
                    iconSize: 17
                    fill: 1
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    anchors { left: parent.left; leftMargin: root.icon !== "" ? 36 : 16; right: headArrow.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight
                    text: root.displayText
                    font.pixelSize: root.contentItem.font.pixelSize
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }
                MaterialSymbol {
                    id: headArrow
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    text: menu.upward ? "expand_more" : "expand_less"
                    iconSize: 18
                    color: Appearance.colors.colPrimary
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: menu.close() }
            }
            ListView { // At full size from the start, held against the chip's part: the piece's growing edges uncover it (rows don't re-lay out each frame)
                x: parent.width - menu.fullWidth + 5
                y: menu.upward ? parent.height - root.height - menu.listHeight + 6 : root.height + 6
                opacity: Math.min(1, menu.reveal * 1.6)
                width: menu.fullWidth - 10
                height: menu.listHeight - 12
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.options
                Component.onCompleted: positionViewAtIndex(Math.max(0, root.currentIndex), ListView.Contain)
                delegate: Item {
                    id: option
                    required property var modelData
                    required property int index
                    readonly property bool current: root.currentIndex === index
                    width: ListView.view.width
                    height: root.rowHeight
                    Rectangle { // Chosen: tinted in the accent with the chip's glass rim. Soft when pointed at
                        anchors.fill: parent
                        radius: height / 2
                        color: option.current ? ColorUtils.transparentize(Appearance.colors.colPrimary, optionArea.containsMouse ? 0.76 : 0.82)
                            : optionArea.containsMouse ? Appearance.ink(0.08) : "transparent"
                        border { width: option.current ? 1 : 0; color: root.glassRim(optionArea.containsMouse ? 1.05 : 0.75) }
                        Behavior on color { ColorAnimation { duration: 110 } }
                    }
                    StyledText {
                        anchors { left: parent.left; leftMargin: 14; right: ring.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: option.modelData.displayName
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer1
                    }
                    Rectangle { // A radio ring at the end, a dot in it for the chosen one
                        id: ring
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        width: 18; height: 18; radius: 9
                        color: "transparent"
                        border { width: 1.5; color: option.current ? Appearance.colors.colPrimary : optionArea.containsMouse ? Appearance.ink(0.45) : Appearance.ink(0.3) }
                        Behavior on border.color { ColorAnimation { duration: 110 } }
                        Rectangle {
                            anchors.centerIn: parent
                            width: option.current ? 10 : 0; height: width; radius: width / 2
                            color: Appearance.colors.colPrimary
                            Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                        }
                    }
                    MouseArea {
                        id: optionArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            menu.close();
                            root.selected(option.modelData.value);
                        }
                    }
                }
            }
        }
    }
}
