import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell.Services.UPower
AndroidQuickToggleButton {
    id: root
    name: Translation.tr("Power mode")
    toggled: PowerProfiles.profile !== PowerProfile.Balanced
    buttonIcon: switch(PowerProfiles.profile) {
        case PowerProfile.PowerSaver: return "eco"
        case PowerProfile.Balanced: return "balance"
        case PowerProfile.Performance: return "bolt"
    }
    statusText: switch(PowerProfiles.profile) {
        case PowerProfile.PowerSaver: return Translation.tr("Power saver")
        case PowerProfile.Balanced: return Translation.tr("Balanced")
        case PowerProfile.Performance: return Translation.tr("Performance")
    }
    mainAction: () => {
        if (PowerProfiles.hasPerformanceProfile) {
            switch(PowerProfiles.profile) {
                case PowerProfile.PowerSaver: PowerProfiles.profile = PowerProfile.Balanced
                break;
                case PowerProfile.Balanced: PowerProfiles.profile = PowerProfile.Performance
                break;
                case PowerProfile.Performance: PowerProfiles.profile = PowerProfile.PowerSaver
                break;
            }
        } else {
            PowerProfiles.profile = PowerProfiles.profile == PowerProfile.Balanced ? PowerProfile.PowerSaver : PowerProfile.Balanced
        }
    }
    StyledToolTip {
        text: Translation.tr("Power mode: %1. Click for the next").arg(root.statusText)
    }
}
