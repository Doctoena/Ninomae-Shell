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
 * It's as wide as the option showing (not one width for all: short ones left dead space). It opens over itself: a round
 * card unrolls from the value, the chosen option right where it was (or as near as the window lets it), the others above
 * and under it as plain rows. The chosen one and the one pointed at are capsules, its check where the arrow was.
 */
ComboBox {
    id: root
    property var options: []
    property var value // Not currentValue: ComboBox has its own (read-only)
    property string fallbackText: ""
    property bool lit: false
    property string icon: "" // With `lit`
    property bool accentText: false // With `lit`: its icon and name in the accent (an app sent to another output)
    property bool iconOnly: false // With `lit` and `icon`: a round button of just its icon, its list as wide as ever
    // A piece (the launcher's lit look): no rim, a flat capsule
    property bool piece: false
    property bool bare: false // With `piece`: just its value and arrow, on a card that opens it when clicked
    property bool endAligned: false // Its value beside the arrow, in a chip wider than it
    readonly property bool open: popup.visible
    readonly property bool inset: lit && (QsWindow.window?.glass ?? Window.window?.glass ?? false)
        && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    // With an icon there: a piece, the icon in a disc
    readonly property bool discIcon: inset && icon !== "" && !iconOnly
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
    FontMetrics { // The options' own font, axes and all: without them it measured short, and the longest was cut off
        id: optionMetrics
        font { family: Appearance.font.family.main; pixelSize: Appearance.font.pixelSize.small; variableAxes: Appearance.font.variableAxes.main }
    }
    readonly property real textStart: bare && !endAligned ? 12 : textPadding - 36
    // Only measured for a menu that's open: a page of them made ahead costs nothing
    readonly property real longestText: !open ? 0 : Math.max(0, ...options.map(o => optionMetrics.advanceWidth(String(o.displayName ?? ""))))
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
        leftPadding: root.textStart
        rightPadding: 36
        horizontalAlignment: root.endAligned ? Text.AlignRight : Text.AlignLeft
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
        LitCapsule {
            anchors.fill: parent
            strength: root.open ? 1.3 : root.hovered ? 1.05 : 0.75
            Behavior on strength { NumberAnimation { duration: 120 } }
        }
    }
    Rectangle { // A glass capsule, a shade lighter when pointed at or open
        id: glassBackground
        visible: !root.lit
        radius: height / 2
        color: root.bare ? "transparent" : root.piece && root.open ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
            : Appearance.ink(root.down || root.open || root.hovered ? 0.08 : root.piece ? 0.045 : 0.04)
        border { width: root.piece ? 0 : 1; color: root.open ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) : Appearance.ink(0.1) }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }
    popup: Popup {
        id: menu
        readonly property real pad: 6 // From the rows to the card's edge
        readonly property real gap: 3 // Between rows
        readonly property real rowHeight: 32
        readonly property real rowStep: rowHeight + gap
        readonly property real mostHeight: 12 * rowStep
        readonly property real edge: 8 // Kept from the window's top and foot
        readonly property real textStart: root.iconOnly || root.endAligned ? 14 : root.textStart
        // Over the chip and as wide as it (wider when an option needs it, lined up with its right end)
        readonly property real fullWidth: Math.max(root.width, Math.min(Math.ceil(root.longestText) + textStart + 40, 380))
        // All of the options when there's room, else as many as fit and half of one more, to show that it scrolls
        property real room: 400
        readonly property real allHeight: root.options.length * rowStep - gap
        readonly property real listHeight: {
            const most = Math.min(room, mostHeight);
            return allHeight <= most ? allHeight : Math.max(1, Math.floor(most / rowStep - 0.5)) * rowStep + rowStep / 2;
        }
        // Where the chosen row is over the chip, and where the card goes once it's out: that much higher, inside the window
        readonly property real chipY: Math.round((root.height - rowHeight) / 2) - pad
        property real chosenY: 0 // The chosen row's place in the list, as scrolled
        property real openY: 0
        property real reveal: 0 // 0 = just the chosen row, 1 = the whole list: the card unrolls from the value and back
        readonly property real shownWidth: root.width + (fullWidth - root.width) * reveal
        width: shownWidth + pad * 2
        height: rowHeight + (listHeight - rowHeight) * reveal + pad * 2
        x: root.width - shownWidth - pad
        y: chipY + (openY - chipY) * reveal
        padding: 0
        onAboutToShow: {
            const win = root.Window.window;
            const top = root.mapToItem(null, 0, 0).y;
            room = win ? win.height - (edge + pad) * 2 : Infinity;
            // The chosen one in sight, with a few before it. Whole rows from the top, or the very end for the last one
            const index = Math.max(0, root.currentIndex), last = allHeight - listHeight;
            const scroll = index === root.options.length - 1 ? Math.max(0, last)
                : Math.max(0, Math.min(index - 3, Math.floor(last / rowStep))) * rowStep;
            chosenY = index * rowStep - scroll;
            const full = listHeight + pad * 2, wanted = chipY - chosenY;
            openY = win ? Math.max(edge - top, Math.min(wanted, win.height - edge - full - top)) : wanted;
            // Later: ComboBox puts the chosen one at the top itself as it opens, so a long list started at its end
            Qt.callLater(() => { optionList.contentY = scroll; });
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
                radius: menu.rowHeight / 2 + menu.pad
                color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.03)
                border { width: 1; color: Appearance.ink(0.12) }
            }
        }
        contentItem: Item {
            Item { // The card's growing edges uncover the options, at full size from the start (they don't re-lay out each frame)
                anchors { fill: parent; margins: menu.pad }
                clip: true
                ListView {
                    id: optionList
                    x: parent.width - width
                    y: -menu.chosenY * (1 - menu.reveal) // The chosen one stays put while the rest unrolls round it
                    width: menu.fullWidth
                    height: menu.listHeight
                    spacing: menu.gap
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.open ? root.options : [] // Built as it opens: a page's closed menus cost nothing
                    delegate: Rectangle {
                        id: option
                        required property var modelData
                        required property int index
                        readonly property bool current: root.currentIndex === index
                        readonly property bool hovered: optionArea.containsMouse
                        width: ListView.view.width
                        height: menu.rowHeight
                        radius: height / 2
                        color: current ? ColorUtils.transparentize(Appearance.colors.colPrimary, hovered ? 0.76 : 0.8) : Appearance.ink(hovered ? 0.1 : 0)
                        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                        StyledText { // In line with the chip's value, on the side it's on
                            anchors { left: parent.left; leftMargin: menu.textStart; right: parent.right; rightMargin: 36; verticalCenter: parent.verticalCenter }
                            horizontalAlignment: root.endAligned ? Text.AlignRight : Text.AlignLeft
                            elide: Text.ElideRight
                            text: option.modelData.displayName
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: option.current ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                        }
                        MaterialSymbol { // Where the arrow was
                            visible: option.current
                            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            text: "check"
                            iconSize: 18
                            color: Appearance.colors.colPrimary
                        }
                        MouseArea {
                            id: optionArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { // The chosen one again: just closes
                                menu.close();
                                if (!option.current) root.selected(option.modelData.value);
                            }
                        }
                    }
                }
            }
        }
    }
}
