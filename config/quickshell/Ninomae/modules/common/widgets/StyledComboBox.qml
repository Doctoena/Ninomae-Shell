import QtQuick
import QtQuick.Window
import QtQuick.Controls
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/**
 * A dropdown: a glass capsule with ⇕ in the accent. options: [{ displayName, value }]. value picks the one shown (numbers match within
 * 0.001, so a scale of 1.0 finds 1); fallbackText shows when none matches, e.g. a scale Hyprland rounded.
 * `lit` (a Settings row's): a lit chip like the text boxes (ChipField), an `icon` for what it sets, its name bold and an
 * arrow that turns over while open. In an `insetLists` window its chip is the controls' capsule instead (InsetCapsule),
 * 32 px as a CapsuleSlider.
 * It's as wide as the option showing (not one width for all: short ones left dead space). Open, the chip stays where it
 * is and a frame grows round it, as Settings' search: the options join on under it as pieces (over it when it opens
 * upward), the chosen one tinted, with a check piece at its end in line with the arrow.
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
    FontMetrics { id: optionMetrics; font.family: textMetrics.font.family; font.pixelSize: Appearance.font.pixelSize.small }
    readonly property real longestText: Math.max(0, ...options.map(o => optionMetrics.advanceWidth(String(o.displayName ?? ""))))
    readonly property real textPadding: (discIcon ? 40 : lit && icon !== "" ? 36 : 16) + 36
    // As wide as the one showing (sized for the longest option, short ones sat in a box of dead space). A Settings
    // section's are matched to the widest (ConfigComboBox). The open list is as wide as its options need
    readonly property real chipText: textMetrics.advanceWidth(displayText)
    readonly property real naturalWidth: iconOnly ? implicitHeight : Math.ceil(chipText + textPadding + (lit ? 6 : 2))
    implicitWidth: iconOnly ? implicitHeight : Math.max(minimumWidth, naturalWidth)
    implicitHeight: discIcon ? 34 : inset ? 32 : lit ? 36 : 38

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
    ComboChipIcon { combo: root; on: root.open || root.accentText }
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
        readonly property real pad: 6 // From the pieces to the frame
        readonly property real gap: 3 // Between pieces
        readonly property real rowStep: 32 + gap
        readonly property real mostHeight: 12 * rowStep
        readonly property real endWidth: 34 // The check's piece, in line with the arrow
        readonly property real roundness: Math.min(root.height / 2, 19) // The outer corners, the chip's own
        // Over the chip and as wide as it (wider when an option needs it, lined up with its right end)
        readonly property real fullWidth: Math.max(root.width, Math.min(Math.ceil(root.longestText) + 28 + endWidth + gap, 360))
        // All of the options when there's room, else as many as fit and half of one more, to show that it scrolls
        property real room: 400
        readonly property real allHeight: root.options.length * rowStep - gap
        readonly property real listHeight: {
            const most = Math.min(room, mostHeight);
            return allHeight <= most ? allHeight : Math.max(1, Math.floor(most / rowStep - 0.5)) * rowStep + rowStep / 2;
        }
        property bool upward: false
        property real reveal: 0 // 0 = the chip, 1 = the whole list: the frame unrolls from round the chip and back
        readonly property real shownWidth: root.width + (fullWidth - root.width) * reveal
        width: shownWidth + pad * 2
        x: root.width - shownWidth - pad
        y: upward ? root.height - height + pad : -pad
        height: root.height + pad * 2 + (listHeight + gap) * reveal
        padding: 0
        onAboutToShow: {
            // Upward when the list doesn't fit below and there's more room above (near the bottom of the window)
            const win = root.Window.window;
            const top = root.mapToItem(null, 0, 0).y, rest = pad + gap + 8;
            const below = win ? win.height - top - root.height - rest : Infinity, above = top - rest;
            upward = below < Math.min(allHeight, mostHeight) && above > below;
            room = upward ? above : below;
            // The chosen one in sight, with a few before it. Whole rows from the top, so none is cut under the chip.
            // Later: ComboBox puts the chosen one at the top itself as it opens, so a long list started at its end
            Qt.callLater(() => {
                const last = allHeight - listHeight;
                const first = Math.max(0, Math.min(root.currentIndex - 3, Math.floor(last / rowStep)));
                // The very last one: the end, to show all of it
                optionList.contentY = root.currentIndex === root.options.length - 1 ? Math.max(0, last) : first * rowStep;
            });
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
        background: Item {
            StyledRectangularShadow { target: frame }
            Rectangle { // Near solid: Hyprland's blur is behind the window, so what it opens over would show through sharp
                id: frame
                anchors.fill: parent
                radius: menu.roundness + menu.pad
                color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.03)
                border { width: 1; color: Appearance.ink(0.12) }
            }
        }
        contentItem: Item {
            FlatPiece { // The chip: what it sets, the value, the arrow turned over
                id: head
                lit: true
                hovered: headArea.containsMouse
                x: menu.pad
                y: menu.upward ? parent.height - height - menu.pad : menu.pad
                width: menu.shownWidth
                height: root.height
                readonly property real joinRadius: menu.roundness - (menu.roundness - 5) * menu.reveal // Towards the options
                topLeftRadius: menu.upward ? joinRadius : menu.roundness
                topRightRadius: topLeftRadius
                bottomLeftRadius: menu.upward ? menu.roundness : joinRadius
                bottomRightRadius: bottomLeftRadius
                Item { // Right over the chip (the frame can be wider), so nothing moves as it opens
                    id: headChip
                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                    width: root.width
                    ComboChipIcon { combo: root; on: true }
                    MaterialSymbol {
                        visible: !root.iconOnly
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        text: menu.upward ? "expand_more" : "expand_less"
                        iconSize: 18
                        color: Appearance.colors.colPrimary
                    }
                }
                StyledText { // Beside the icon. An `iconOnly` chip has no name: it comes in as the frame widens
                    anchors {
                        left: root.iconOnly ? parent.left : headChip.left; leftMargin: root.iconOnly ? 14 : root.textPadding - 36
                        right: root.iconOnly ? headChip.left : headChip.right; rightMargin: root.iconOnly ? 4 : 36
                        verticalCenter: parent.verticalCenter
                    }
                    opacity: root.iconOnly ? menu.reveal : 1
                    elide: Text.ElideRight
                    text: root.displayText
                    font.pixelSize: root.contentItem.font.pixelSize
                    font.weight: root.contentItem.font.weight
                    color: Appearance.colors.colOnLayer1
                }
                MouseArea { id: headArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: menu.close() }
            }
            Item { // The frame's growing edge uncovers the options, at full size from the start (they don't re-lay out each frame)
                x: menu.pad
                width: menu.shownWidth
                y: menu.upward ? menu.pad : head.y + head.height + menu.gap
                height: Math.max(0, parent.height - menu.pad * 2 - head.height - menu.gap)
                clip: true
                ListView {
                    id: optionList
                    x: parent.width - width
                    y: menu.upward ? parent.height - height : 0
                    width: menu.fullWidth
                    height: menu.listHeight
                    opacity: Math.min(1, menu.reveal * 1.6)
                    spacing: menu.gap
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.open ? root.options : [] // Built as it opens: a page's closed menus cost nothing
                    delegate: Item {
                        id: option
                        required property var modelData
                        required property int index
                        readonly property bool current: root.currentIndex === index
                        readonly property real topRadius: menu.upward && index === 0 ? menu.roundness : 5
                        readonly property real footRadius: !menu.upward && index === root.options.length - 1 ? menu.roundness : 5
                        width: ListView.view.width
                        height: menu.rowStep - menu.gap
                        FlatPiece {
                            id: body
                            width: parent.width - (option.current ? menu.endWidth + menu.gap : 0)
                            height: parent.height
                            lit: option.current
                            hovered: optionArea.containsMouse
                            topLeftRadius: option.topRadius
                            bottomLeftRadius: option.footRadius
                            topRightRadius: option.current ? 5 : option.topRadius
                            bottomRightRadius: option.current ? 5 : option.footRadius
                            StyledText {
                                anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                elide: Text.ElideRight
                                text: option.modelData.displayName
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnLayer1
                            }
                        }
                        FlatPiece { // The chosen one's check
                            visible: option.current
                            anchors.right: parent.right
                            width: menu.endWidth
                            height: parent.height
                            lit: true
                            hovered: optionArea.containsMouse
                            topRightRadius: option.topRadius
                            bottomRightRadius: option.footRadius
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "check"
                                iconSize: 17
                                color: Appearance.colors.colPrimary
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
}
