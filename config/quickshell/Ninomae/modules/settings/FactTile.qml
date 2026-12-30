import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/** A tile on the About page: a symbol on a disc, a name and a line under it. One with a `url` opens it. */
RippleButton {
    id: root
    required property string symbol
    required property string name
    property string line: ""
    property string more: "" // Said on hover, when there's more than fits
    property real level: -1 // 0 to 1: a bar under the line
    property int extra: 0 // "+2" at its end
    property bool dot: false // Not yours yet
    property string url: ""
    readonly property bool cut: nameText.truncated || lineText.truncated
    Layout.fillWidth: true
    implicitWidth: 0
    implicitHeight: 68
    padding: 0
    buttonRadius: Appearance.rounding.inWell
    colBackground: Appearance.ink(0.045)
    colBackgroundHover: url !== "" ? Appearance.ink(0.09) : colBackground
    rippleEnabled: url !== ""
    pointingHandCursor: url !== ""
    onClicked: if (url !== "") Qt.openUrlExternally(url)
    contentItem: RowLayout {
        spacing: 12
        Rectangle {
            Layout.leftMargin: 14
            implicitWidth: 36
            implicitHeight: 36
            radius: 18
            color: Qt.alpha(Appearance.colors.colPrimary, 0.16)
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.symbol
                iconSize: 19
                color: Appearance.colors.colPrimary
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.rightMargin: root.extra > 0 || root.dot || root.url !== "" ? 0 : 14
            spacing: 1
            StyledText {
                id: nameText
                Layout.fillWidth: true
                text: root.name
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                id: lineText
                Layout.fillWidth: true
                visible: text !== ""
                text: root.line
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 3
                visible: root.level >= 0
                implicitHeight: 4
                radius: 2
                color: Appearance.ink(0.09)
                Rectangle {
                    width: parent.width * Math.min(1, root.level)
                    height: parent.height
                    radius: 2
                    color: Appearance.colors.colPrimary
                }
            }
        }
        Rectangle {
            Layout.rightMargin: root.dot ? 0 : 14
            visible: root.extra > 0
            implicitWidth: extraText.implicitWidth + 16
            implicitHeight: 22
            radius: 11
            color: Appearance.ink(0.07)
            StyledText {
                id: extraText
                anchors.centerIn: parent
                text: `+${root.extra}`
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
        }
        Rectangle {
            Layout.rightMargin: 16
            visible: root.dot
            implicitWidth: 8
            implicitHeight: 8
            radius: 4
            color: Appearance.colors.colPrimary
        }
        MaterialSymbol {
            Layout.rightMargin: 14
            visible: root.url !== ""
            text: "open_in_new"
            iconSize: 16
            color: Appearance.colors.colSubtextGlass
        }
    }
    StyledToolTip {
        extraVisibleCondition: root.more !== "" || root.cut
        text: root.more || (root.cut ? `${root.name}\n${root.line}` : "")
    }
}
