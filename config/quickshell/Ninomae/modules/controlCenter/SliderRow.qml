import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A control centre row with a level (C1a): `leading` (an app's icon), the name over the line about it and `trailing`
 * on top, the shared thick capsule slider (LitSlider) under, its figure beside it in a lit chip (ValueChip, typed in). It
 * reports every step in moved(), so the volume or brightness changes as you go. `symbol` sits on the fill's left
 * end; with `canMute` it's Mute (muteClicked). `factor` turns the level into the figure (100: 0–1 as a %).
 */
SettingsCard {
    id: root
    property string text
    property string description
    property alias descriptionSymbol: rowText.descriptionSymbol
    property alias descriptionColor: rowText.descriptionColor
    property real level: 0
    property real from: 0
    property real to: 1
    property real factor: 100
    property string unit: factor === 100 ? "%" : "" // After the figure
    property bool dimmed: false // Muted: the name greys out, the fill dims
    property string symbol
    property bool canMute: false
    property string tip: ""
    property alias leading: leadingRow.data
    property alias trailing: trailingRow.data
    signal moved(real value)
    signal muteClicked()
    verticalPadding: 12
    leftPadding: 12
    rightPadding: 12
    content: ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        opacity: root.enabled ? 1 : 0.4
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: leadingRow.visible ? 0 : 4
            spacing: 12
            RowLayout {
                id: leadingRow
                visible: children.length > 0
                spacing: 8
            }
            RowText {
                id: rowText
                text: root.text
                description: root.description
                color: root.dimmed ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
            }
            RowLayout {
                id: trailingRow
                visible: children.length > 0
                spacing: 6
            }
        }
        RowLayout { // The slider, its value in a lit chip beside it
            Layout.fillWidth: true
            spacing: 8
            LitSlider {
                Layout.fillWidth: true
                implicitHeight: 44
                showFigure: false // The chip beside it has it
                level: root.level
                from: root.from
                to: root.to
                symbol: root.symbol
                canMute: root.canMute
                dimmed: root.dimmed
                tip: root.tip
                wheelEnabled: false // The wheel scrolls the page
                onMoved: value => root.moved(value)
                onMuteClicked: root.muteClicked()
            }
            ValueChip {
                minWidth: 72
                implicitHeight: 44
                textSize: 17
                unit: root.unit
                value: Math.round(root.level * root.factor)
                from: root.from * root.factor
                to: root.to * root.factor
                dimmed: root.dimmed
                onAccepted: newValue => root.moved(newValue / root.factor)
            }
        }
    }
}
