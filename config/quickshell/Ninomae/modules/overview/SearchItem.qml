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
 * One search result, a row in the results' well (A1a). A plain line (icon, name, description, and what kind it is
 * in a small capsule when it isn't an app); the chosen one becomes the bar's lit capsule, a little taller: its icon
 * glowing, the name, the description in the accent, and on its right the main button and "⋯", which lists the
 * result's own actions under it (Alt+1–9 runs them, Tab goes into the list). The lit row is only built while it's
 * shown: every other row is just the line.
 */
RippleButton {
    id: root
    property var entry
    property string query
    property bool grown: false // The chosen result
    property string itemType: entry?.type ?? Translation.tr("App")
    property string itemName: entry?.name ?? ""
    property string itemIcon: entry?.icon ?? ""
    property string fontType: entry?.fontType ?? "main"
    property string itemClickActionName: entry?.clickActionName ?? "Open"
    property string bigText: entry?.bigText ?? ""
    property string materialSymbol: entry?.materialSymbol ?? ""
    property string shellSymbol: entry?.shellSymbol ?? "" // The shell's own entries (ShellAppIcon)
    property string cliphistRawString: entry?.cliphistRawString ?? ""
    readonly property bool isClipboard: cliphistRawString !== "" && bigText === "" // Emoji also carry the raw line
    readonly property bool isClipboardImage: isClipboard && Cliphist.entryIsImage(cliphistRawString)
    // Apps and the shell's entries have a description; other kinds say what they are
    readonly property string itemSubtitle: entry?.comment || entry?.genericName || (itemType !== Translation.tr("App") ? itemType : "")
    // What kind it is, in a small capsule on a plain row, when it isn't an app (and the description doesn't say it already)
    readonly property string kindChip: itemType !== Translation.tr("App") && itemType !== itemSubtitle ? itemType : ""
    readonly property var itemActions: entry?.actions ?? []
    property bool showAllActions: false // "⋯" pressed: the actions are listed
    onGrownChanged: if (!grown) showAllActions = false
    signal backRequested() // Leaving the action buttons: focus goes back to the search field

    readonly property real rowHeight: 50
    implicitHeight: grown ? (card.item?.bodyHeight ?? 0) + 20 : rowHeight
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
    buttonRadius: 22 // Only the chosen one shows its shape: the lit capsule drawn in it
    buttonRadiusTop: 22
    buttonRadiusBottom: 22
    // Rows sit straight on the well; the chosen one lights up (pointing at a row chooses it, so that's the hover too)
    colBackground: "transparent"
    colBackgroundHover: colBackground
    colRipple: Appearance.colors.colLayer3Active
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
    function focusActions() { // Tab: opens the list and goes to its first row
        if (!root.grown || root.itemActions.length === 0) return false;
        root.showAllActions = true;
        Qt.callLater(() => card.item?.listRepeater.itemAt(0)?.forceActiveFocus());
        return true;
    }
    // The action buttons in keyboard order: "⋯", then the listed ones
    function focusOrder() {
        const c = card.item;
        if (!c) return [];
        const order = [c.moreButton];
        for (let i = 0; i < c.listRepeater.count; i++) order.push(c.listRepeater.itemAt(i));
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

    // A symbol for an action, from its name (apps often reuse their own logo for every action)
    function actionSymbol(name) {
        const n = (name ?? "").toLowerCase();
        if (n.includes("private") || n.includes("incognito")) return "visibility_off";
        if (n.includes("window")) return "open_in_new";
        if (n.includes("new")) return "add";
        if (n.includes("setting") || n.includes("preference")) return "settings";
        if (n.includes("quit") || n.includes("exit")) return "close";
        if (n.includes("play") || n.includes("pause")) return "play_pause";
        if (n.includes("store")) return "storefront";
        if (n.includes("library")) return "sports_esports";
        if (n.includes("community") || n.includes("friends")) return "groups";
        if (n.includes("screenshot")) return "photo_library";
        if (n.includes("profile")) return "manage_accounts";
        return "bolt";
    }

    // One of the chosen result's actions: a row in the "⋯" list
    component ActionButton: RippleButton {
        id: actionButton
        property int actionIndex: 0
        property var act: root.itemActions[actionIndex]
        property int delay: 0
        // An app's actions often reuse its logo, which says nothing about what they do: a symbol then
        readonly property bool reusesAppIcon: (act?.icon ?? "") !== "" && act.icon === root.itemIcon
        readonly property string imageName: reusesAppIcon ? "" : (act?.icon ?? "")
        readonly property string symbolName: act?.materialIcon ?? (imageName === "" ? root.actionSymbol(act?.name) : "")
        implicitHeight: 34
        buttonRadius: 4
        colBackground: activeFocus ? ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.78)
            : ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.91)
        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.84)
        colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.76)
        onClicked: root.runAction(actionIndex)
        Keys.onPressed: event => root.actionKey(actionButton, event)
        // One after another as the list opens
        opacity: 0
        transform: Translate { id: actionShift; y: -6 }
        SequentialAnimation {
            running: true
            PauseAnimation { duration: actionButton.delay }
            ParallelAnimation {
                NumberAnimation { target: actionButton; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
                NumberAnimation { target: actionShift; property: "y"; to: 0; duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel }
            }
        }
        contentItem: Item {
            RowLayout {
                id: actionRow
                anchors.verticalCenter: parent.verticalCenter
                x: 12
                width: parent.width - 24
                spacing: 10
                MaterialSymbol {
                    visible: actionButton.symbolName !== ""
                    text: actionButton.symbolName
                    iconSize: 17
                    color: Appearance.colors.colOnLayer3
                }
                IconImage {
                    visible: actionButton.symbolName === ""
                    source: actionButton.imageName !== "" ? Quickshell.iconPath(actionButton.imageName) : ""
                    implicitSize: 17
                }
                StyledText {
                    Layout.fillWidth: true
                    text: actionButton.act?.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnLayer3
                }
                StyledText { // Its Alt+ key
                    visible: actionButton.actionIndex < 9
                    text: `Alt+${actionButton.actionIndex + 1}`
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    // The result's icon at any size, on a squircle like the control centre's rows: the shell's own tile, or a
    // symbol, an emoji or the app's icon on a soft neutral one (it reads on a plain row and on the lit one)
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
            iconSize: Math.round(resultIcon.size * 0.55)
            color: root.grown ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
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

    // ── A plain line ──
    RowLayout {
        id: line
        visible: opacity > 0
        opacity: 1 - Math.min(1, root.reveal * 2.5) // Gone before the card's contents arrive
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 14 }
        spacing: 12
        ResultIcon {
            visible: root.shellSymbol !== "" || root.materialSymbol !== "" || root.bigText !== "" || root.itemIcon !== ""
            size: 36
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
            color: Qt.rgba(1, 1, 1, 0.04)
            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) }
            StyledText {
                id: kindText
                anchors.centerIn: parent
                text: root.kindChip
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colPrimary
            }
        }
    }

    // ── Chosen: the lit capsule, its icon glowing, the buttons on the right (built only for the chosen row, and while
    //    it shrinks back) ──
    Loader {
        id: card
        anchors.fill: parent
        active: root.grown || root.reveal > 0
        sourceComponent: Item {
            readonly property real bodyHeight: grownBody.implicitHeight
            property alias moreButton: moreButton
            property alias listRepeater: listRepeater
            LitCapsule { // Lit in the accent
                anchors.fill: parent
                radius: root.buttonRadius
                opacity: root.reveal
            }
            EdgeLight {
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 30; rightMargin: 30 }
                strength: 0.4
                opacity: root.reveal
            }
            ColumnLayout {
                id: grownBody
                visible: opacity > 0
                opacity: root.reveal
                transform: Translate { y: (1 - root.reveal) * 6 }
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10; rightMargin: 12 }
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Item { // The icon, glowing
                        Layout.alignment: Qt.AlignTop
                        implicitWidth: 46
                        implicitHeight: 46
                        Rectangle {
                            anchors.centerIn: parent
                            width: 54
                            height: 54
                            radius: 18
                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                            scale: 0.85 + 0.15 * root.reveal
                        }
                        ResultIcon {
                            anchors.fill: parent
                            size: 46
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 0
                        StyledText { // Name (a sum or a command in monospace, clipboard text wrapped)
                            Layout.fillWidth: true
                            textFormat: Text.StyledText
                            text: root.displayContent
                            elide: Text.ElideRight
                            wrapMode: root.isClipboard ? Text.WrapAnywhere : Text.NoWrap
                            maximumLineCount: root.isClipboard ? 4 : 1
                            color: Appearance.colors.colOnLayer3
                            font.family: root.fontType === "monospace" ? Appearance.font.family.monospace : Appearance.font.family.main
                            font.weight: root.isClipboard ? Font.Normal : Font.DemiBold
                            font.pixelSize: root.isClipboard ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
                        }
                        StyledText {
                            Layout.fillWidth: true
                            visible: text !== "" && !root.isClipboard
                            text: root.itemSubtitle
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colPrimary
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
                    RippleButton { // The main action, a solid pill with a soft glow
                        id: mainButton
                        Layout.alignment: Qt.AlignVCenter
                        implicitHeight: 32
                        implicitWidth: mainRow.implicitWidth + 26
                        buttonRadius: height / 2
                        colBackground: Appearance.colors.colPrimary
                        colBackgroundHover: Appearance.colors.colPrimaryHover
                        colRipple: Appearance.colors.colPrimaryActive
                        onClicked: root.clicked()
                        Rectangle { // The glow
                            z: -1
                            anchors.centerIn: parent
                            width: parent.width + 6
                            height: parent.height + 6
                            radius: height / 2
                            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                        }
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
                    RippleButton { // "⋯": the actions, listed below
                        id: moreButton
                        visible: root.grown && root.itemActions.length > 0
                        Layout.alignment: Qt.AlignVCenter
                        implicitHeight: 32
                        implicitWidth: 32
                        buttonRadius: height / 2
                        colBackground: activeFocus || root.showAllActions ? ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.8)
                            : ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.92)
                        colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.85)
                        colRipple: ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.76)
                        onClicked: root.showAllActions = !root.showAllActions
                        Keys.onPressed: event => root.actionKey(moreButton, event)
                        StyledToolTip { text: root.showAllActions ? Translation.tr("Fewer actions") : Translation.tr("More actions") }
                        contentItem: MaterialSymbol {
                            horizontalAlignment: Text.AlignHCenter
                            text: root.showAllActions ? "expand_less" : "more_horiz"
                            iconSize: 18
                            color: Appearance.colors.colOnLayer3
                        }
                    }
                }
                ColumnLayout { // The actions, as joined rows under the name
                    Layout.fillWidth: true
                    Layout.leftMargin: 58
                    Layout.maximumWidth: 320 + 58
                    visible: root.showAllActions && root.itemActions.length > 0
                    spacing: 3
                    Repeater {
                        id: listRepeater
                        model: root.grown && root.showAllActions ? root.itemActions.length : 0
                        delegate: ActionButton {
                            required property int index
                            Layout.fillWidth: true
                            actionIndex: index
                            buttonRadiusTop: index === 0 ? 12 : 4
                            buttonRadiusBottom: index === listRepeater.count - 1 ? 12 : 4
                            delay: index * 30
                        }
                    }
                }
            }
        }
    }
}
