import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// A group of the Filter panel: its name in the accent with the choice beside it, then its choices as one stack of
// joined rows (2 px apart, round only at its ends): an icon disc, the name, and at the end a disc with how many games
// it shows or an icon for the way it sorts (its words in the tooltip). The chosen one is tinted; its disc is solid
// with a glow only while it isn't the default (a real filter or order in use).
// options: [{ value, icon, label, count?, end?, hint? }]
Column {
    id: fg
    property string title
    property var options: []
    property string current
    property string defaultValue
    signal picked(string value)
    spacing: 2
    Row {
        leftPadding: 6
        bottomPadding: 6
        spacing: 5
        StyledText {
            text: fg.title
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.DemiBold
            color: Appearance.colors.colPrimary
        }
        StyledText {
            text: "· " + (fg.options.find(o => o.value === fg.current)?.label ?? "")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }
    Repeater {
        model: fg.options
        RippleButton {
            id: row
            required property var modelData
            required property int index
            readonly property bool on: modelData.value === fg.current
            readonly property bool inUse: on && modelData.value !== fg.defaultValue
            readonly property bool hasCount: modelData.count !== undefined
            readonly property real outer: height / 2
            implicitWidth: 230
            implicitHeight: 44
            padding: 0
            horizontalPadding: 0 // The style adds 2 to padding at the sides
            buttonRadius: 5
            buttonRadiusTop: index === 0 ? outer : 5
            buttonRadiusBottom: index === fg.options.length - 1 ? outer : 5
            colBackground: "transparent" // The piece draws it
            colBackgroundHover: "transparent"
            colRipple: Appearance.colors.colLayer3Active
            onClicked: fg.picked(modelData.value)
            contentItem: Item {
                Rectangle { // The piece: tinted while chosen, no rim (the sidebar's on)
                    anchors.fill: parent
                    topLeftRadius: row.index === 0 ? row.outer : 5; topRightRadius: topLeftRadius
                    bottomLeftRadius: row.index === fg.options.length - 1 ? row.outer : 5; bottomRightRadius: bottomLeftRadius
                    color: row.on ? ColorUtils.transparentize(Appearance.colors.colPrimary, row.hovered ? 0.74 : 0.8)
                        : Appearance.ink(row.down ? 0.12 : row.hovered ? 0.08 : 0.045)
                    border { width: row.on ? 0 : 1; color: Appearance.ink(0.07) }
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
                Item {
                    id: disc
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32; height: 32
                    Rectangle { // The glow, in use
                        anchors.centerIn: parent
                        width: 37; height: 37; radius: width / 2
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                        opacity: row.inUse ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: row.inUse ? Appearance.colors.colPrimary
                            : row.on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Appearance.ink(0.08)
                        Behavior on color { ColorAnimation { duration: 150 } }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: row.modelData.icon
                            iconSize: 18
                            fill: row.on ? 1 : 0
                            color: row.inUse ? Appearance.colors.colOnPrimary : row.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer3
                        }
                    }
                }
                StyledText {
                    anchors { left: disc.right; leftMargin: 11; right: end.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideRight
                    text: row.modelData.label
                    font.weight: row.on ? Font.Medium : Font.Normal
                    color: row.on ? Appearance.colors.colPrimary : Appearance.colors.colInk
                }
                Rectangle { // The end: how many, or the way it sorts
                    id: end
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    width: Math.max(28, count.implicitWidth + 14); height: 28
                    radius: height / 2
                    color: row.on ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7) : Appearance.ink(0.07)
                    StyledText {
                        id: count
                        anchors.centerIn: parent
                        visible: row.hasCount
                        text: row.modelData.count ?? ""
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
                        font.family: Appearance.font.family.numbers
                        color: row.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: !row.hasCount
                        text: row.modelData.end ?? ""
                        iconSize: 16
                        color: row.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                }
            }
            StyledToolTip {
                extraVisibleCondition: !!row.modelData.hint
                text: row.modelData.hint ?? ""
            }
        }
    }
}
