import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/** What windows do as they open and ask for you (Settings → Windows). services/WindowLayout.qml tells Hyprland. */
ContentSection {
    title: Translation.tr("Behaviour")
    icon: "ads_click"
    ConfigChoiceRow { // Only for the layouts with a main window
        visible: ["centred", "sideBySide"].includes(TilingLayouts.drawn(TilingLayouts.chosen))
        text: Translation.tr("New windows open")
        option: "windows.newIsMain"
        options: [
            { displayName: Translation.tr("At the side"), value: false },
            { displayName: Translation.tr("As the main window"), value: true }
        ]
    }
    ConfigSwitch {
        text: Translation.tr("Apps can bring you to them")
        description: Translation.tr("When one asks for you, like a link opening in the browser. Off, you stay where you are")
        option: "windows.attention"
    }
    ConfigSwitch {
        text: Translation.tr("Window animations")
        description: Translation.tr("Windows and workspaces move, grow and fade. Off, they change at once")
        option: "windows.animations"
    }
}
