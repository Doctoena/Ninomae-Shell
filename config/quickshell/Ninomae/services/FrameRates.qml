pragma Singleton

import qs.modules.common
import qs.services
import QtQuick
import Quickshell

// The frame rates a recording can have, for the recorder's window and Settings: the usual ones up to the fastest
// screen's, and that one if it's not among them (75…)
Singleton {
    id: root
    readonly property int screenRate: Math.round(Math.max(60, ...HyprlandData.monitors.filter(m => !m.disabled).map(m => m.refreshRate ?? 0)))
    readonly property var frameRates: {
        const rates = [24, 30, 60, 90, 120, 144, 165, 240, 360].filter(r => r <= screenRate);
        if (!rates.includes(screenRate)) rates.push(screenRate);
        return rates.map(r => ({ displayName: Translation.tr("%1 fps").arg(r), value: r }));
    }
    function fpsLine(fps) { // What a frame rate is good for, under its name
        return fps <= 30 ? Translation.tr("Smallest files, fine for slides and how-tos")
            : fps <= 60 ? Translation.tr("Smooth for most videos, plays well everywhere")
            : fps < screenRate ? Translation.tr("For fast games. Bigger files, some apps play it at 60")
            : Translation.tr("As smooth as your screen. The biggest files");
    }
}
