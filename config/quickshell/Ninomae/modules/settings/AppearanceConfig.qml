import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
ContentPage {
    ContentSection {
        title: Translation.tr("Wallpaper & colours")
        icon: "palette"
        Layout.fillWidth: true
        spacing: 10
        SettingsCard {
            WallpaperSelector {
                Layout.fillWidth: true
            }
        }
    }
    ContentSection {
        title: Translation.tr("Panels")
        icon: "blur_on"
        ConfigSwitch {
            text: Translation.tr("Glass panels")
            option: "appearance.glass"
            tooltip: Translation.tr("The bar, sidebar, launcher, app search and control centre are frosted glass. Off, they're solid")
        }
    }

    ContentSection {
        id: themingSection
        title: Translation.tr("App theming")
        icon: "format_paint"
        spacing: 10
        readonly property var theming: Config.options.appearance.wallpaperTheming
        ConfigSwitch {
            text: Translation.tr("Colour everything from the wallpaper")
            option: "appearance.wallpaperTheming.enableAppsAndShell"
            tooltip: Translation.tr("The shell, window borders, GTK apps, Steam, Discord, VS Code, Zen and the login screen")
        }
        ContentSubsection {
            title: Translation.tr("Also colour")
            visible: themingSection.theming.enableAppsAndShell
            ConfigSwitch {
                text: Translation.tr("Qt apps")
                description: Translation.tr("KDE and other Qt programs take the wallpaper's colours too")
                option: "appearance.wallpaperTheming.enableQtApps"
            }
            ConfigSwitch {
                text: Translation.tr("The terminal")
                description: Translation.tr("kitty's colours follow the wallpaper")
                option: "appearance.wallpaperTheming.enableTerminal"
            }
            ConfigSwitch {
                text: Translation.tr("Keep the terminal dark")
                visible: themingSection.theming.enableTerminal
                option: "appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode"
                tooltip: Translation.tr("Dark terminal colours even with a light theme")
            }
        }
        ContentSubsection {
            title: Translation.tr("Shell")
            ConfigSwitch {
                text: Translation.tr("Smooth transition when colours change")
                description: Translation.tr("The new look, apps included, spreads out from where you clicked")
                option: "appearance.themeTransition"
            }
            ConfigSwitch {
                text: Translation.tr("Tint backgrounds with the accent")
                description: Translation.tr("Panels and cards lean towards the accent instead of plain grey")
                option: "appearance.extraBackgroundTint"
            }
        }
        SettingRow { // A row as the others, its button where their switches are
            text: Translation.tr("Apply theming changes")
            description: Translation.tr("Makes the colours again from the current wallpaper, apps included")
            RippleButtonWithIcon {
                materialIcon: "refresh"
                mainText: Translation.tr("Apply")
                onClicked: Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath, "--noswitch"])
            }
        }
    }
}
