import qs.modules.common
import qs.services
import QtQuick
import QtQuick.Layouts

/**
 * A settings row's address or key, as a ChipField on the row's right: `secret` shows dots until the eye beside it is
 * pressed. editingFinished fires on Enter or leaving the box, as a text field's does. At rest (not typing) a label
 * stands in for the text: a row of dots as wide as the box for a secret (not the key's length), else the text cut short with "…" (a field can't elide).
 *   SettingRow { text: "API key"; SecretChip { icon: "key"; text: …; onEditingFinished: … } }
 */
RowLayout {
    id: root
    property alias text: field.text
    property alias placeholderText: field.placeholderText
    property string icon: secret ? "key" : ""
    property bool secret: true
    property bool revealed: false
    property real fieldWidth: 300
    signal editingFinished()
    spacing: 6
    ChipField {
        id: field
        Layout.preferredWidth: root.fieldWidth
        icon: root.icon
        echoMode: root.secret && !root.revealed ? TextInput.Password : TextInput.Normal
        readonly property bool atRest: !activeFocus && text.length > 0
        color: atRest ? "transparent" : Appearance.colors.colOnLayer1
        onEditingFinished: root.editingFinished()
        StyledText { // At rest: what's in it, tidily
            id: restLabel
            visible: field.atRest
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                leftMargin: field.leftPadding; rightMargin: field.rightPadding }
            text: root.secret && !root.revealed ? "●".repeat(Math.max(1, Math.floor(width / Math.max(1, dot.advanceWidth)))) : field.text
            elide: Text.ElideRight
            font: field.font
            color: Appearance.colors.colOnLayer1
            TextMetrics { id: dot; font: restLabel.font; text: "●" }
        }
    }
    RippleButton {
        visible: root.secret
        enabled: field.text.length > 0
        opacity: enabled ? 1 : Appearance.fadeOff
        implicitWidth: 32
        implicitHeight: 32
        buttonRadius: 16
        colBackground: Appearance.ink(0.07)
        colBackgroundHover: Appearance.ink(0.11)
        onClicked: root.revealed = !root.revealed
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: root.revealed ? "visibility_off" : "visibility"
            iconSize: 17
            color: Appearance.colors.colOnLayer1
        }
        StyledToolTip { text: root.revealed ? Translation.tr("Hide") : Translation.tr("Show") }
    }
}
