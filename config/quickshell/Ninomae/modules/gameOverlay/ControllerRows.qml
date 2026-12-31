import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// The game controllers that are on, under the in-game overlay's banner: a card each with its name, its battery
// in steps and the figure, red when it's low. None on (or none that tell their battery): nothing. From UPower, which
// knows any controller whose driver or Bluetooth tells it
Column {
    id: root
    readonly property var controllers: UPower.devices.values.filter(d => d.type === UPowerDeviceType.GamingInput && d.ready)
    visible: controllers.length > 0
    spacing: 5
    Repeater {
        model: ScriptModel { values: root.controllers }
        WashCard {
            id: row
            required property UPowerDevice modelData
            readonly property int percent: Math.round(modelData.percentage * 100)
            readonly property bool charging: modelData.state === UPowerDeviceState.Charging || modelData.state === UPowerDeviceState.FullyCharged
            readonly property bool low: !charging && percent <= 20
            // Some tell a rough level only, and UPower's percentage is a guess from it: its word then
            readonly property string supply: modelData.nativePath.startsWith("/") ? "" : `/sys/class/power_supply/${modelData.nativePath}`
            property bool rough: false
            property bool told: supply === "" // Which of the two it is, so the figure doesn't change as it shows
            readonly property string word: ({ Critical: Translation.tr("Almost empty"), Low: Translation.tr("Low"), Normal: Translation.tr("Good"),
                High: Translation.tr("High"), Full: Translation.tr("Full") })[level.text().trim()] ?? Translation.tr("Unknown")
            width: root.width
            height: 44
            wash: low ? 0.22 : 0
            tone: low ? Appearance.colors.colError : Appearance.colors.colPrimary
            onPercentChanged: if (rough) level.reload()
            FileView {
                path: row.supply === "" ? "" : `${row.supply}/capacity`
                printErrors: false
                onLoaded: row.told = true
                onLoadFailed: { row.rough = true; row.told = true; }
            }
            FileView {
                id: level
                path: row.rough ? `${row.supply}/capacity_level` : ""
                printErrors: false
            }
            Rectangle {
                id: disc
                anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                width: 32
                height: 32
                radius: 16
                color: ColorUtils.transparentize(row.tone, 0.82)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "sports_esports"
                    iconSize: 18
                    fill: 1
                    color: row.tone
                }
            }
            StyledText {
                anchors { left: disc.right; leftMargin: 10; right: bolt.visible ? bolt.left : lowText.visible ? lowText.left : steps.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                // Without the word every one has, so it fits. A driver with no name for it gives its address
                text: /^$|([0-9a-f]{2}:){5}/i.test(row.modelData.model) ? Translation.tr("Controller")
                    : row.modelData.model.replace(/(\S) Wireless Controller$/, "$1 Controller")
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            MaterialSymbol {
                id: bolt
                visible: row.charging
                anchors { right: steps.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                text: "bolt"
                iconSize: 16
                fill: 1
                color: row.tone
            }
            StyledText {
                id: lowText
                visible: row.low && !row.rough // Else the word at the end says so
                anchors { right: steps.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                text: Translation.tr("Low")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: row.tone
            }
            Row { // Lit to the level, the newest solid, as the volume pop-up's
                id: steps
                readonly property int lit: Math.max(1, Math.round(row.percent / 10))
                anchors { right: figure.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 3
                Repeater {
                    model: 10
                    Rectangle {
                        required property int index
                        width: 5
                        height: 14
                        radius: 2.5
                        color: index >= steps.lit ? Appearance.ink(0.08) : index === steps.lit - 1 ? row.tone : ColorUtils.transparentize(row.tone, 0.4)
                    }
                }
            }
            StyledText {
                id: figure
                anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                width: Math.max(36, implicitWidth) // The steps of two line up
                horizontalAlignment: Text.AlignRight
                opacity: row.told ? 1 : 0
                text: row.rough ? row.word : `${row.percent}%`
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: row.tone
            }
        }
    }
}
