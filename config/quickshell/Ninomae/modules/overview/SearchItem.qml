// pragma NativeMethodBehavior: AcceptThisObject
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

/**
 * One search result, a row on the results' card. A plain line (icon, name, a one-line description, and what kind
 * it is in a small piece when it isn't an app), a hairline above it, and a section's name over it when it starts one.
 * The chosen one is tinted, a little taller: its icon in a soft accent glow, the main button solid on its right, and
 * its actions as joined flat pieces across the row under it (Alt+1–9 runs them, Tab goes into them). Clipboard rows
 * preview what they hold: a picture, a link, a colour. The chosen row is only built while it's shown.
 */
RippleButton {
    id: root
    property var entry
    property string query
    property bool grown: false // The chosen result
    property string sectionHead: "" // A section starts here: its name over the row
    property bool hairline: false // A line above the row
    property string itemType: entry?.type ?? Translation.tr("App")
    property string itemName: entry?.name ?? ""
    property string itemIcon: entry?.icon ?? ""
    property string fontType: entry?.fontType ?? "main"
    property string itemClickActionName: entry?.clickActionName ?? "Open"
    property string bigText: entry?.bigText ?? ""
    property string materialSymbol: entry?.materialSymbol ?? ""
    property string shellSymbol: entry?.shellSymbol ?? "" // The shell's own entries (ShellAppIcon)
    property string cliphistRawString: entry?.cliphistRawString ?? ""
    readonly property bool isClipboard: cliphistRawString !== "" && bigText === ""
    readonly property bool isClipboardImage: isClipboard && Cliphist.entryIsImage(cliphistRawString)
    readonly property string swatch: entry?.swatch ?? "" // A copied colour
    // Apps and the shell's entries have a description; other kinds say what they are
    readonly property string itemSubtitle: entry?.comment || entry?.genericName || (itemType !== Translation.tr("App") ? itemType : "")
    // What kind it is, in a small capsule on a plain row, when it isn't an app (and the description doesn't say it already)
    property bool showKind: true // Off where every row is the same kind (the Shell segment)
    readonly property string kindChip: showKind && itemType !== Translation.tr("App") && itemType !== itemSubtitle && !isClipboard ? itemType : ""
    // Nothing to launch (a password): the main action leads the line of actions, lit, in place of the solid button
    readonly property bool mainInLine: entry?.mainInLine ?? false
    readonly property var itemActions: mainInLine ? [{ name: itemClickActionName, materialIcon: entry?.mainIcon ?? "", lit: true,
        execute: () => root.entry?.execute?.() }].concat(entry?.actions ?? []) : (entry?.actions ?? [])
    readonly property int chipsShown: mainInLine ? 4 : 3 // A line of actions: past it, More opens the rest
    property bool showAllActions: false
    onGrownChanged: if (!grown) showAllActions = false
    signal backRequested() // Leaving the action chips: focus goes back to the search field

    readonly property real headHeight: sectionHead !== "" ? 28 : 0
    readonly property real rowHeight: isClipboardImage ? 70 : 52
    implicitHeight: headHeight + (grown ? (card.item?.fullHeight ?? rowHeight) : rowHeight)
    Behavior on implicitHeight { // A soft spring as it grows
        enabled: GlobalStates.overviewOpen
        NumberAnimation { duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial }
    }
    clip: true // Its grown contents stay inside while it grows and shrinks
    // Arriving: the drawer's opening cascade
    property real enter: 1
    opacity: enter
    transform: Translate { y: (1 - root.enter) * 14 }
    // The grown contents rise and fade in after the card starts growing, and leave quickly
    property real reveal: grown ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: root.grown ? 300 : 90
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.grown ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel
        }
    }
    buttonRadius: 18
    topInset: headHeight // The ripple stays off the section's name
    // Rows sit straight on the card; the chosen one is tinted (pointing at a row chooses it, so that's the hover too)
    colBackground: "transparent"
    colBackgroundHover: colBackground
    colRipple: grown ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) : Appearance.colors.colLayer3Active
    PointingHandInteraction {}

    // The name with the matched letters in the accent
    function highlightContent(content, query) {
        if (!query || query.length === 0 || content == query || fontType === "monospace")
            return StringUtils.escapeHtml(content);
        const contentLower = content.toLowerCase();
        const queryLower = query.toLowerCase();
        let result = "", lastIndex = 0, qIndex = 0;
        for (let i = 0; i < content.length && qIndex < query.length; i++) {
            if (contentLower[i] === queryLower[qIndex]) {
                if (i > lastIndex) result += StringUtils.escapeHtml(content.slice(lastIndex, i));
                result += `<font color="${Appearance.colors.colPrimary}"><b>${StringUtils.escapeHtml(content[i])}</b></font>`;
                lastIndex = i + 1;
                qIndex++;
            }
        }
        if (lastIndex < content.length) result += StringUtils.escapeHtml(content.slice(lastIndex));
        return result;
    }
    readonly property string displayContent: highlightContent(root.itemName, root.query)
    readonly property var _urlRegex: /https?:\/\/[^\s<>"{}|\\^`[\]]+/gi
    readonly property list<string> urls: {
        if (!root.itemName) return [];
        root._urlRegex.lastIndex = 0;
        const matches = root.itemName.match(root._urlRegex)?.filter(url => !url.includes("…")); // Elided = invalid
        return matches ? matches : [];
    }

    onClicked: {
        GlobalStates.overviewOpen = false;
        if (root.entry?.type === Translation.tr("App")) AppSearch.recordLaunch(root.entry); // Most used come first
        root.entry?.execute?.(); // Called on entry so C++ methods (DesktopEntry.execute) keep their `this`
    }
    function runAction(i) {
        const action = root.itemActions[i];
        if (!action) return false;
        GlobalStates.overviewOpen = false;
        action.execute(); // On the action, for the same reason
        return true;
    }
    function focusActions() { // Tab: to the first chip
        if (!root.grown || root.itemActions.length === 0) return false;
        Qt.callLater(() => focusOrder()[0]?.forceActiveFocus());
        return true;
    }
    function focusOrder() { // The chips in keyboard order
        const r = card.item?.chipRepeater;
        if (!r) return [];
        const order = [];
        for (let i = 0; i < r.count; i++) order.push(r.itemAt(i));
        return order.filter(Boolean);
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

    // The result's icon at any size, on a squircle like the control centre's rows: the shell's own tile, or a
    // symbol, an emoji or the app's icon on a soft one
    component ResultIcon: Item {
        id: resultIcon
        property real size: 30
        implicitWidth: size
        implicitHeight: size
        Rectangle {
            visible: root.shellSymbol === ""
            anchors.fill: parent
            radius: resultIcon.size * 0.3
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.9)
        }
        ShellAppIcon {
            visible: root.shellSymbol !== ""
            anchors.centerIn: parent
            size: resultIcon.size
            symbol: root.shellSymbol || "settings"
        }
        MaterialSymbol {
            visible: root.shellSymbol === "" && root.materialSymbol !== ""
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            text: root.materialSymbol
            iconSize: Math.round(resultIcon.size * 0.5)
            color: Appearance.colors.colOnLayer3
        }
        StyledText {
            visible: root.shellSymbol === "" && root.materialSymbol === "" && root.bigText !== ""
            anchors.centerIn: parent
            text: root.bigText
            font.pixelSize: Math.round(resultIcon.size * 0.6)
        }
        IconImage {
            visible: root.shellSymbol === "" && root.materialSymbol === "" && root.bigText === "" && root.itemIcon !== ""
            anchors.centerIn: parent
            implicitSize: Math.round(resultIcon.size * 0.7)
            source: visible ? Quickshell.iconPath(root.itemIcon, "image-missing") : ""
        }
    }

    // ── A section's name, small accent capitals ──
    StyledText {
        visible: root.sectionHead !== ""
        x: 12
        y: 11
        text: root.sectionHead.toUpperCase()
        font.pixelSize: Appearance.font.pixelSize.smallest
        font.weight: Font.DemiBold
        font.letterSpacing: 1.1
        color: Appearance.colors.colPrimary
        MouseArea { anchors.fill: parent } // Not part of the row's button
    }
    Rectangle { // The line between it and the row above
        visible: root.hairline && root.reveal === 0
        x: 56
        y: root.headHeight
        width: parent.width - 64
        height: 1
        color: Appearance.ink(0.07)
    }

    // ── A plain line ──
    RowLayout {
        visible: opacity > 0
        opacity: 1 - Math.min(1, root.reveal * 2.5) // Gone before the card's contents arrive
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 8; rightMargin: 14 }
        anchors.topMargin: root.headHeight + (root.rowHeight - height) / 2
        spacing: 12
        ResultIcon {
            visible: root.shellSymbol !== "" || root.materialSymbol !== "" || root.bigText !== "" || root.itemIcon !== ""
            size: 36
        }
        Loader { // A copied picture, small
            active: root.isClipboardImage && !root.grown
            visible: active
            sourceComponent: CliphistImage {
                entry: root.cliphistRawString
                maxWidth: 96
                maxHeight: 54
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            RowLayout {
                spacing: 6
                Rectangle { // Checkmark for the clipboard entry that's copied now
                    visible: root.isClipboard && root.itemName == Quickshell.clipboardText
                    implicitWidth: 18
                    implicitHeight: 18
                    radius: 6
                    color: Appearance.colors.colPrimary
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "check"
                        iconSize: 14
                        color: Appearance.colors.colOnPrimary
                    }
                }
                Repeater { // Favicons for links
                    model: root.query == root.itemName ? [] : root.urls
                    Favicon {
                        required property var modelData
                        size: 18
                        url: modelData
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    textFormat: Text.StyledText // Elides, unlike RichText
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.family: Appearance.font.family[root.fontType]
                    color: Appearance.colors.colOnLayer3
                    elide: Text.ElideRight
                    text: root.displayContent
                }
            }
            StyledText {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.itemSubtitle
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtext
            }
        }
        Rectangle { // What kind it is
            visible: root.kindChip !== ""
            implicitWidth: kindText.implicitWidth + 16
            implicitHeight: 20
            radius: height / 2
            color: Appearance.ink(0.07)
            StyledText {
                id: kindText
                anchors.centerIn: parent
                text: root.kindChip
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colPrimary
            }
        }
        Rectangle { // A copied colour
            visible: root.swatch !== ""
            implicitWidth: 22
            implicitHeight: 22
            radius: 11
            color: root.swatch !== "" ? root.swatch : "transparent"
            border { width: 1; color: Appearance.ink(0.2) }
        }
    }

    // ── Chosen: tinted, its icon in a glow, the main button solid on the right, the actions joined under it (built
    //    only for the chosen row, and while it shrinks back) ──
    Loader {
        id: card
        anchors { fill: parent; topMargin: root.headHeight }
        active: root.grown || root.reveal > 0
        sourceComponent: Item {
            id: cardItem
            readonly property bool hasActions: root.itemActions.length > 0
            readonly property real fullHeight: grownBody.implicitHeight + 24
            property alias chipRepeater: chipRepeater
            Rectangle { // The tint
                anchors.fill: parent
                radius: 18
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84)
                opacity: root.reveal
            }
            ColumnLayout {
                id: grownBody
                visible: opacity > 0
                opacity: root.reveal
                transform: Translate { y: (1 - root.reveal) * 6 }
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Item { // Its icon, in a soft accent glow
                        Layout.alignment: Qt.AlignTop
                        implicitWidth: 40
                        implicitHeight: 40
                        Rectangle {
                            anchors.centerIn: parent
                            width: 48; height: 48; radius: 24
                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.78)
                        }
                        ResultIcon {
                            anchors.fill: parent
                            size: 40
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 0
                        StyledText { // Name (a sum or a command in monospace, clipboard text wrapped)
                            Layout.fillWidth: true
                            text: root.itemName
                            elide: Text.ElideRight
                            wrapMode: root.isClipboard ? Text.WrapAnywhere : Text.NoWrap
                            maximumLineCount: root.isClipboard ? 4 : 1
                            color: Appearance.colors.colOnLayer3
                            font.family: root.fontType === "monospace" ? Appearance.font.family.monospace : Appearance.font.family.main
                            font.weight: root.isClipboard ? Font.Normal : Font.DemiBold
                            font.pixelSize: root.isClipboard ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
                        }
                        StyledText { // Its description, one line as the others
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: root.itemSubtitle
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colSubtext
                        }
                        Loader { // Clipboard image
                            active: root.isClipboardImage && root.grown
                            visible: active
                            Layout.topMargin: 4
                            sourceComponent: CliphistImage {
                                entry: root.cliphistRawString
                                maxWidth: grownBody.width - 200
                                maxHeight: 140
                            }
                        }
                    }
                    RippleButton { // The main action, solid
                        visible: !root.mainInLine
                        Layout.alignment: Qt.AlignVCenter
                        implicitHeight: 30
                        implicitWidth: mainRow.implicitWidth + 22
                        buttonRadius: height / 2
                        colBackground: Appearance.colors.colPrimary
                        colBackgroundHover: Appearance.colors.colPrimaryHover
                        colRipple: Appearance.colors.colPrimaryActive
                        onClicked: root.clicked()
                        contentItem: Item {
                            RowLayout {
                                id: mainRow
                                anchors.centerIn: parent
                                spacing: 5
                                StyledText {
                                    // Clipboard and emoji results have no action name: they copy
                                    text: root.itemClickActionName !== "" ? root.itemClickActionName
                                        : (root.isClipboard || root.bigText !== "") ? Translation.tr("Copy") : Translation.tr("Open")
                                    color: Appearance.colors.colOnPrimary
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: Font.DemiBold
                                }
                                StyledText {
                                    text: "↵"
                                    opacity: 0.7
                                    color: Appearance.colors.colOnPrimary
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                }
                            }
                        }
                    }
                }
                GridLayout { // The actions: one joined line of flat pieces across the row; past three, More opens the rest
                    id: actionsGrid
                    visible: cardItem.hasActions
                    readonly property int shown: chipRepeater.count
                    readonly property bool more: !root.showAllActions && root.itemActions.length > root.chipsShown
                    Layout.fillWidth: true
                    columns: root.showAllActions ? root.chipsShown : shown + (more ? 1 : 0)
                    columnSpacing: 2
                    rowSpacing: 2
                    Repeater {
                        id: chipRepeater
                        model: root.grown ? Math.min(root.itemActions.length, root.showAllActions ? root.itemActions.length : root.chipsShown) : 0
                        delegate: ActionChip {
                            required property int index
                            actionIndex: index
                            joinedLeft: !root.showAllActions && index > 0
                            joinedRight: !root.showAllActions && (index < actionsGrid.shown - 1 || actionsGrid.more)
                        }
                    }
                    RippleButton { // The rest
                        visible: actionsGrid.more
                        Layout.preferredWidth: moreRow.implicitWidth + 24
                        implicitHeight: 30
                        buttonRadius: height / 2
                        buttonRadiusLeft: 5
                        colBackground: Appearance.ink(0.08)
                        colBackgroundHover: Appearance.ink(0.13)
                        colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                        onClicked: root.showAllActions = true
                        contentItem: Item {
                            Row {
                                id: moreRow
                                anchors.centerIn: parent
                                spacing: 5
                                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "more_horiz"; iconSize: 15; color: Appearance.colors.colPrimary }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Translation.tr("More")
                                    font.pixelSize: Appearance.font.pixelSize.smallest
                                    color: Appearance.colors.colOnLayer3
                                }
                            }
                        }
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
            [/store|shop/, "storefront"], [/library/, "video_library"], [/friend|community|people|contact/, "group"],
            [/news/, "newspaper"], [/screenshot|picture|photo|image/, "photo_library"], [/server/, "dns"],
            [/big picture|\btv\b/, "tv"], [/quit|exit|close/, "close"], [/play|pause/, "play_pause"], [/next/, "skip_next"],
            [/previous|prev/, "skip_previous"], [/compose|message|mail|write|note/, "edit"], [/search|find/, "search"],
            [/terminal|shell|console/, "terminal"], [/folder|file|home/, "folder"], [/download/, "download"],
            [/new\b|add|create/, "add"]];
        return symbols.find(([re]) => re.test(n))?.[1] ?? "arrow_outward";
    }

    // One of the chosen result's actions: a flat piece, joined to the ones beside it, its symbol in the accent, tinted
    // when Tab is on it (Alt + its number runs it)
    component ActionChip: RippleButton {
        id: chip
        property int actionIndex: 0
        property bool joinedLeft: false
        property bool joinedRight: false
        readonly property var act: root.itemActions[actionIndex]
        Layout.fillWidth: true
        Layout.preferredWidth: 1 // All the same width, the line shared out evenly
        Layout.minimumWidth: 0 // A tight line shortens the names instead of spilling
        implicitHeight: 30
        buttonRadius: height / 2
        buttonRadiusLeft: joinedLeft ? 5 : -1
        buttonRadiusRight: joinedRight ? 5 : -1
        readonly property bool lit: act?.lit ?? false // The main action, when it's in the line
        colBackground: lit ? (activeFocus ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
            : activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Appearance.ink(0.08)
        colBackgroundHover: lit ? Appearance.colors.colPrimaryHover
            : activeFocus ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.65) : Appearance.ink(0.13)
        colRipple: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
        onClicked: root.runAction(actionIndex)
        Keys.onPressed: event => root.actionKey(chip, event)
        StyledToolTip {
            text: `Alt+${chip.actionIndex + 1}`
            extraVisibleCondition: chip.actionIndex < 9
        }
        contentItem: Item {
            Row {
                anchors.centerIn: parent
                spacing: 6
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.act?.materialIcon || root.actionSymbol(chip.act?.name ?? "") // Its own, else from its name
                    iconSize: 15
                    color: chip.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, chip.width - 30)
                    text: chip.act?.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    fontSizeMode: Text.HorizontalFit // A long name a touch smaller before it's cut off
                    minimumPixelSize: 10
                    font.weight: chip.lit ? Font.DemiBold : Font.Normal
                    color: chip.lit ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                }
            }
        }
    }

}
