import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * The password prompt's card: who's asking leads (the app's icon on glass with a lock badge and a soft glow behind,
 * its name, the request as the title, a line under it, the message with names in bold, Details for a system action),
 * Esc to cancel up top. Then the field, a flat accent tint with a fine glass rim (as the drop-downs' chip): you, the
 * dots, Caps Lock, show/hide and the one solid thing, the button named for what it does (Unlock, Allow). Checking: the
 * dots dim and the button turns. Wrong: it all turns red and says so (Polkit.qml shakes it).
 */
ColumnLayout {
    id: root
    spacing: 10
    readonly property var flow: PolkitService.flow
    readonly property bool wrong: PolkitService.failed
    readonly property bool checking: !PolkitService.interactionAvailable && !wrong
    readonly property bool secret: !(flow?.responseVisible ?? false)
    property bool showText: false // The eye: what's typed shows
    property bool detailsOpen: false
    property color tint: wrong ? Appearance.colors.colError : Appearance.colors.colPrimary
    Behavior on tint { ColorAnimation { duration: 250 } }
    readonly property color inkOnTint: wrong ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    readonly property color fill: ColorUtils.transparentize(tint, 0.84)
    readonly property color rim: ColorUtils.transparentize(tint, 1 - 0.25 * (Appearance.m3colors.darkmode ? 0.75 : 0.45))

    // Kept from the request, so the card still reads right while it slides away after it ends
    property string message: ""
    property string from: ""
    property string detail: ""
    property string actionId: ""
    property var actionInfo: ({}) // action id → { description, vendor }, from pkaction
    onFlowChanged: {
        if (!flow) return;
        message = flow.message;
        from = flow.from ?? "";
        detail = flow.detail ?? "";
        actionId = flow.actionId;
        detailsOpen = false;
        showText = false;
        inputField.text = "";
        if (actionId !== "" && actionInfo[actionId] === undefined) {
            infoProcess.forId = actionId;
            infoProcess.command = ["pkaction", "--action-id", actionId, "--verbose"];
            infoProcess.running = true;
        }
    }
    readonly property var info: actionInfo[actionId] ?? {}
    Process {
        id: infoProcess
        property string forId // Filed under the action it was asked about, even if another request came since
        stdout: StdioCollector {
            onStreamFinished: {
                const field = name => (text.match(new RegExp(`^\\s*${name}:\\s*(.*)$`, "m"))?.[1] ?? "").trim();
                root.actionInfo = Object.assign({}, root.actionInfo, {
                    [infoProcess.forId]: { description: field("description"), vendor: field("vendor") }
                });
            }
        }
    }
    // Who's asking: the vault, an update from Settings, or the system (polkit, sudo)
    readonly property var asker: from === "bitwarden" ? { name: "Bitwarden", icon: Quickshell.iconPath("bitwarden", true), symbol: "key", action: Translation.tr("Unlock") }
        : from === "update" ? { name: Translation.tr("Update"), icon: "", symbol: "update", action: Translation.tr("Allow") }
        : { name: Translation.tr("System"), icon: "", symbol: "settings", action: Translation.tr("Allow") }
    // A system action's title is its own description ("Manage system services or other units"), the message under it
    readonly property bool system: from === ""
    readonly property string title: system ? (info.description || Translation.tr("Authentication required")) : message
    // The message, with names in quotes in bold ('sshd.service', `/usr/bin/true', “Wi-Fi”)
    readonly property string messageHtml: system ? StringUtils.escapeHtml(message)
        .replace(/(?:&#39;|`|‘|“|&quot;)([^`'’”"&]+?)(?:&#39;|’|”|&quot;)/g, "<b>$1</b>") : ""

    function submit() {
        if (!PolkitService.interactionAvailable) return;
        PolkitService.submit(inputField.text);
    }
    Connections {
        target: PolkitService
        function onInteractionAvailableChanged() {
            if (!PolkitService.interactionAvailable) return;
            inputField.text = "";
            inputField.forceActiveFocus();
        }
    }

    // ── Who's asking ──
    Item {
        Layout.fillWidth: true
        implicitHeight: Math.max(askerIcon.height, head.implicitHeight) + 12
        Behavior on implicitHeight {
            NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel }
        }
        Halo { // A soft glow behind the icon
            colour: root.tint
            strength: 0.24
            reach: 42
            centreX: askerIcon.x + askerIcon.width / 2
            centreY: askerIcon.y + askerIcon.height / 2
        }
        Item {
            id: askerIcon
            x: 6
            y: 6
            width: 56
            height: 56
            Rectangle { // On glass with a fine rim (a symbol on the accent's tint)
                anchors.fill: parent
                radius: width / 2
                color: root.asker.icon !== "" ? Appearance.ink(0.06) : root.fill
                border { width: 1; color: root.wrong ? root.tint : root.asker.icon !== "" ? Appearance.ink(0.12) : root.rim }
            }
            IconImage {
                visible: root.asker.icon !== ""
                anchors.centerIn: parent
                implicitSize: 34
                source: root.asker.icon
            }
            MaterialSymbol {
                visible: root.asker.icon === ""
                anchors.centerIn: parent
                text: root.asker.symbol
                iconSize: 27
                fill: 1
                color: root.tint
            }
            Rectangle { // The lock badge (a cross once it was wrong)
                x: parent.width - 18
                y: parent.height - 18
                width: 22
                height: 22
                radius: 11
                color: root.tint
                border { width: 2; color: Appearance.colors.colLayer0 }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.wrong ? "close" : "lock"
                    iconSize: 12
                    fill: 1
                    color: root.inkOnTint
                }
            }
        }
        ColumnLayout {
            id: head
            anchors { left: askerIcon.right; leftMargin: 14; right: escChip.left; rightMargin: 8; top: parent.top; topMargin: 6 }
            spacing: 1
            StyledText {
                text: root.asker.name.toUpperCase()
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.weight: Font.DemiBold
                font.letterSpacing: 1
                color: ColorUtils.mix(Appearance.colors.colSubtext, root.tint, 0.6)
            }
            StyledText {
                Layout.fillWidth: true
                text: root.wrong ? Translation.tr("Wrong password") : root.title
                elide: Text.ElideRight
                font.family: Appearance.font.family.title
                font.weight: Font.Black
                font.pixelSize: Appearance.font.pixelSize.larger
                color: root.wrong ? ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, 0.3) : Appearance.colors.colInk
            }
            StyledText { // What it's about, or why it was wrong
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.Wrap
                text: root.wrong ? (CapsLock.capsLockActive ? Translation.tr("That didn't match, and Caps Lock is on") : Translation.tr("That didn't match")) : root.detail
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: ColorUtils.mix(Appearance.colors.colSubtext, root.tint, 0.5)
            }
            StyledText {
                Layout.fillWidth: true
                Layout.topMargin: 4
                visible: text !== ""
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                text: root.messageHtml
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colOnLayer3
            }
            StyledText { // Anything the system adds ("Too many attempts", an account note)
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.Wrap
                text: root.flow?.supplementaryMessage ?? ""
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: (root.flow?.supplementaryIsError ?? false) ? Appearance.colors.colError : Appearance.colors.colSubtext
            }
            RippleButton { // Details: what exactly is being allowed, and whose it is
                visible: root.actionId !== ""
                Layout.topMargin: 4
                implicitHeight: 24
                implicitWidth: detailsRow.implicitWidth + 16
                padding: 0
                horizontalPadding: 0 // The style's own is padding + 2
                buttonRadius: height / 2
                colBackground: "transparent"
                colBackgroundHover: Appearance.ink(0.08)
                colRipple: Appearance.ink(0.16)
                focusPolicy: Qt.NoFocus // Keys stay in the field
                onClicked: root.detailsOpen = !root.detailsOpen
                contentItem: Item {
                    RowLayout {
                        id: detailsRow
                        anchors.centerIn: parent
                        spacing: 2
                        MaterialSymbol {
                            text: "chevron_right"
                            iconSize: 16
                            color: Appearance.colors.colSubtext
                            rotation: root.detailsOpen ? 90 : 0
                            Behavior on rotation { NumberAnimation { duration: 160 } }
                        }
                        StyledText {
                            text: Translation.tr("Details")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
            GridLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                visible: root.detailsOpen
                columns: 2
                columnSpacing: 10
                rowSpacing: 2
                StyledText {
                    text: Translation.tr("Action")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.actionId
                    wrapMode: Text.WrapAnywhere
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colOnLayer3
                }
                StyledText {
                    visible: (root.info.vendor ?? "") !== ""
                    text: Translation.tr("From")
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: (root.info.vendor ?? "") !== ""
                    text: root.info.vendor ?? ""
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colOnLayer3
                }
            }
        }
        RippleButton { // Esc: cancel
            id: escChip
            anchors { right: parent.right; top: parent.top; topMargin: 6 }
            implicitWidth: 46
            implicitHeight: 30
            padding: 0
            horizontalPadding: 0
            buttonRadius: height / 2
            colBackground: Appearance.ink(0.04)
            colBackgroundHover: Appearance.ink(0.1)
            colRipple: Appearance.ink(0.16)
            focusPolicy: Qt.NoFocus
            onClicked: PolkitService.cancel()
            StyledToolTip { text: Translation.tr("Cancel") }
            contentItem: Item {
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: "transparent"
                    border { width: 1; color: Appearance.ink(0.12) }
                }
                StyledText {
                    anchors.centerIn: parent
                    text: "Esc"
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    // ── The password, and what it's for ──
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 52
        radius: height / 2
        color: root.fill
        border { width: 1; color: root.rim }
        RowLayout {
            anchors { fill: parent; leftMargin: 11; rightMargin: 6 }
            spacing: 10
            Avatar { // Whose password it wants
                implicitWidth: 30
                implicitHeight: 30
                editable: false
                border.color: root.rim
            }
            StyledTextInput {
                id: inputField
                Layout.fillWidth: true
                Layout.fillHeight: true // All of the box's height takes a click
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                focus: true
                enabled: PolkitService.interactionAvailable
                opacity: root.checking ? 0.45 : 1
                Behavior on opacity { NumberAnimation { duration: 150 } }
                echoMode: root.secret && !root.showText ? TextInput.Password : TextInput.Normal
                passwordCharacter: "●"
                inputMethodHints: root.secret ? Qt.ImhSensitiveData : Qt.ImhNone
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer3
                onTextChanged: if (text.length > 0) PolkitService.failed = false
                onAccepted: root.submit()
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        PolkitService.cancel();
                        event.accepted = true;
                    }
                }
                StyledText { // Placeholder
                    anchors.verticalCenter: parent.verticalCenter
                    visible: inputField.text.length === 0 && !root.checking
                    text: {
                        if (root.wrong) return Translation.tr("Try again");
                        const prompt = (root.flow?.inputPrompt ?? "").trim().replace(/:$/, "");
                        return prompt || (root.secret ? Translation.tr("Password") : Translation.tr("Answer"));
                    }
                    color: root.wrong ? ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, 0.3) : Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.small
                }
            }
            Rectangle { // Caps Lock: the usual reason for a wrong password
                visible: CapsLock.capsLockActive && root.secret
                implicitWidth: capsRow.implicitWidth + 16
                implicitHeight: 24
                radius: height / 2
                color: ColorUtils.transparentize(Appearance.colors.colError, 0.84)
                border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colError, 0.8) }
                RowLayout {
                    id: capsRow
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialSymbol {
                        text: "keyboard_capslock"
                        iconSize: 14
                        color: ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, 0.5)
                    }
                    StyledText {
                        text: Translation.tr("Caps Lock")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, 0.5)
                    }
                }
            }
            RippleButton { // Show or hide what's typed
                visible: root.secret
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: height / 2
                colBackground: "transparent"
                colBackgroundHover: Appearance.ink(0.1)
                colRipple: Appearance.ink(0.16)
                focusPolicy: Qt.NoFocus
                onClicked: root.showText = !root.showText
                StyledToolTip { text: root.showText ? Translation.tr("Hide password") : Translation.tr("Show password") }
                contentItem: MaterialSymbol {
                    horizontalAlignment: Text.AlignHCenter
                    text: root.showText ? "visibility_off" : "visibility"
                    iconSize: 18
                    color: Appearance.colors.colSubtext
                }
            }
            RippleButton { // What you came to do: the one solid thing
                implicitWidth: goRow.implicitWidth + 36
                implicitHeight: 40
                padding: 0
                horizontalPadding: 0
                buttonRadius: height / 2
                focusPolicy: Qt.NoFocus // Keys stay in the field
                enabled: PolkitService.interactionAvailable
                colBackground: root.tint
                colBackgroundHover: ColorUtils.mix(root.tint, Appearance.colors.colInk, 0.88)
                colRipple: ColorUtils.transparentize(root.inkOnTint, 0.8)
                onClicked: root.submit()
                StyledToolTip { text: Translation.tr("Enter") }
                contentItem: Item {
                    RowLayout {
                        id: goRow
                        anchors.centerIn: parent
                        spacing: 6
                        StyledText {
                            text: root.asker.action
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.weight: Font.DemiBold
                            color: root.inkOnTint
                        }
                        MaterialSymbol {
                            text: root.checking ? "progress_activity" : "arrow_forward"
                            iconSize: 18
                            color: root.inkOnTint
                            RotationAnimation on rotation {
                                running: root.checking
                                from: 0; to: 360
                                duration: 900
                                loops: Animation.Infinite
                                onStopped: parent.rotation = 0
                            }
                        }
                    }
                }
            }
        }
    }
}
