import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A group of the Filter panel (F6c): its name in the accent, then its choices as capsule rows: an icon disc, the name,
// and at the end how many games it shows (a count chip) or what it means (a dim hint). The chosen one is lit, its disc
// solid. options: [{ value, icon, label, count?, hint? }]
Column {
    id: fg
    property string title
    property var options: []
    property string current
    signal picked(string value)
    spacing: 6
    StyledText {
        bottomPadding: 2
        text: fg.title
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: Appearance.colors.colPrimary
    }
    Repeater {
        model: fg.options
        RippleButton {
            id: row
            required property var modelData
            readonly property bool on: modelData.value === fg.current
            readonly property bool hasCount: modelData.count !== undefined
            implicitWidth: 230
            implicitHeight: 46
            padding: 0
            buttonRadius: height / 2
            colBackground: on ? "transparent" : Appearance.ink(0.04)
            colBackgroundHover: on ? "transparent" : Appearance.ink(0.09)
            colRipple: Appearance.colors.colLayer3Active
            onClicked: fg.picked(modelData.value)
            contentItem: Item {
                Rectangle {
                    anchors.fill: parent
                    visible: !row.on
                    radius: height / 2
                    color: "transparent"
                    border { width: 1; color: Appearance.ink(0.09) }
                }
                LitCapsule {
                    anchors.fill: parent
                    visible: row.on
                    strength: row.hovered ? 2 : 1.8
                }
                Rectangle {
                    id: disc
                    x: 7
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32; height: 32
                    radius: 16
                    color: row.on ? Appearance.colors.colPrimary : Appearance.ink(0.07)
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: row.modelData.icon
                        iconSize: 18
                        fill: row.on ? 1 : 0
                        color: row.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
                    }
                }
                StyledText {
                    anchors { left: disc.right; leftMargin: 11; right: end.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight
                    text: row.modelData.label
                    font.weight: row.on ? Font.Medium : Font.Normal
                    color: Appearance.colors.colInk
                }
                Item { // The count chip or the hint
                    id: end
                    anchors { right: parent.right; rightMargin: row.hasCount ? 9 : 16; verticalCenter: parent.verticalCenter }
                    width: row.hasCount ? Math.max(28, count.implicitWidth + 16) : hint.implicitWidth
                    height: 26
                    Rectangle {
                        anchors.fill: parent
                        visible: row.hasCount
                        radius: height / 2
                        color: row.on ? Qt.alpha(Appearance.colors.colPrimary, 0.22) : Appearance.ink(0.06)
                        StyledText {
                            id: count
                            anchors.centerIn: parent
                            text: row.modelData.count ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.Medium
                            color: row.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                        }
                    }
                    StyledText {
                        id: hint
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        visible: !row.hasCount
                        text: row.modelData.hint ?? ""
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: row.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                }
            }
        }
    }
}
