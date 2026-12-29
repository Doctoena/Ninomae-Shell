import QtQuick
import qs.services

/**
 * Settings' pages, in groups in the page list. The description goes under a page's title. App search reads them too
 * (SettingsLookup), so they aren't in settings.qml.
 */
QtObject {
    readonly property var list: [
        { name: Translation.tr("Appearance"), group: Translation.tr("Look"), icon: "palette", component: "modules/settings/AppearanceConfig.qml",
            description: Translation.tr("Wallpaper, colours and theming") },
        { name: Translation.tr("Bar & dock"), group: Translation.tr("Look"), icon: "toast", iconRotation: 180, component: "modules/settings/BarConfig.qml",
            description: Translation.tr("Shape, what's on it, the tray and the dock") },
        { name: Translation.tr("Sidebar & notifications"), group: Translation.tr("Look"), icon: "side_navigation", component: "modules/settings/SidebarConfig.qml",
            description: Translation.tr("What's in the sidebar, quick toggles and pop-ups") },
        { name: Translation.tr("Display"), group: Translation.tr("Devices"), icon: "monitor", component: "modules/settings/DisplayConfig.qml",
            description: Translation.tr("Resolution, brightness, HDR and night light") },
        { name: Translation.tr("Input"), group: Translation.tr("Devices"), icon: "mouse", component: "modules/settings/InputConfig.qml",
            description: Translation.tr("Keyboard, mouse, touchpad and pointer") },
        { name: Translation.tr("Lock & power"), group: Translation.tr("Devices"), icon: "lock", component: "modules/settings/LockPowerConfig.qml",
            description: Battery.available ? Translation.tr("The lock screen and the battery") : Translation.tr("The lock screen") },
        { name: Translation.tr("Games"), group: Translation.tr("Gaming"), icon: "sports_esports", component: "modules/settings/GameLauncherConfig.qml",
            description: Translation.tr("The launcher, the overlay, Steam and GE-Proton") },
        { name: Translation.tr("Crosshair"), group: Translation.tr("Gaming"), icon: "my_location", component: "modules/settings/CrosshairConfig.qml",
            description: Translation.tr("Its look, part by part, with a live preview") },
        { name: Translation.tr("Time, calendar & weather"), group: Translation.tr("Apps"), icon: "calendar_month", component: "modules/settings/CalendarConfig.qml",
            description: Translation.tr("Your time zone, the forecast, and your CalDAV calendars") },
        { name: Translation.tr("Search"), group: Translation.tr("Apps"), icon: "search", component: "modules/settings/SearchConfig.qml",
            description: Translation.tr("What app search finds and where the web goes") },
        { name: Translation.tr("Captures"), group: Translation.tr("Apps"), icon: "photo_camera", component: "modules/settings/CapturesConfig.qml",
            description: Translation.tr("Screenshots, recordings and clips, and where they go") },
        { name: Translation.tr("Windows"), group: Translation.tr("System"), icon: "select_window", component: "modules/settings/WindowRulesConfig.qml",
            description: Translation.tr("How windows look and tile, and rules for single apps") },
        { name: Translation.tr("Startup"), group: Translation.tr("System"), icon: "rocket_launch", component: "modules/settings/StartupConfig.qml",
            description: Translation.tr("The apps that open when you log in, and where") },
        { name: Translation.tr("Keybinds"), group: Translation.tr("System"), icon: "keyboard", component: "modules/settings/KeybindsConfig.qml",
            description: Translation.tr("Every shortcut, read live from Hyprland. Change them here") },
        { name: Translation.tr("Advanced"), group: Translation.tr("System"), icon: "construction", component: "modules/settings/AdvancedConfig.qml",
            description: Translation.tr("Your default apps, a backup of your settings, and expert options") },
        { name: Translation.tr("About"), group: Translation.tr("System"), icon: "info", component: "modules/settings/About.qml",
            description: Translation.tr("Versions and system info") }
    ]
}
