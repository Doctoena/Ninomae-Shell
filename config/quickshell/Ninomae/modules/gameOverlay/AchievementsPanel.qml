import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// The in-game overlay's achievements, for a game on Steam: what you unlocked since it started (lit), then the ones
// you're closest to, as the launcher orders them (furthest along first, then the ones most players have). Hidden ones
// aren't named before you have them. Read again each time the overlay opens
EdgePanel {
    id: root
    property var game: null // The launcher's entry, or { id: "steam_…" } without one
    property real since: 0
    signal putAway()
    readonly property var loaded: game !== null && GameLauncherService.achievementsFor === game.id ? GameLauncherService.achievements : null
    readonly property var list: loaded?.achievements ?? []
    readonly property var fresh: since > 0 ? list.filter(a => a.unlocked && a.time * 1000 >= since) : []
    readonly property var next: list.filter(a => !a.unlocked && !a.hidden)
    readonly property var rows: fresh.slice(0, 2).concat(next.slice(0, 3 - Math.min(2, fresh.length)))
    wanted: rows.length > 0
    Component.onCompleted: if (game) GameLauncherService.loadAchievements(game)
    PanelHead {
        Layout.fillWidth: true
        icon: "trophy"
        title: Translation.tr("Achievements")
        detail: Translation.tr("%1 of %2").arg(root.loaded?.unlocked ?? 0).arg(root.loaded?.total ?? 0)
        onPutAway: root.putAway()
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3
        Repeater {
            model: root.rows
            OverlayPiece {
                id: row
                required property var modelData
                required property int index
                readonly property bool counted: !modelData.unlocked && (modelData.max ?? 0) > 0
                Layout.fillWidth: true
                implicitHeight: 54
                firstRow: index === 0
                lastRow: index === root.rows.length - 1
                firstCol: true
                lastCol: true
                lit: modelData.unlocked
                ClippingRectangle {
                    id: badge
                    x: 9
                    y: 9
                    width: 36
                    height: 36
                    radius: 10
                    color: Appearance.ink(0.08)
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: row.modelData.unlocked ? "trophy" : "lock"
                        iconSize: 19
                        color: Appearance.colors.colSubtext
                    }
                    Image {
                        anchors.fill: parent
                        source: (row.modelData.unlocked ? row.modelData.icon : row.modelData.iconGray) || ""
                        sourceSize.width: 72
                        asynchronous: true
                    }
                }
                ColumnLayout {
                    anchors { left: badge.right; leftMargin: 11; right: amount.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: row.modelData.name
                        textFormat: Text.PlainText
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colInk
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text !== ""
                        elide: Text.ElideRight
                        text: row.modelData.description ?? ""
                        textFormat: Text.PlainText
                        font.pixelSize: 11
                        color: Appearance.colors.colSubtext
                    }
                }
                Column { // New, how far, or how many players have it
                    id: amount
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 5
                    StyledText {
                        anchors.right: parent.right
                        text: row.modelData.unlocked ? Translation.tr("New")
                            : row.counted ? Translation.tr("%1 of %2").arg(Math.floor(row.modelData.current ?? 0)).arg(Math.round(row.modelData.max))
                            : row.modelData.percent >= 0 ? Translation.tr("%1% have it").arg(Math.round(row.modelData.percent)) : ""
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: row.modelData.unlocked || row.counted ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                    Rectangle {
                        visible: row.counted
                        width: 76
                        height: 5
                        radius: 2.5
                        color: Appearance.ink(0.1)
                        Rectangle {
                            width: Math.max(height, parent.width * Math.min(1, (row.modelData.current ?? 0) / Math.max(1, row.modelData.max ?? 1)))
                            height: 5
                            radius: 2.5
                            color: Appearance.colors.colPrimary
                        }
                    }
                }
            }
        }
    }
}
