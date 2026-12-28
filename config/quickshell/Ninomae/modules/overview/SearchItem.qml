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
 * One search result, a joined piece like Settings' search results. A plain one is a line: its icon, its name, and what
 * it is on the right. The chosen one is tinted and taller: its description under the name, the main button solid on its
 * right, and its actions on a darker foot, starting under the name (Alt+1–9 runs them, Tab goes into them). A lone
 * action, or a clipboard row's, is a round button beside the main one instead. Clipboard rows show what they hold: a
 * picture, a colour.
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
    property bool first: false // At an end of its section: round corners there
    property bool last: false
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
    // Nothing to launch (a password): the main action leads the actions, lit, in place of the solid button
    readonly property bool mainInLine: entry?.mainInLine ?? false
    readonly property var itemActions: mainInLine ? [{ name: itemClickActionName, materialIcon: entry?.mainIcon ?? "", lit: true,
        execute: () => root.entry?.execute?.() }].concat(entry?.actions ?? []) : (entry?.actions ?? [])
    // The ones with a button of their own, by their place in itemActions (Copy is the solid button already)
    readonly property var chips: {
        const list = [];
        for (let i = 0; i < itemActions.length; i++) if (!itemActions[i].main) list.push(i);
        return list;
    }
    // Round buttons beside the main one, no foot: a lone action, or an entry that asks for it (the clipboard's)
    readonly property bool lone: chips.length > 0 && (chips.length === 1 || (entry?.roundActions ?? false)) && !mainInLine
    property bool showAllActions: false
    onGrownChanged: if (!grown) showAllActions = false
    signal backRequested() // Leaving the actions: focus goes back to the search field

    readonly property real headHeight: sectionHead !== "" ? 26 : 0
    readonly property real rowHeight: 40
    readonly property real topRadius: first ? 20 : Appearance.rounding.joined
    readonly property real bottomRadius: last ? 20 : Appearance.rounding.joined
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
    buttonRadiusTop: topRadius
    buttonRadiusBottom: bottomRadius
    // The piece under it has the colour (pointing at a row chooses it, so the tint's the hover too)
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

    // ── A section's name, small accent capitals ──
    Loader {
        active: root.sectionHead !== ""
        x: 12
        height: root.headHeight
        sourceComponent: StyledText {
            verticalAlignment: Text.AlignVCenter
            text: root.sectionHead.toUpperCase()
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.weight: Font.DemiBold
            font.letterSpacing: 1.1
            color: Appearance.colors.colPrimary
            MouseArea { anchors.fill: parent } // Not part of the row's button
        }
    }
    FlatPiece {
        anchors { fill: parent; topMargin: root.headHeight }
        lit: root.grown
        topLeftRadius: root.topRadius
        topRightRadius: root.topRadius
        bottomLeftRadius: root.bottomRadius
        bottomRightRadius: root.bottomRadius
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
            readonly property real nameX: 58 // Where the name starts, and the actions' symbols under it
            readonly property real topHeight: Math.max(56, words.implicitHeight + 18)
            readonly property bool hasFoot: root.chips.length > 0 && !root.lone
            readonly property real footHeight: hasFoot ? actionFlow.implicitHeight + 8 : 0
            readonly property real fullHeight: topHeight + footHeight
            function actionButtons() {
                const list = [];
                if (root.lone) {
                    for (let i = 0; i < roundRepeater.count; i++) list.push(roundRepeater.itemAt(i));
                    return list;
                }
                for (let i = 0; i < chipRepeater.count; i++) list.push(chipRepeater.itemAt(i));
                return list.concat(moreButton);
            }
            opacity: root.reveal
            transform: Translate { y: (1 - root.reveal) * 6 }
            ResultIcon {
                x: 9
                y: 9
                size: 38
            }
            Column {
                id: words
                x: cardItem.nameX
                y: (cardItem.topHeight - height) / 2
                width: (root.mainInLine ? parent.width - 14 : mainButtons.x - 14) - x
                StyledText { // Name (a sum or a command in monospace, clipboard text wrapped)
                    width: parent.width
                    text: root.shownName
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    wrapMode: root.isClipboard ? Text.WrapAnywhere : Text.NoWrap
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
            Row { // The main action, solid, and any round ones before it
                id: mainButtons
                visible: !root.mainInLine
                anchors { right: parent.right; rightMargin: 12 }
                y: (cardItem.topHeight - height) / 2
                spacing: 6
                Repeater {
                    id: roundRepeater
                    model: root.lone ? root.chips : []
                    delegate: RippleButton {
                        id: roundButton
                        required property int modelData
                        readonly property var act: root.itemActions[modelData]
                        implicitWidth: 30
                        implicitHeight: 30
                        buttonRadius: 15
                        colBackground: activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Appearance.ink(0.08)
                        colBackgroundHover: activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.65) : Appearance.ink(0.14)
                        colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                        onClicked: root.runAction(modelData)
                        Keys.onPressed: event => root.actionKey(roundButton, event)
                        StyledToolTip { text: roundButton.act?.name ?? "" }
                        contentItem: Item {
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: roundButton.act ? roundButton.act.materialIcon || root.actionSymbol(roundButton.act.name) : ""
                                iconSize: 17
                                color: Appearance.colors.colPrimary
                            }
                        }
                    }
                }
                RippleButton {
                    implicitHeight: 30
                    implicitWidth: mainRow.implicitWidth + 24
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
            Rectangle { // The foot, inside the piece's rim
                visible: cardItem.hasFoot
                x: 1
                y: cardItem.topHeight
                width: parent.width - 2
                height: Math.max(0, cardItem.footHeight - 1)
                color: Appearance.recess(0.17)
                bottomLeftRadius: root.bottomRadius - 1
                bottomRightRadius: root.bottomRadius - 1
            }
            FontMetrics { // How wide the names are, so whole actions are left out rather than cut short
                id: nameMetrics
                font {
                    family: Appearance.font.family.main
                    pixelSize: Appearance.font.pixelSize.smaller
                    variableAxes: Appearance.font.variableAxes.main
                }
            }
            Flow {
                id: actionFlow
                readonly property real room: cardItem.width - x - 6
                readonly property int fitting: { // The first ones that fit on a line, with More after them if there are others
                    let used = 0;
                    for (let i = 0; i < root.chips.length; i++) {
                        used += (i > 0 ? spacing : 0) + nameMetrics.advanceWidth(root.itemActions[root.chips[i]].name) + 37;
                        if (used > room - (i < root.chips.length - 1 ? 30 : 0)) return Math.max(1, i);
                    }
                    return root.chips.length;
                }
                visible: cardItem.hasFoot
                x: cardItem.nameX - 8 // The symbols start under the name
                y: cardItem.topHeight + 4
                width: room
                spacing: 3
                Repeater {
                    id: chipRepeater
                    model: cardItem.hasFoot ? root.chips : []
                    delegate: ActionChip {
                        required property int modelData
                        required property int index
                        actionIndex: modelData
                        maxWidth: actionFlow.room - (moreButton.visible ? 30 : 0)
                        visible: root.showAllActions || index < actionFlow.fitting
                    }
                }
            }
            RippleButton { // The rest
                id: moreButton
                visible: cardItem.hasFoot && !root.showAllActions && actionFlow.fitting < root.chips.length
                anchors { right: parent.right; rightMargin: 6 }
                y: cardItem.topHeight + 4
                implicitWidth: 30
                implicitHeight: 26
                buttonRadius: 13
                colBackground: activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) : "transparent"
                colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                onClicked: {
                    const next = actionFlow.fitting;
                    const byKey = activeFocus;
                    root.showAllActions = true;
                    if (byKey) chipRepeater.itemAt(next)?.forceActiveFocus(); // It goes: on to the first one it showed
                }
                Keys.onPressed: event => root.actionKey(moreButton, event)
                StyledToolTip { text: Translation.tr("More") }
                contentItem: Item {
                    MaterialSymbol { anchors.centerIn: parent; text: "more_horiz"; iconSize: 17; color: Appearance.colors.colPrimary }
                }
            }
        }
    }

    // An action's symbol, from the words in its name (desktop actions have none of their own)
    function actionSymbol(name) {
        const n = name.toLowerCase();
        const symbols = [[/copy/, "content_copy"], [/delete|remove/, "delete"], [/private|incognito/, "visibility_off"], [/profile|account|user/, "manage_accounts"],
            [/setting|preference|config|option/, "settings"], [/window/, "open_in_new"], [/\btab\b/, "tab"],
            [/store|shop/, "storefront"], [/library/, "video_library"], [/friend|community|people|contact/, "group"],
            [/news/, "newspaper"], [/screenshot|picture|photo|image/, "photo_library"], [/server/, "dns"],
            [/big picture|\btv\b/, "tv"], [/quit|exit|close/, "close"], [/play|pause/, "play_pause"], [/next/, "skip_next"],
            [/previous|prev/, "skip_previous"], [/compose|message|mail|write|note/, "edit"], [/search|find/, "search"],
            [/terminal|shell|console/, "terminal"], [/folder|file|home/, "folder"], [/download/, "download"],
            [/new\b|add|create/, "add"]];
        return symbols.find(([re]) => re.test(n))?.[1] ?? "arrow_outward";
    }

    // One of the chosen result's actions: its symbol and name, on a soft pill when pointed at or Tab is on it (Alt + its
    // number runs it)
    component ActionChip: RippleButton {
        id: chip
        property int actionIndex: 0
        property real maxWidth: 400
        readonly property var act: root.itemActions[actionIndex]
        readonly property bool lit: act?.lit ?? false // The main action, when it leads them
        implicitWidth: Math.min(chipRow.implicitWidth + 16, maxWidth)
        implicitHeight: 26
        buttonRadius: height / 2
        colBackground: lit ? (activeFocus ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
            : activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) : "transparent"
        colBackgroundHover: lit ? Appearance.colors.colPrimaryHover : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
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
                    color: chip.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, chip.maxWidth - 36)
                    text: chip.act?.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: chip.lit ? Font.DemiBold : Font.Normal
                    color: chip.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                }
            }
        }
    }
}
