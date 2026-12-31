import qs.modules.common
import qs.modules.common.functions
import QtQuick

// The app · time beside a notification's title, in the sidebar and the in-game overlay: plain words in the app's colour
StyledText {
    property color wash
    anchors.verticalCenter: parent?.verticalCenter
    textFormat: Text.PlainText
    font.pixelSize: Appearance.font.pixelSize.smallest
    font.weight: Font.DemiBold
    color: ColorUtils.mix(wash, Appearance.colors.colSubtext, 0.6)
}
