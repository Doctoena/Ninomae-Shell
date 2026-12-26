import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
ContentPage {
    id: page
    readonly property var theming: Config.options.appearance.wallpaperTheming
    ContentSection {
        title: Translation.tr("Wallpaper")
        icon: "wallpaper"
        SettingsCard {
            WallpaperSelector { Layout.fillWidth: true }
        }
        ConfigSwitch {
            text: Translation.tr("Wallpaper moves")
            description: Translation.tr("It slides a little as you change workspace")
            option: "background.parallax.enableWorkspace"
        }
    }
    ContentSection {
        title: Translation.tr("Colours")
        icon: "palette"
        ConfigSwitch {
            text: Translation.tr("Colours from the wallpaper")
            description: Translation.tr("For the shell, apps and login screen. Off: they stay as they are now")
            option: "appearance.wallpaperTheming.enableAppsAndShell"
        }
        SettingRow {
            visible: page.theming.enableAppsAndShell
            text: Translation.tr("Theme")
            description: Translation.tr("Light or dark, apps too")
            ConfigSelectionArray {
                Layout.fillWidth: false
                currentValue: Appearance.m3colors.darkmode
                onSelected: dark => Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath, "--mode", dark ? "dark" : "light", "--noswitch"])
                options: [
                    { displayName: Translation.tr("Light"), icon: "light_mode", value: false },
                    { displayName: Translation.tr("Dark"), icon: "dark_mode", value: true }
                ]
            }
        }
        MainColourRow {
            visible: page.theming.enableAppsAndShell && sources.length > 1
            enabled: Config.options.appearance.palette.type !== "scheme-monochrome"
        }
        ColourStyleRow { visible: page.theming.enableAppsAndShell }
        ConfigSwitch {
            text: Translation.tr("Smooth colour change")
            description: Translation.tr("A new look spreads out from where you clicked")
            option: "appearance.themeTransition"
        }
        SettingRow {
            visible: page.theming.enableAppsAndShell
            text: Translation.tr("Colours look wrong?")
            description: Translation.tr("Makes them again from this wallpaper")
            RippleButtonWithIcon {
                materialIcon: "refresh"
                mainText: Translation.tr("Apply again")
                onClicked: Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath, "--noswitch"])
            }
        }
    }
    ContentSection {
        title: Translation.tr("Shell")
        icon: "blur_on"
        ConfigSwitch {
            text: Translation.tr("Glass panels")
            description: Translation.tr("Frosted. Off, they're solid")
            option: "appearance.glass"
        }
        ConfigSwitch {
            text: Translation.tr("Tint backgrounds with the accent")
            description: Translation.tr("Instead of plain grey")
            option: "appearance.extraBackgroundTint"
        }
    }
    ContentSection {
        visible: page.theming.enableAppsAndShell // None are coloured without it
        title: Translation.tr("Apps")
        icon: "format_paint"
        ConfigSwitch {
            text: Translation.tr("Qt apps")
            description: Translation.tr("KDE and other Qt programs")
            option: "appearance.wallpaperTheming.enableQtApps"
        }
        ConfigSwitch {
            text: Translation.tr("Terminal")
            description: Translation.tr("kitty's colours")
            option: "appearance.wallpaperTheming.enableTerminal"
        }
        ConfigSwitch {
            visible: page.theming.enableTerminal
            text: Translation.tr("Keep the terminal dark")
            description: Translation.tr("Even with a light theme")
            option: "appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode"
        }
    }
}
