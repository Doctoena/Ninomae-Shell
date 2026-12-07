import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
// The search field (A1a): a capsule lit in the accent, a light along its top, over the segments and the results
Rectangle {
    id: root
    property alias searchInput: searchInput
    property string searchingText
    property var widget // SearchWidget: the keys go to its segment's view
    function forceFocus() {
        searchInput.forceActiveFocus();
    }
    // The icon: what a typed prefix asks for, else the segment's own
    readonly property string prefixSymbol: {
        const p = Config.options.search.prefix;
        const symbols = [[p.action, "settings_suggest"], [p.app, "apps"], [p.clipboard, "content_paste_search"],
            [p.emojis, "add_reaction"], [p.math, "calculate"], [p.shellCommand, "terminal"], [p.webSearch, "travel_explore"]];
        return symbols.find(([prefix]) => prefix && root.searchingText.startsWith(prefix))?.[1] ?? "";
    }

    implicitHeight: 48
    radius: height / 2
    color: Appearance.ink(0.04)
    border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45) }
    Rectangle { // The accent's light, strongest at the left end
        anchors { fill: parent; margins: 1 }
        radius: height / 2
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86) }
            GradientStop { position: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.96) }
        }
    }
    EdgeLight {
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 30; rightMargin: 30 }
        strength: 0.35
    }

    MaterialSymbol {
        id: searchIcon
        anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
        iconSize: Appearance.font.pixelSize.larger
        color: Appearance.colors.colPrimary
        animateChange: true
        text: root.prefixSymbol || (root.widget?.modes.find(m => m.key === root.widget.mode && m.key !== "all")?.symbol ?? "search")
    }

    ToolbarTextField { // Search box
        id: searchInput
        anchors {
            left: searchIcon.right
            right: trailing.visible ? trailing.left : parent.right
            leftMargin: 8
            rightMargin: 4
            verticalCenter: parent.verticalCenter
        }
        implicitHeight: root.height
        padding: 4
        colBackground: "transparent"
        focus: GlobalStates.overviewOpen
        font.pixelSize: Appearance.font.pixelSize.normal
        placeholderText: root.widget?.placeholder ?? ""
        onTextChanged: root.searchingText = text
        onAccepted: root.widget.activate()
        // Alt+1–9 runs the chosen result's actions, Tab moves into them, Ctrl+Tab goes to the next segment,
        // Shift+Delete removes a clipboard entry
        Keys.onPressed: event => {
            const item = root.widget.currentResult;
            if ((event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) && (event.modifiers & Qt.ControlModifier)) {
                root.widget.cycleMode(event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                event.accepted = true;
            } else if ((event.modifiers & Qt.AltModifier) && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                if (item?.runAction(event.key - Qt.Key_1)) event.accepted = true;
            } else if (event.key === Qt.Key_Delete && (event.modifiers & Qt.ShiftModifier) && item?.isClipboard) {
                item.entry.actions.find(action => action.name === "Delete")?.execute();
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab) {
                item?.focusActions();
                event.accepted = true; // Never on to the list's rows
            }
        }
        // Arrows move through the results without leaving the field (left and right too, in the grid and on a slider)
        Keys.onDownPressed: event => {
            root.widget.move(1);
            event.accepted = true;
        }
        Keys.onUpPressed: event => {
            root.widget.move(-1);
            event.accepted = true;
        }
        Keys.onLeftPressed: event => event.accepted = root.widget.horizontal(-1)
        Keys.onRightPressed: event => event.accepted = root.widget.horizontal(1)
    }

    Row { // Clear, only while there's text (the counts are on the segments)
        id: trailing
        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
        spacing: 12
        visible: searchInput.text.length > 0
        MaterialSymbol { // Clear
            anchors.verticalCenter: parent.verticalCenter
            text: "close"
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnSurfaceVariant
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    searchInput.text = "";
                    searchInput.forceActiveFocus();
                }
            }
        }
    }
}
