import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
// The search field: the first line of the top card, over the segments. Its icon is on a disc over the results' icons, and
// what's typed starts where the chosen result's name does
Item {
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
            [p.emojis, "add_reaction"], [p.math, "calculate"], [p.shellCommand, "terminal"], [p.webSearch, "travel_explore"],
            [root.widget?.vaultOn ? p.vault : "", "key"]];
        return symbols.find(([prefix]) => prefix && root.searchingText.startsWith(prefix))?.[1] ?? "";
    }

    implicitHeight: 46

    Rectangle {
        id: searchIcon
        anchors { left: parent.left; leftMargin: 15; verticalCenter: parent.verticalCenter; verticalCenterOffset: 1 }
        width: 32; height: 32; radius: 16
        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86)
        MaterialSymbol {
            anchors.centerIn: parent
            iconSize: 18
            color: Appearance.colors.colPrimary
            animateChange: true
            text: root.prefixSymbol || (root.widget?.modes.find(m => m.key === root.widget.mode && m.key !== "all")?.symbol ?? "search")
        }
    }

    ToolbarTextField { // Search box
        id: searchInput
        anchors {
            left: searchIcon.right
            right: clearButton.visible ? clearButton.left : parent.right
            leftMargin: 9
            rightMargin: 4
            verticalCenter: searchIcon.verticalCenter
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

    RippleButton { // Clear, only while there's text (the counts are on the segments)
        id: clearButton
        anchors { right: parent.right; rightMargin: 14; verticalCenter: searchIcon.verticalCenter }
        visible: searchInput.text.length > 0
        implicitWidth: 30
        implicitHeight: 30
        buttonRadius: 15
        colBackground: Appearance.ink(0.08)
        colBackgroundHover: Appearance.ink(0.14)
        colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
        onClicked: {
            searchInput.text = "";
            searchInput.forceActiveFocus();
        }
        contentItem: Item {
            MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 17; color: Appearance.colors.colOnSurfaceVariant }
        }
    }
}
