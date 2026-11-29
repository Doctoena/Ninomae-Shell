import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * The password prompt's card, lit (PW1): what's asking in a round well (a shield on a solid round, the action's own
 * description, its message with the names in bold, Details), the password field a lit capsule (you, the dots, Caps
 * Lock, show/hide), Cancel glass and Authenticate lit, built like the game page's Play. Checking: the dots dim and a
 * spinner turns. Wrong: the shield and the field turn red (Polkit.qml shakes it).
 */
ColumnLayout {
    id: root
    spacing: 8
    readonly property var flow: PolkitService.flow
    readonly property bool wrong: PolkitService.failed
    readonly property bool checking: !PolkitService.interactionAvailable && !wrong
    readonly property bool secret: !(flow?.responseVisible ?? false)
    property bool showText: false // The eye: what's typed shows
    property bool detailsOpen: false
    property color tint: wrong ? Appearance.colors.colError : Appearance.colors.colPrimary
    Behavior on tint { ColorAnimation { duration: 250 } }
    readonly property color glass: Qt.rgba(1, 1, 1, 0.05)
    readonly property color glassHover: Qt.rgba(1, 1, 1, 0.1)

    // Kept from the request, so the card still reads right while it slides away after it ends
    property string message: ""
    property string actionId: ""
    property var actionInfo: ({}) // action id → { description, vendor }, from pkaction
    onFlowChanged: {
        if (!flow) return;
        message = flow.message;
        actionId = flow.actionId;
        detailsOpen = false;
        showText = false;
        inputField.text = "";
        if (actionInfo[actionId] === undefined) {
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
    // The message, with names in quotes in bold ('sshd.service', `/usr/bin/true', “Wi-Fi”)
    readonly property string messageHtml: StringUtils.escapeHtml(message)
        .replace(/(?:&#39;|`|‘|“|&quot;)([^`'’”"&]+?)(?:&#39;|’|”|&quot;)/g, "<b>$1</b>")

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

    // ── What's asking ──
    GlassWell {
        id: card
        Layout.fillWidth: true
        implicitHeight: cardColumn.implicitHeight + 34
        radius: 24
        clip: true
        Behavior on implicitHeight {
            NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.emphasizedDecel }
        }

        Halo { // A soft halo behind the shield
            colour: root.tint
            strength: 0.32
            reach: 44
            centreX: shieldTile.x + shieldTile.width / 2
            centreY: shieldTile.y + shieldTile.height / 2
        }
        Rectangle {
            id: shieldTile
            x: 18
            y: 18
            width: 56
            height: 56
            radius: width / 2
            color: root.tint
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.wrong ? "gpp_bad" : "shield_lock"
                iconSize: 30
                fill: 1
                color: root.wrong ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
            }
        }
        ColumnLayout {
            id: cardColumn
            anchors { left: shieldTile.right; right: parent.right; top: parent.top; leftMargin: 16; rightMargin: 16; topMargin: 18 }
            spacing: 2
            StyledText {
                Layout.fillWidth: true
                text: root.wrong ? Translation.tr("Wrong password") : Translation.tr("Authentication required")
                font.family: Appearance.font.family.title
                font.weight: Font.Black
                font.pixelSize: Appearance.font.pixelSize.larger
                color: root.wrong ? ColorUtils.mix(Appearance.colors.colError, "white", 0.3) : "white"
            }
            StyledText { // The action's own description ("Manage system services or other units")
                Layout.fillWidth: true
                visible: text !== ""
                text: root.info.description ?? ""
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: ColorUtils.mix(Appearance.colors.colSubtext, root.tint, 0.65)
            }
            StyledText {
                Layout.fillWidth: true
                Layout.topMargin: 8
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
                Layout.topMargin: 8
                implicitHeight: 26
                implicitWidth: detailsRow.implicitWidth + 24
                padding: 0
                horizontalPadding: 0 // The style's own is padding + 2
                buttonRadius: height / 2
                colBackground: root.glass
                colBackgroundHover: root.glassHover
                colRipple: Qt.rgba(1, 1, 1, 0.16)
                focusPolicy: Qt.NoFocus // Keys stay in the field
                onClicked: root.detailsOpen = !root.detailsOpen
                contentItem: Item {
                    GlassRim {}
                    RowLayout {
                        id: detailsRow
                        anchors.centerIn: parent
                        spacing: 4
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
    }

    // ── The password ──
    LitCapsule {
        id: field
        Layout.fillWidth: true
        implicitHeight: 48
        colour: root.tint
        strength: root.checking ? 0.8 : 1.5
        Behavior on strength { NumberAnimation { duration: 200 } }
        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 9 }
            spacing: 10
            Avatar { // Whose password it wants
                implicitWidth: 32
                implicitHeight: 32
                editable: false
                border.color: root.tint
            }
            StyledText {
                text: root.flow?.selectedIdentity?.displayName || SystemInfo.username
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            StyledTextInput {
                id: inputField
                Layout.fillWidth: true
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
                    color: root.wrong ? ColorUtils.mix(Appearance.colors.colError, "white", 0.3) : Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.small
                }
            }
            LitCapsule { // Caps Lock: the usual reason for a wrong password
                visible: CapsLock.capsLockActive && root.secret
                implicitWidth: capsRow.implicitWidth + 18
                implicitHeight: 24
                colour: Appearance.colors.colError
                strength: 1.4
                RowLayout {
                    id: capsRow
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialSymbol {
                        text: "keyboard_capslock"
                        iconSize: 14
                        color: ColorUtils.mix(Appearance.colors.colError, "white", 0.5)
                    }
                    StyledText {
                        text: Translation.tr("Caps Lock")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: ColorUtils.mix(Appearance.colors.colError, "white", 0.5)
                    }
                }
            }
            MaterialSymbol { // Checking
                visible: root.checking
                text: "progress_activity"
                iconSize: 18
                Layout.rightMargin: 6
                color: root.tint
                RotationAnimation on rotation {
                    running: root.checking
                    from: 0; to: 360
                    duration: 900
                    loops: Animation.Infinite
                }
            }
            RippleButton { // Show or hide what's typed
                visible: root.secret && !root.checking
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: height / 2
                colBackground: "transparent"
                colBackgroundHover: root.glassHover
                colRipple: Qt.rgba(1, 1, 1, 0.16)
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
        }
    }

    // ── Cancel / Authenticate ──
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        PromptButton {
            // Narrow after a wrong password: trying again is the big target
            Layout.preferredWidth: root.wrong ? 120 : (root.width - 8) / 2
            Behavior on Layout.preferredWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            label: Translation.tr("Cancel")
            keyHint: "Esc"
            onClicked: PolkitService.cancel()
        }
        PromptButton {
            Layout.fillWidth: true
            primary: true
            symbol: "lock_open"
            enabled: PolkitService.interactionAvailable
            label: root.checking ? Translation.tr("Checking…") : Translation.tr("Authenticate")
            keyHint: root.checking ? "" : "↵"
            onClicked: root.submit()
        }
    }

    component GlassRim: Rectangle { // A glass capsule's fine rim
        anchors.fill: parent
        radius: height / 2
        color: "transparent"
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.1) }
    }
    component PromptButton: RippleButton {
        id: promptButton
        property bool primary: false
        property string label
        property string symbol
        property string keyHint
        implicitHeight: 44
        padding: 0
        horizontalPadding: 0 // The style's own is padding + 2
        buttonRadius: height / 2
        focusPolicy: Qt.NoFocus // Keys stay in the field
        colRipple: primary ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Qt.rgba(1, 1, 1, 0.16)
        buttonColor: hovered ? root.glassHover : primary ? ColorUtils.transparentize(root.glassHover, 1) : root.glass
        opacity: enabled ? 1 : 0.55
        contentItem: Item {
            GlassRim { visible: !promptButton.primary }
            LitCapsule {
                anchors.fill: parent
                visible: promptButton.primary
                strength: 2
            }
            Rectangle {
                id: disc
                visible: promptButton.primary
                anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                width: 32
                height: 32
                radius: 16
                color: Appearance.colors.colPrimary
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: promptButton.symbol
                    iconSize: 18
                    fill: 1
                    color: Appearance.colors.colOnPrimary
                }
            }
            StyledText {
                anchors {
                    left: promptButton.primary ? disc.right : parent.left
                    right: keyChip.visible ? keyChip.left : parent.right
                    verticalCenter: parent.verticalCenter
                }
                horizontalAlignment: Text.AlignHCenter
                text: promptButton.label
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.Medium
                color: promptButton.primary ? "white" : Appearance.colors.colOnLayer0
            }
            RoundKey {
                id: keyChip
                visible: promptButton.keyHint !== ""
                anchors { right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter }
                key: promptButton.keyHint
            }
        }
    }
}
