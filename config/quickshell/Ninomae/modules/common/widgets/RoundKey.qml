import qs.modules.common
import qs.modules.common.functions
import QtQuick

// A key as a small round dark chip, on glass or a lit capsule (the power menu's letters, the password prompt's Esc and ↵)
Rectangle {
    id: root
    property string key
    implicitWidth: Math.max(implicitHeight, keyText.implicitWidth + 10)
    implicitHeight: 18
    radius: height / 2
    color: ColorUtils.transparentize("black", 0.7)
    border { width: 1; color: ColorUtils.transparentize("white", 0.86) }
    StyledText {
        id: keyText
        anchors.centerIn: parent
        text: root.key
        font.pixelSize: 10
        font.weight: Font.Bold
        color: Appearance.colors.colSubtext
    }
}
