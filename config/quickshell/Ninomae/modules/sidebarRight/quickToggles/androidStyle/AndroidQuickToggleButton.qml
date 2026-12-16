import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
/**
 * A quick toggle on the sidebar's controls well (AndroidQuickPanel, W3). Wide: one capsule, a small round icon,
 * the name over the state, and a small faded › at its end that opens its page in the control centre. Tinted while in
 * use, its icon on a solid accent with a soft glow; on but idle, the icon on the accent tint; off, grey.
 * Small: the icon alone, one of its row's joined pieces (round at the row's ends), tinted with the icon filled in the
 * accent when on; while editing, its own capsule. A shade when pointed at. Clicking toggles; a right click also opens
 * the page (GroupButton's altAction), the › is the visible way. In edit mode: click turns it on or off, right-click
 * changes its size, drag moves it.
 */
GroupButton {
    id: root
    // The Repeater fills index and modelData; chooser is the AndroidToggleDelegateChooser that made this tile
    required property int index
    required property var modelData
    required property var chooser
    readonly property var buttonData: modelData
    readonly property bool expandedSize: modelData.size > 1
    required property string buttonIcon
    required property string name
    required property var mainAction
    property string statusText: toggled ? Translation.tr("On") : Translation.tr("Off")
    readonly property bool editMode: chooser.editMode
    readonly property var panel: chooser.panel
    // A segment of its row's capsule (not while editing, nor in the unused list)
    readonly property bool strip: !expandedSize && !editMode && !chooser.unused
    readonly property bool lastInRow: index >= (parent?.items?.length ?? 0) - 1
    readonly property bool piece: strip || expandedSize // Drawn as a joined piece (not a capsule of its own)

    // Dragged in edit mode: it follows the pointer, a little larger, over everything else; where it would land
    // shows as an accent line beside the tile there. Over the unused toggles it fades: let go to take it out
    readonly property bool dragging: editModeInteraction.dragging
    property real dragX: 0
    property real dragY: 0
    transform: Translate { x: root.dragX; y: root.dragY }
    scale: dragging ? 1.05 : 1
    Behavior on scale { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
    z: dragging ? 10 : 0
    readonly property bool isDropTarget: !!panel && panel.dragType !== "" && panel.dragType !== buttonData.type
        && panel.dropType === buttonData.type
    readonly property bool leaving: dragging && !!panel && panel.dropUnused && !chooser.unused
    signal openMenu()

    bounce: false
    baseWidth: chooser.cellWidth
    baseHeight: chooser.cellHeight
    implicitWidth: baseWidth
    implicitHeight: baseHeight
    padding: 0
    // The capsule's own fill is drawn below; these are the shade over it when pointed at or pressed
    colBackground: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 1)
    colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.94)
    colBackgroundActive: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.88)
    colBackgroundToggled: colBackground
    colBackgroundToggledHover: colBackgroundHover
    colBackgroundToggledActive: colBackgroundActive
    property bool inUse: toggled // A wide one's disc is solid only while in use, the accent tint while on but idle (A2)
    readonly property bool lit: toggled && (inUse || !expandedSize) // Its piece tinted
    property color colText: toggled ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
    readonly property bool hasMenu: expandedSize && !!altAction

    opacity: appeared ? (leaving ? 0.45 : 1) : 0
    property bool appeared: false
    Component.onCompleted: appeared = true
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    onClicked: root.mainAction()

    background: Item {
        // Small ones fill a fixed cell: the capsule sits 3 px in from each side, so neighbours are 6 px apart
        anchors { fill: parent; leftMargin: root.piece ? 0 : 3; rightMargin: root.piece ? 0 : 3 }
        anchors.topMargin: root.piece ? 0 : (parent.height - 38) / 2
        anchors.bottomMargin: anchors.topMargin
        Rectangle { // The piece: a small one in its row, or a wide one's whole capsule
            id: pieceShape
            visible: root.piece
            readonly property real round: height / 2
            readonly property real leftRadius: root.expandedSize || root.index === 0 ? round : 6
            readonly property real rightRadius: root.expandedSize || root.lastInRow ? round : 6
            width: parent.width
            height: parent.height
            topLeftRadius: leftRadius
            bottomLeftRadius: leftRadius
            topRightRadius: rightRadius
            bottomRightRadius: rightRadius
            color: root.lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8) : Appearance.ink(0.04)
            border { width: 1; color: root.lit ? "transparent" : Appearance.ink(0.09) }
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            Rectangle { // The shade when pointed at or pressed
                anchors.fill: parent
                topLeftRadius: pieceShape.leftRadius
                bottomLeftRadius: pieceShape.leftRadius
                topRightRadius: pieceShape.rightRadius
                bottomRightRadius: pieceShape.rightRadius
                color: root.color
            }
        }
        LitCapsule { // Editing, a small one: its own capsule, lit when on
            visible: !root.piece
            anchors.fill: parent
            opacity: root.toggled ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
        }
        Rectangle { // Editing, a small one: off, a faint glass outline; on and off, the shade when pointed at
            visible: !root.piece
            anchors.fill: parent
            radius: height / 2
            color: root.toggled ? root.color : Qt.tint(Appearance.ink(0.03), root.color)
            border { width: 1; color: root.toggled ? "transparent" : Appearance.ink(0.1) }
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        }
    }

    contentItem: RowLayout {
        id: contentItem
        spacing: 10
        anchors {
            fill: parent
            leftMargin: root.expandedSize ? 7 : 9
            rightMargin: root.hasMenu ? 0 : 9
        }
        Item { visible: !root.expandedSize; Layout.fillWidth: true } // A small one: the icon centred
        // Wide: the icon on a round, solid accent with a soft glow in use, the accent tint while on but idle, grey when off
        Rectangle {
            visible: root.expandedSize
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 34
            implicitHeight: 34
            radius: width / 2
            color: root.toggled && root.inUse ? Appearance.colors.colPrimary
                : root.toggled ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
                : ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.92)
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            Rectangle { // The glow
                z: -1
                anchors.centerIn: parent
                width: parent.width + 5
                height: width
                radius: width / 2
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                opacity: root.toggled && root.inUse ? 1 : 0
                Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
            }
            MaterialSymbol {
                anchors.centerIn: parent
                fill: 1
                iconSize: 18
                color: root.toggled && root.inUse ? Appearance.colors.colOnPrimary
                    : root.toggled ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
                text: root.buttonIcon
            }
        }
        // Small: the icon alone, in the accent and filled when on
        MaterialSymbol {
            visible: !root.expandedSize
            Layout.alignment: Qt.AlignVCenter
            fill: root.toggled ? 1 : 0
            iconSize: 18
            color: root.toggled ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
            text: root.buttonIcon
        }
        ColumnLayout { // A wide one: its name over its state
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            visible: root.expandedSize
            spacing: -2
            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: root.lit ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
                elide: Text.ElideRight
                text: root.name
            }
            StyledText {
                visible: root.statusText !== ""
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.lit ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.25) : Appearance.colors.colSubtextGlass
                elide: Text.ElideRight
                text: root.statusText
            }
        }
        Item { visible: !root.expandedSize; Layout.fillWidth: true }
        // Opens the tile's page: the capsule's end
        Loader {
            Layout.alignment: Qt.AlignVCenter
            Layout.fillHeight: true
            visible: root.hasMenu
            active: visible
            sourceComponent: MouseArea {
                id: menuArea
                implicitWidth: 38
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.altAction()
                Rectangle { // The end's shade when pointed at
                    anchors.fill: parent
                    topLeftRadius: 0
                    bottomLeftRadius: 0
                    topRightRadius: height / 2
                    bottomRightRadius: height / 2
                    color: ColorUtils.transparentize(Appearance.colors.colOnLayer3, menuArea.containsPress ? 0.88 : menuArea.containsMouse ? 0.94 : 1)
                    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "chevron_right"
                    iconSize: 17
                    opacity: menuArea.containsMouse ? 1 : 0.55
                    color: root.lit ? Appearance.colors.colPrimary : Appearance.colors.colSubtextGlass
                    Behavior on opacity { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                }
            }
        }
    }

    Rectangle { // Where a dragged tile would land: before or after this one
        visible: root.isDropTarget
        width: 3
        height: parent.height - 12
        radius: 2
        anchors.verticalCenter: parent.verticalCenter
        x: root.panel?.dropBefore ? -3.5 : parent.width + 0.5
        color: Appearance.colors.colPrimary
    }

    MouseArea { // Edit mode: click turns a toggle on or off, right-click changes its size, drag or scroll moves it
        id: editModeInteraction
        visible: root.editMode
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        // A press that moves past a few pixels is a drag; one that doesn't is a click
        property bool dragging: false
        property point pressPoint
        preventStealing: true
        function raise(on) { // Over the rows and blocks after it, up to the panel
            for (let p = root.parent; p && !p.isQuickPanel; p = p.parent) p.z = on ? 10 : 0;
        }
        onPressed: (event) => {
            if (event.button === Qt.RightButton) { root.panel?.toggleSize(root.buttonData.type); return; }
            pressPoint = mapToItem(root.panel, event.x, event.y);
        }
        onPositionChanged: (event) => {
            if (!(event.buttons & Qt.LeftButton) || !root.panel) return;
            const p = mapToItem(root.panel, event.x, event.y);
            if (!dragging && Math.hypot(p.x - pressPoint.x, p.y - pressPoint.y) > 6) {
                dragging = true;
                raise(true);
            }
            if (!dragging) return;
            root.dragX = p.x - pressPoint.x;
            root.dragY = p.y - pressPoint.y;
            root.panel.updateDrag(root.buttonData.type, this, event.x, event.y);
        }
        onReleased: (event) => {
            if (event.button !== Qt.LeftButton) return;
            if (!dragging) { root.panel?.toggleEnabled(root.buttonData.type); return; }
            const type = root.buttonData.type;
            const at = mapToItem(root.panel, event.x, event.y);
            dragging = false;
            raise(false);
            root.dragX = 0;
            root.dragY = 0;
            root.panel.endDrag(type, root.panel, at.x, at.y);
        }
        onCanceled: {
            if (!dragging) return;
            dragging = false;
            raise(false);
            root.dragX = 0;
            root.dragY = 0;
            root.panel.endDrag("", root.panel, -1e6, -1e6);
        }
        onWheel: (event) => {
            if (event.angleDelta.y !== 0) root.panel?.moveBy(root.buttonData.type, event.angleDelta.y < 0 ? 1 : -1);
            event.accepted = true;
        }
    }
}
