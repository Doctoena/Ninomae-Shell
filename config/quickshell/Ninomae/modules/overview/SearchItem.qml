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
 * One search result, a row on the results' card (V5a). A plain line (icon, name, description, and what kind it is
 * in a small capsule when it isn't an app), a hairline above it, and a section's name over it when it starts one.
 * The chosen one is solid accent, a little taller: its description on two lines, the main button on its right, and
 * its actions on a piece of the same accent joined under it (Alt+1–9 runs them, Tab goes into them). Clipboard rows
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
    readonly property var itemActions: entry?.actions ?? []
    readonly property int chipsShown: 3 // A line of actions: past it, "+N" opens the rest
    property bool showAllActions: false
    onGrownChanged: if (!grown) showAllActions = false
    signal backRequested() // Leaving the action chips: focus goes back to the search field

    readonly property real headHeight: sectionHead !== "" ? 28 : 0
    readonly property real rowHeight: isClipboardImage ? 70 : 52
    implicitHeight: headHeight + (grown ? (card.item?.bodyHeight ?? 0) + 24 : rowHeight)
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
    buttonRadius: 20
    topInset: headHeight // The ripple stays off the section's name
    // Rows sit straight on the card; the chosen one is solid (pointing at a row chooses it, so that's the hover too)
    colBackground: "transparent"
    colBackgroundHover: colBackground
    colRipple: grown ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer3Active
    PointingHandInteraction {}

    // The name with the matched letters in the accent (plain on the solid row, where the accent wouldn't show)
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
    // symbol, an emoji or the app's icon on a soft one (on the solid row in its ink)
    component ResultIcon: Item {
        id: resultIcon
        property real size: 30
        property bool onSolid: false
        implicitWidth: size
        implicitHeight: size
        Rectangle {
            visible: root.shellSymbol === ""
            anchors.fill: parent
            radius: resultIcon.size * 0.3
            color: resultIcon.onSolid ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.86)
                : ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.9)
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
            color: resultIcon.onSolid ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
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
        id: line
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
            color: Appearance.ink(0.04)
            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) }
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

    // ── Chosen: solid accent, its glow, the button on the right, the actions as chips (built only for the chosen
    //    row, and while it shrinks back) ──
    Loader {
        id: card
        anchors { fill: parent; topMargin: root.headHeight }
        active: root.grown || root.reveal > 0
        sourceComponent: Item {
            id: cardItem
            readonly property bool hasActions: root.itemActions.length > 0
            readonly property real solidHeight: topRow.implicitHeight + 18
            readonly property real pieceHeight: hasActions ? actionsGrid.implicitHeight + 8 : 0
            // The row grows by this much past its 24 px of padding (the margins round both pieces)
            readonly property real bodyHeight: solidHeight + (hasActions ? 3 + pieceHeight : 0) - 18
            property alias chipRepeater: chipRepeater
            Rectangle { // The row: solid, as a chosen segment, its foot tucked in where the actions join it
                id: solid
                x: 3; y: 3
                width: parent.width - 6
                height: cardItem.solidHeight
                topLeftRadius: 20; topRightRadius: 20
                bottomLeftRadius: cardItem.hasActions ? 6 : 20; bottomRightRadius: bottomLeftRadius
                color: Appearance.colors.colPrimary
                opacity: root.reveal
                Rectangle { // Its glow, kept out of the gap above the actions
                    z: -1
                    anchors { fill: parent; margins: -3; bottomMargin: cardItem.hasActions ? 0 : -3 }
                    topLeftRadius: 23; topRightRadius: 23
                    bottomLeftRadius: parent.bottomLeftRadius + 3; bottomRightRadius: bottomLeftRadius
                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                }
            }
            Rectangle { // The actions: a piece of the same accent, joined under the row
                id: piece
                visible: cardItem.hasActions
                x: 3; y: solid.y + solid.height + 3
                width: parent.width - 6
                height: cardItem.pieceHeight
                topLeftRadius: 6; topRightRadius: 6
                bottomLeftRadius: 20; bottomRightRadius: 20
                color: Appearance.colors.colPrimary
                opacity: root.reveal
                Rectangle { // Its glow, kept out of the gap
                    z: -1
                    anchors { fill: parent; margins: -3; topMargin: 0 }
                    topLeftRadius: 6; topRightRadius: 6
                    bottomLeftRadius: 23; bottomRightRadius: 23
                    color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                }
                GridLayout { // Lines of three, spread evenly; past them "+N" opens the rest
                    id: actionsGrid
                    readonly property int shown: chipRepeater.count
                    readonly property bool more: !root.showAllActions && root.itemActions.length > root.chipsShown
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                    columns: root.showAllActions ? root.chipsShown : shown + (more ? 1 : 0)
                    columnSpacing: 0
                    rowSpacing: 2
                    Repeater {
                        id: chipRepeater
                        model: root.grown ? Math.min(root.itemActions.length, root.showAllActions ? root.itemActions.length : root.chipsShown) : 0
                        delegate: ActionChip {
                            required property int index
                            actionIndex: index
                        }
                    }
                    RippleButton { // The rest
                        visible: actionsGrid.more
                        Layout.preferredWidth: 46
                        Layout.minimumWidth: 46
                        implicitHeight: 30
                        buttonRadius: height / 2
                        colBackground: "transparent"
                        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.9)
                        colRipple: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.8)
                        onClicked: root.showAllActions = true
                        contentItem: StyledText {
                            horizontalAlignment: Text.AlignHCenter
                            text: `+${root.itemActions.length - root.chipsShown}`
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                }
            }
            ColumnLayout {
                id: grownBody
                visible: opacity > 0
                opacity: root.reveal
                transform: Translate { y: (1 - root.reveal) * 6 }
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12; rightMargin: 14 }
                spacing: 8
                RowLayout {
                    id: topRow
                    Layout.fillWidth: true
                    spacing: 12
                    ResultIcon {
                        Layout.alignment: Qt.AlignTop
                        size: 42
                        onSolid: true
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1
                        StyledText { // Name (a sum or a command in monospace, clipboard text wrapped)
                            Layout.fillWidth: true
                            text: root.itemName
                            elide: Text.ElideRight
                            wrapMode: root.isClipboard ? Text.WrapAnywhere : Text.NoWrap
                            maximumLineCount: root.isClipboard ? 4 : 1
                            color: Appearance.colors.colOnPrimary
                            font.family: root.fontType === "monospace" ? Appearance.font.family.monospace : Appearance.font.family.main
                            font.weight: root.isClipboard ? Font.Normal : Font.DemiBold
                            font.pixelSize: root.isClipboard ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
                        }
                        StyledText { // Its description, on two lines
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: root.itemSubtitle
                            elide: Text.ElideRight
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.25)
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
                    RippleButton { // The main action, a soft pill on the accent
                        id: mainButton
                        Layout.alignment: Qt.AlignVCenter
                        implicitHeight: 32
                        implicitWidth: mainRow.implicitWidth + 26
                        buttonRadius: height / 2
                        colBackground: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.86)
                        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.78)
                        colRipple: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.7)
                        onClicked: root.clicked()
                        contentItem: Item {
                            RowLayout {
                                id: mainRow
                                anchors.centerIn: parent
                                spacing: 6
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

    // One of the chosen result's actions: its symbol and name in the row's ink, a darker capsule when Tab is on it
    // (Alt + its number runs it)
    component ActionChip: RippleButton {
        id: chip
        property int actionIndex: 0
        readonly property var act: root.itemActions[actionIndex]
        readonly property color ink: Appearance.colors.colOnPrimary
        Layout.fillWidth: true
        Layout.preferredWidth: chipName.implicitWidth + 42 // Its own width (symbol, name), the line's spare room shared out
        Layout.minimumWidth: 0 // A tight line shortens the names instead of spilling
        implicitHeight: 30
        buttonRadius: height / 2
        colBackground: activeFocus ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.82) : "transparent"
        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnPrimary, activeFocus ? 0.82 : 0.9)
        colRipple: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.8)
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
                    text: root.actionSymbol(chip.act?.name ?? "")
                    iconSize: 16
                    color: chip.ink
                }
                StyledText {
                    id: chipName
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, chip.width - 38)
                    text: chip.act?.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.weight: Font.DemiBold
                    color: chip.ink
                }
            }
        }
    }

}
