// pragma NativeMethodBehavior: AcceptThisObject
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Widgets

/**
 * One search result, a card of its own. A plain one is a line: its icon, its name, and what it is on the right. The
 * chosen one is tinted and a little taller: its description under the name, the main button solid on its right, and its
 * actions as round buttons beside that (Alt+1–9 runs them, Tab goes into them). With more than fit, ⋯ opens them all
 * under the row, with their names. Clipboard rows show what they hold: a picture, a colour.
 * The chosen row's parts are only built while it's shown, and a row builds only the icon, marks and section name it has:
 * typing swaps a dozen rows at once. A section's name goes over the row that starts it.
 */
RippleButton {
    id: root
    property var entry
    property string query
    property bool grown: false // The chosen result
    property bool listChanging: false // Its list is taking new results: being chosen may only be for a moment
    property string sectionHead: "" // A section starts here: its name over the row
    property real headHeight: 0 // The room that takes
    property string itemType: entry?.type ?? Translation.tr("App")
    property string itemName: entry?.name ?? ""
    readonly property string shownName: entry?.shownName || itemName // A link without its https
    property string itemIcon: entry?.icon ?? ""
    property string fontType: entry?.fontType ?? "main"
    property string itemClickActionName: entry?.clickActionName ?? Translation.tr("Open")
    readonly property string symbol: entry?.shellSymbol ?? entry?.materialSymbol ?? "" // In place of an app's icon
    property string cliphistRawString: entry?.cliphistRawString ?? ""
    readonly property bool isClipboard: cliphistRawString !== ""
    readonly property bool isClipboardImage: isClipboard && Cliphist.entryIsImage(cliphistRawString)
    readonly property bool isCopied: isClipboard && itemName === Quickshell.clipboardText // On the clipboard now
    readonly property string swatch: entry?.swatch ?? "" // A copied colour
    readonly property string itemSubtitle: entry?.comment || entry?.genericName || (itemType !== Translation.tr("App") ? itemType : "")
    // What it is, on the right of a plain row
    readonly property string itemKind: entry?.kind ?? (entry?.categories ? AppSearch.kind(entry) : itemSubtitle)
    readonly property var itemActions: entry?.actions ?? []
    // The ones with a button of their own, by their place in itemActions (Copy is the solid button already)
    readonly property var chips: {
        const list = [];
        for (let i = 0; i < itemActions.length; i++) if (!itemActions[i].main) list.push(i);
        return list;
    }
    readonly property int roundCount: chips.length > 4 ? 3 : chips.length // Beside the main button. ⋯ has the rest
    property bool showAllActions: false
    onGrownChanged: if (!grown) showAllActions = false
    signal backRequested() // Leaving the actions: focus goes back to the search field

    readonly property real rowHeight: 42
    readonly property real settledHeight: headHeight + (grown ? (card.item?.fullHeight ?? rowHeight) : rowHeight) // Once it has grown
    implicitHeight: settledHeight
    Behavior on implicitHeight { // The list's height goes at the same speed
        enabled: GlobalStates.overviewOpen
        animation: Appearance.animation.elementSettle.numberAnimation.createObject(this)
    }
    clip: true // Its grown contents stay inside while it grows and shrinks
    // Arriving: the drawer's opening cascade
    property real enter: 1
    opacity: enter
    transform: Translate { y: (1 - root.enter) * 14 }
    // The grown contents rise and fade in after the row starts growing, and leave quickly
    property real reveal: grown ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: root.grown ? Appearance.durations.normal : 90
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.grown ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel
        }
    }
    padding: 0
    contentItem: Item {} // Its parts are laid out below
    topInset: headHeight // The ripple stays off the section's name
    buttonRadius: piece.radius
    // The card under it has the colour (pointing at a row chooses it, so the tint's the hover too)
    colBackground: "transparent"
    colBackgroundHover: colBackground
    colRipple: grown ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) : Appearance.colors.colLayer3Active
    PointingHandInteraction {}

    // The name with the matched letters in the accent
    function highlightContent(content, query) {
        if (query.trim() === "" || content === query || fontType === "monospace")
            return StringUtils.escapeHtml(content);
        // Found for something else (what it's for, a typo): nothing in it to mark
        const places = new Set(StringUtils.placesIn(content, query) ?? []);
        let result = "";
        for (let i = 0; i < content.length;) { // Runs of marked and unmarked letters
            const marked = places.has(i), from = i;
            while (i < content.length && places.has(i) === marked) i++;
            const part = StringUtils.escapeHtml(content.slice(from, i));
            result += marked ? `<font color="${Appearance.colors.colPrimary}"><b>${part}</b></font>` : part;
        }
        return result;
    }
    readonly property string displayContent: highlightContent(root.shownName, root.query)
    readonly property var _urlRegex: /https?:\/\/[^\s<>"{}|\\^`[\]]+/gi
    readonly property list<string> urls: {
        if (!root.itemName) return [];
        root._urlRegex.lastIndex = 0;
        const matches = root.itemName.match(root._urlRegex)?.filter(url => !url.includes("…")); // Elided = invalid
        return matches ? matches : [];
    }

    onClicked: {
        if (!root.entry?.stay) GlobalStates.overviewOpen = false; // `stay`: it changes the list
        if (root.entry?.type === Translation.tr("App")) AppSearch.recordLaunch(root.entry); // Most used come first
        root.entry?.execute?.(); // Called on entry so C++ methods (DesktopEntry.execute) keep their `this`
    }
    function runAction(i) {
        const action = root.itemActions[i];
        if (!action) return false;
        if (!action.stay) GlobalStates.overviewOpen = false;
        else root.backRequested();
        action.execute(); // On the action, for the same reason
        return true;
    }
    function focusActions() { // Tab: to the first action
        if (!root.grown || root.chips.length === 0) return false;
        Qt.callLater(() => focusOrder()[0]?.forceActiveFocus());
        return true;
    }
    function focusOrder() { // The actions in keyboard order, and More
        return (card.item?.actionButtons() ?? []).filter(b => b?.visible);
    }
    // Arrows walk them, Enter runs one, Tab/Esc (or going past the first) back to the search
    function actionKey(button, event) {
        const order = focusOrder();
        const i = order.indexOf(button);
        const forward = event.key === Qt.Key_Right || event.key === Qt.Key_Down;
        const backward = event.key === Qt.Key_Left || event.key === Qt.Key_Up;
        if (forward && order[i + 1]) order[i + 1].forceActiveFocus();
        else if (backward && i > 0) order[i - 1].forceActiveFocus();
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) button.clicked();
        else if (forward || backward || [Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Up, Qt.Key_Down, Qt.Key_Escape].includes(event.key)) root.backRequested();
        else return;
        event.accepted = true;
    }

    // The result's icon on a disc: an app's own, a symbol in the accent, a copied picture or colour
    component ResultIcon: Item {
        id: resultIcon
        property real size: 28
        implicitWidth: size
        implicitHeight: size
        Rectangle {
            visible: !root.isClipboardImage
            anchors.fill: parent
            radius: width / 2
            color: root.swatch !== "" ? root.swatch : root.symbol !== "" ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.86) : Appearance.ink(0.1)
            border { width: root.swatch !== "" ? 1 : 0; color: Appearance.ink(0.2) }
        }
        Loader { // Only the kind it has
            anchors.centerIn: parent
            sourceComponent: root.isClipboardImage ? pictureIcon : root.swatch !== "" ? null
                : root.symbol !== "" ? symbolIcon : root.itemIcon !== "" ? appIcon : null
        }
        Component {
            id: symbolIcon
            MaterialSymbol {
                text: root.symbol
                rotation: root.entry?.symbolRotation ?? 0
                iconSize: Math.round(resultIcon.size * 0.54)
                fill: 1
                color: Appearance.colors.colPrimary
            }
        }
        Component {
            id: appIcon
            IconImage {
                implicitSize: Math.round(resultIcon.size * 0.68)
                source: Quickshell.iconPath(root.itemIcon, "image-missing")
            }
        }
        Component {
            id: pictureIcon
            Item {
                implicitWidth: resultIcon.size
                implicitHeight: resultIcon.size
                CliphistImage {
                    anchors.fill: parent
                    entry: root.cliphistRawString
                    file: root.entry?.file ?? ""
                    maxWidth: 512
                    maxHeight: resultIcon.size
                    crop: true
                    radius: Appearance.rounding.chip
                }
            }
        }
    }

    // ── A section's name, small quiet capitals close over its first card ──
    Loader {
        active: root.sectionHead !== ""
        x: 12
        height: root.headHeight - 7
        sourceComponent: StyledText {
            verticalAlignment: Text.AlignBottom
            text: root.sectionHead.toUpperCase()
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.weight: Font.DemiBold
            font.letterSpacing: 1.1
            color: Appearance.colors.colSubtextGlass
            MouseArea { anchors.fill: parent } // Not part of the row's button
        }
    }
    Rectangle { // The card
        id: piece
        anchors { fill: parent; topMargin: root.headHeight }
        radius: root.grown ? 22 : 16
        color: root.grown ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78) : Appearance.ink(0.045)
        border { width: root.grown ? 1 : 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6) }
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    }

    // ── A plain line ──
    Item {
        visible: opacity > 0
        opacity: 1 - Math.min(1, root.reveal * 2.5) // Gone before the grown contents arrive
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: root.headHeight }
        height: root.rowHeight
        ResultIcon {
            id: plainIcon
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        }
        Loader { // Before the name: a check for what's on the clipboard now, a link's favicon
            id: marks
            active: root.isClipboard
            anchors { left: plainIcon.right; leftMargin: 11; verticalCenter: parent.verticalCenter }
            sourceComponent: Row {
                spacing: 6
                Rectangle {
                    visible: root.isCopied
                    width: 18; height: 18; radius: 9
                    color: Appearance.colors.colPrimary
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "check"
                        iconSize: 14
                        color: Appearance.colors.colOnPrimary
                    }
                }
                Repeater {
                    model: root.isClipboard && !root.isClipboardImage ? root.urls.slice(0, 1) : []
                    Favicon {
                        required property var modelData
                        visible: status === Image.Ready // No gap while it's fetched, or when there's none
                        size: 18
                        url: modelData
                    }
                }
            }
        }
        StyledText {
            anchors { left: marks.right; leftMargin: marks.width > 0 ? 6 : 0; right: kindText.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            textFormat: Text.StyledText // Elides, unlike RichText
            font.pixelSize: Appearance.font.pixelSize.small
            font.family: Appearance.font.family[root.fontType]
            color: Appearance.colors.colOnLayer3
            elide: Text.ElideRight
            maximumLineCount: 1
            text: root.displayContent
        }
        StyledText { // What it is
            id: kindText
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            width: Math.min(implicitWidth, parent.width * 0.45)
            text: root.itemKind
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
    }

    // ── Chosen (built only for the chosen row, and while it shrinks back) ──
    Loader {
        id: card
        anchors { fill: parent; topMargin: root.headHeight }
        active: (root.grown && !root.listChanging) || root.reveal > 0
        sourceComponent: Item {
            id: cardItem
            readonly property real nameX: 64 // Where the name starts, under what's typed, and the named actions under it
            readonly property real topHeight: Math.max(60, words.implicitHeight + 18)
            readonly property real footHeight: root.showAllActions ? actionFlow.implicitHeight + 7 : 0
            readonly property real fullHeight: topHeight + footHeight
            function actionButtons() {
                const list = [], from = root.showAllActions ? chipRepeater : roundRepeater;
                for (let i = 0; i < from.count; i++) list.push(from.itemAt(i));
                return list.concat(moreButton);
            }
            opacity: root.reveal
            transform: Translate { y: (1 - root.reveal) * 6 }
            ResultIcon {
                x: 10
                y: 9
                size: 42
            }
            Column {
                id: words
                x: cardItem.nameX
                y: (cardItem.topHeight - height) / 2
                width: mainButtons.x - 14 - x
                StyledText { // Name (a sum or a command in monospace, clipboard text wrapped)
                    width: parent.width
                    text: root.shownName
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    wrapMode: root.isClipboard ? Text.Wrap : Text.NoWrap
                    maximumLineCount: root.isClipboard ? 4 : 1
                    color: Appearance.colors.colOnLayer3
                    font.family: root.fontType === "monospace" ? Appearance.font.family.monospace : Appearance.font.family.main
                    font.weight: root.isClipboard && !root.isClipboardImage ? Font.Normal : Font.DemiBold
                    font.pixelSize: root.isClipboard && !root.isClipboardImage ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
                }
                StyledText {
                    width: parent.width
                    visible: text !== ""
                    text: root.isCopied ? `${root.itemSubtitle} · ${Translation.tr("on the clipboard")}` : root.itemSubtitle
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Row { // The main action, solid, with the others round before it
                id: mainButtons
                anchors { right: parent.right; rightMargin: 14 }
                y: (cardItem.topHeight - height) / 2
                spacing: 6
                Repeater {
                    id: roundRepeater
                    model: root.showAllActions ? [] : root.chips.slice(0, root.roundCount)
                    delegate: RoundAction {
                        id: roundButton
                        required property int modelData
                        readonly property var act: root.itemActions[modelData]
                        symbol: act?.materialIcon || root.actionSymbol(act?.name ?? "")
                        hint: (act?.name ?? "") + (modelData < 9 ? ` · Alt+${modelData + 1}` : "")
                        onClicked: root.runAction(modelData)
                        Keys.onPressed: event => root.actionKey(roundButton, event)
                    }
                }
                RoundAction { // All of them, with their names
                    id: moreButton
                    visible: !root.showAllActions && root.roundCount < root.chips.length
                    symbol: "more_horiz"
                    hint: Translation.tr("More")
                    Keys.onPressed: event => root.actionKey(moreButton, event)
                    onClicked: {
                        const byKey = activeFocus;
                        root.showAllActions = true;
                        if (byKey) chipRepeater.itemAt(root.roundCount)?.forceActiveFocus(); // It goes: on to the first new one
                    }
                }
                RippleButton {
                    implicitHeight: 32
                    implicitWidth: mainRow.implicitWidth + 28
                    visible: root.itemClickActionName !== ""
                    buttonRadius: height / 2
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    colRipple: Appearance.colors.colPrimaryActive
                    onClicked: root.clicked()
                    contentItem: Item {
                        Row {
                            id: mainRow
                            anchors.centerIn: parent
                            spacing: 5
                            StyledText {
                                text: root.itemClickActionName
                                color: Appearance.colors.colOnPrimary
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                            }
                            StyledText {
                                text: "↵"
                                color: Appearance.colors.colOnPrimary
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                        }
                    }
                }
            }
            Flow { // All the actions by name, once ⋯ is pressed
                id: actionFlow
                visible: root.showAllActions
                x: cardItem.nameX - 8 // The symbols start under the name
                y: cardItem.topHeight - 3
                width: cardItem.width - x - 10
                spacing: 3
                Repeater {
                    id: chipRepeater
                    model: root.showAllActions ? root.chips : []
                    delegate: ActionChip {
                        required property int modelData
                        actionIndex: modelData
                        maxWidth: actionFlow.width
                    }
                }
            }
        }
    }

    // An action's symbol, from the words in its name (desktop actions have none of their own)
    function actionSymbol(name) {
        const n = name.toLowerCase();
        const symbols = [[/copy/, "content_copy"], [/delete|remove/, "delete"], [/private|incognito/, "visibility_off"], [/profile|account|user/, "manage_accounts"],
            [/setting|preference|config|option/, "settings"], [/window/, "open_in_new"], [/\btab\b/, "tab"],
            [/store|shop/, "storefront"], [/library/, "video_library"], [/friend|people|contact/, "group"], [/community|forum/, "forum"],
            [/news/, "newspaper"], [/big picture|\btv\b/, "tv"], [/screenshot|picture|photo|image/, "photo_library"], [/server/, "dns"],
            [/quit|exit|close/, "close"], [/play|pause/, "play_pause"], [/next/, "skip_next"],
            [/previous|prev/, "skip_previous"], [/compose|message|mail|write|note/, "edit"], [/search|find/, "search"],
            [/terminal|shell|console/, "terminal"], [/folder|file|home/, "folder"], [/download/, "download"],
            [/new\b|add|create/, "add"]];
        return symbols.find(([re]) => re.test(n))?.[1] ?? "arrow_outward";
    }

    // One of the actions under the row: its symbol and name, on a soft pill when pointed at or Tab is on it (Alt + its
    // number runs it)
    component ActionChip: RippleButton {
        id: chip
        property int actionIndex: 0
        property real maxWidth: 400
        readonly property var act: root.itemActions[actionIndex]
        implicitWidth: Math.min(chipRow.implicitWidth + 16, maxWidth)
        implicitHeight: 26
        buttonRadius: height / 2
        colBackground: activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) : "transparent"
        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
        colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
        onClicked: root.runAction(actionIndex)
        Keys.onPressed: event => root.actionKey(chip, event)
        StyledToolTip {
            text: `Alt+${chip.actionIndex + 1}`
            extraVisibleCondition: chip.actionIndex < 9
        }
        contentItem: Item {
            Row {
                id: chipRow
                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 5
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.act?.materialIcon || root.actionSymbol(chip.act?.name ?? "") // Its own, else from its name
                    iconSize: 15
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, chip.maxWidth - 36)
                    text: chip.act?.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnLayer3
                }
            }
        }
    }
}
