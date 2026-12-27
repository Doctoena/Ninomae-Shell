import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
// The bar battery's drawer, opened by a click. In one well:
// - Two joined pieces: the charge on a solid one, and beside it the time left or to full with the clock time it lands
//   on, the state and the watts
// - The last 12 hours, where the charge is heading and the power it drew (BatteryGraph)
// - What's using power, with a button where it could use less (BatteryUse)
// Under the well, the power modes.
BarDrawerPopup {
    id: root
    readonly property real now: Math.floor(DateTime.clock.date.getTime() / 60000) * 60 // Unix seconds, in whole minutes
    readonly property bool low: Battery.isLowAndUnplugged
    readonly property color accent: low ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color inkOnAccent: low ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    readonly property string stateText: {
        if (Battery.isFullyCharged) return Translation.tr("Full");
        if (Battery.isCharging) return Translation.tr("Charging");
        if (Battery.isPluggedIn) return Translation.tr("Not charging");
        return low ? Translation.tr("Plug in soon") : Translation.tr("On battery");
    }
    readonly property string stateIcon: {
        if (Battery.isFullyCharged) return "check";
        if (Battery.isCharging) return "bolt";
        if (Battery.isPluggedIn) return "power";
        return low ? "battery_alert" : "battery_std";
    }
    // The time left or to full, "1h 4m", and the clock time it lands on; none when full or unknown
    readonly property real timeSeconds: Battery.isFullyCharged ? 0 : Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty
    readonly property string timeFigure: timeSeconds > 0 ? Battery.formatTime(timeSeconds) : ""
    readonly property string timeWords: timeFigure === "" ? stateText
        : (Battery.isCharging ? Translation.tr("%1 to full") : Translation.tr("%1 left")).arg(timeFigure)
    readonly property string watts: Battery.energyRate > 0.5 ? (Battery.isCharging ? "+" : "−") + Math.round(Battery.energyRate) + " W" : ""
    readonly property string landsAt: {
        if (timeSeconds <= 0) return "";
        const at = Qt.locale().toString(new Date((root.now + timeSeconds) * 1000), DateTime.is12Hour ? "h:mm AP" : "HH:mm");
        return (Battery.isCharging ? Translation.tr("Full at %1") : Translation.tr("Empty at %1")).arg(at);
    }
    readonly property var modes: [
        { profile: PowerProfile.PowerSaver, symbol: "eco", name: Translation.tr("Saver"), share: 102 },
        { profile: PowerProfile.Balanced, symbol: "balance", name: Translation.tr("Balanced"), share: 106 },
        { profile: PowerProfile.Performance, symbol: "speed", name: Translation.tr("Performance"), share: 126 }
    ].filter(m => m.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)

    Item { // Fixed-width wrapper: the drawer sizes itself from this (a layout ignores a set implicitWidth)
        implicitWidth: 340
        implicitHeight: well.height + 8 + 34
        GlassWell {
            id: well
            width: parent.width
            height: content.implicitHeight + 24
        }
        Column {
            id: content
            x: 12
            y: 12
            width: parent.width - 24
            spacing: 10

            // ═══════ The charge, and the time beside it ═══════
            Row {
                width: parent.width
                spacing: 3
                BarSegment {
                    id: charge
                    width: 106
                    height: 54
                    roundStart: true
                    cap: 18
                    color: root.accent
                    border.width: 0
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.stateIcon
                            iconSize: 20
                            fill: 1
                            color: root.inkOnAccent
                        }
                        StyledText {
                            id: figure
                            anchors.verticalCenter: parent.verticalCenter
                            text: Battery.percent
                            font.family: Appearance.font.family.expressive
                            font.pixelSize: 28
                            font.weight: Font.DemiBold
                            color: root.inkOnAccent
                        }
                        StyledText {
                            anchors.baseline: figure.baseline
                            text: "%"
                            font.pixelSize: 13
                            color: root.inkOnAccent
                        }
                    }
                }
                BarSegment {
                    width: parent.width - charge.width - parent.spacing
                    height: charge.height
                    roundEnd: true
                    cap: 18
                    ColumnLayout {
                        anchors { left: parent.left; right: parent.right; leftMargin: 13; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 1
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            StyledText {
                                Layout.fillWidth: true
                                text: root.timeWords
                                elide: Text.ElideRight
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText { // Already on the left when there's no time to tell
                                visible: root.timeFigure !== ""
                                text: root.stateText
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: root.low ? root.accent : Appearance.colors.colOnLayer0
                            }
                        }
                        RowLayout {
                            visible: root.landsAt !== "" || root.watts !== ""
                            Layout.fillWidth: true
                            spacing: 6
                            StyledText {
                                Layout.fillWidth: true
                                text: root.landsAt
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtextGlass
                            }
                            StyledText {
                                text: root.watts
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtextGlass
                            }
                        }
                    }
                }
            }
            Loader { // Only while the drawer's out: they'd redraw, and look what's busy, for nobody
                width: parent.width
                active: root.active
                sourceComponent: Column {
                    spacing: 10
                    BatteryGraph {
                        width: parent.width
                        now: root.now
                        ahead: root.timeSeconds
                        accent: root.accent
                    }
                    BatteryUse {
                        width: parent.width
                        accent: root.accent
                    }
                }
            }
        }
        RowLayout { // The power modes, the drawer's foot
            y: well.height + 8
            width: parent.width
            height: 34
            spacing: 3
            Repeater {
                model: root.modes
                ClockButton {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredWidth: modelData.share // The longest name has the most room
                    Layout.fillHeight: true
                    symbol: modelData.symbol
                    label: modelData.name
                    main: PowerProfiles.profile === modelData.profile
                    roundStart: index === 0
                    roundEnd: index === root.modes.length - 1
                    onClicked: PowerProfiles.profile = modelData.profile
                }
            }
        }
    }
}
