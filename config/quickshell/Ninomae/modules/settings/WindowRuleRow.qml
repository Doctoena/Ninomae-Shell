pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * A window rule in its list (Settings → Windows): its apps' icons (+ how many more), what it does, then small actions,
 * dim till it's pointed at, and its switch. A click on it, or Edit, opens it for editing in place.
 */
Item {
    id: ruleRow
    required property var owner // WindowRulesConfig: names, icons, and the rule being edited
    required property var modelData // { rule, index }
    property string name: "" // A built-in one's, for what it matches by and what it does
    property string about: ""
    property string symbol: ""
    property bool plain: false // Without its note (the shipped ones' are for developers)
    readonly property var rule: modelData.rule
    readonly property int ruleIndex: modelData.index
    readonly property var apps: symbol !== "" ? [] : ruleRow.owner.classList(rule.match?.class) ?? []
    readonly property bool open: ruleRow.owner.editing >= 0 && ruleRow.owner.editing === ruleIndex
    readonly property bool lit: rowHover.hovered || open
    Layout.fillWidth: true
    implicitHeight: ruleColumn.implicitHeight
    ColumnLayout {
        id: ruleColumn
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: 0
        Item { // The header: a click on it opens (or closes) the editor
            Layout.fillWidth: true
            implicitHeight: ruleContent.implicitHeight + 24
            HoverHandler { id: rowHover }
            Rectangle { // Pointed at, or open: a soft wash, as Keybinds' rows
                anchors.fill: parent
                radius: Appearance.rounding.inWell
                color: ruleRow.owner.glass ? Appearance.colors.colWellRowHover : Appearance.m3colors.m3surfaceContainerHigh
                opacity: ruleRow.lit ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: ruleRow.open ? ruleRow.owner.editing = -2 : ruleRow.owner.edit(ruleRow.ruleIndex)
            }
            RowLayout {
                id: ruleContent
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 12 }
                spacing: 12
                opacity: ruleRow.rule.enabled === false ? Appearance.fadeOff : 1
                Row { // Its apps' icons, round, overlapping a little, then how many more (else what it matches by)
                    spacing: -8
                    Repeater {
                        model: ruleRow.apps.slice(0, 4)
                        delegate: Rectangle {
                            required property string modelData
                            width: 32; height: 32; radius: 16
                            color: Appearance.m3colors.m3surfaceContainerHighest
                            border { width: 2; color: ruleRow.owner.glass ? Appearance.colors.colLayer1 : Appearance.m3colors.m3surfaceContainer }
                            IconImage { anchors.centerIn: parent; implicitSize: 20; source: ruleRow.owner.appIcon(parent.modelData) }
                        }
                    }
                    Rectangle {
                        visible: ruleRow.apps.length > 4
                        width: 32; height: 32; radius: 16
                        color: Appearance.m3colors.m3surfaceContainerHighest
                        border { width: 2; color: ruleRow.owner.glass ? Appearance.colors.colLayer1 : Appearance.m3colors.m3surfaceContainer }
                        StyledText { anchors.centerIn: parent; text: `+${ruleRow.apps.length - 4}`; font.pixelSize: Appearance.font.pixelSize.smallest; font.weight: Font.Bold; color: Appearance.colors.colOnLayer1 }
                    }
                    Rectangle {
                        visible: ruleRow.apps.length === 0 || ruleRow.symbol !== ""
                        width: 32; height: 32; radius: 16
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                        MaterialSymbol { anchors.centerIn: parent; text: ruleRow.symbol !== "" ? ruleRow.symbol : ruleRow.rule.match?.title ? "title" : "select_window"; iconSize: 18; color: Appearance.colors.colPrimary }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: ruleRow.name !== "" ? ruleRow.name : ruleRow.owner.target(ruleRow.rule)
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: ruleRow.about !== "" ? ruleRow.about : ruleRow.owner.summary(ruleRow.rule) + (!ruleRow.plain && (ruleRow.rule.note ?? "") !== "" ? ` · ${ruleRow.rule.note}` : "")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
                RuleAction { // A shipped rule you edited: back to how it ships
                    visible: WindowRules.isEdited(ruleRow.ruleIndex)
                    symbol: "undo"
                    lit: ruleRow.lit
                    tip: Translation.tr("Back to the rule as it ships")
                    onClicked: { if (ruleRow.owner.editing === ruleRow.ruleIndex) ruleRow.owner.editing = -2; WindowRules.restore(ruleRow.ruleIndex); }
                }
                RuleAction {
                    symbol: ruleRow.open ? "close" : "edit"
                    lit: ruleRow.lit
                    tip: ruleRow.open ? Translation.tr("Close without saving") : Translation.tr("Edit")
                    onClicked: ruleRow.open ? ruleRow.owner.editing = -2 : ruleRow.owner.edit(ruleRow.ruleIndex)
                }
                RuleAction {
                    visible: !ruleRow.rule.builtin // Those only go off
                    symbol: "delete"
                    lit: ruleRow.lit
                    tip: Translation.tr("Remove")
                    onClicked: WindowRules.remove(ruleRow.ruleIndex) // An editor open on it closes (onRulesChanged)
                }
                StyledSwitch {
                    sizeScale: 0.6
                    checked: ruleRow.rule.enabled !== false
                    onClicked: WindowRules.setEnabled(ruleRow.ruleIndex, checked)
                    StyledToolTip { text: Translation.tr("Turn the rule on or off without removing it") }
                }
            }
        }
        Loader { // The editor, in place, its groups on the section's card
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 12
            active: ruleRow.open
            visible: active
            sourceComponent: WindowRuleEditor { owner: ruleRow.owner }
        }
    }
}
