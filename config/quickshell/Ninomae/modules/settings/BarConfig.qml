import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
ContentPage {
    ContentSection {
        title: Translation.tr("Shape & position")
        icon: "rounded_corner"
        SettingsCard {
            RowLayout { // The three shapes, in the middle: up to 360 px each, however wide the window
                Layout.fillWidth: true
                Layout.maximumWidth: 360 * 3 + spacing * 2
                Layout.alignment: Qt.AlignHCenter
                spacing: 20
                uniformCellSizes: true
                BarShapeTile { shape: 0; name: Translation.tr("Hug") }
                BarShapeTile { shape: 1; name: Translation.tr("Float") }
                BarShapeTile { shape: 2; name: Translation.tr("Square") }
            }
        }
        ConfigChoiceRow {
            text: Translation.tr("Position")
            description: Translation.tr("The drawers open from there")
            option: "bar.bottom"
            options: [
                { displayName: Translation.tr("Top"), icon: "arrow_upward", value: false },
                { displayName: Translation.tr("Bottom"), icon: "arrow_downward", value: true }
            ]
        }
        SettingRow { // Which screens have it, with more than one (bar.screenList: their names, empty for all of them)
            id: screensRow
            readonly property var screens: Quickshell.screens
            readonly property var listed: Config.options.bar.screenList
            readonly property var shown: screens.map(s => s.name).filter(n => listed.length === 0 || listed.includes(n))
            visible: screens.length > 1
            text: Translation.tr("Screens")
            description: Translation.tr("Which ones have the bar")
            function label(screen) {
                const model = screen.name.startsWith("eDP") ? Translation.tr("Built-in display") : screen.model || screen.name;
                return screens.some(s => s.name !== screen.name && s.model === screen.model) ? `${model} (${screen.name})` : model; // Two alike
            }
            function toggle(name) {
                const connected = screens.map(s => s.name);
                const now = shown.includes(name) ? shown.filter(n => n !== name) : [...shown, name];
                if (now.length === 0) return; // One always keeps it
                const away = listed.filter(n => !connected.includes(n)); // Unplugged ones keep their place
                Config.set("bar.screenList", now.length === connected.length ? [] : [...away, ...now]);
            }
            Repeater {
                model: screensRow.screens
                SelectionGroupButton {
                    required property var modelData
                    segmented: false
                    Layout.fillWidth: false; Layout.fillHeight: false // Its own size, not the row's
                    toggled: screensRow.shown.includes(modelData.name)
                    buttonIcon: toggled ? "check" : ""
                    buttonText: screensRow.label(modelData)
                    onClicked: screensRow.toggle(modelData.name)
                }
            }
        }
        ConfigChoiceRow { // Only with a screen wider than 21:9 connected (GlobalStates.barInsetOn)
            visible: Quickshell.screens.some(s => s.width / Math.max(1, s.height) > 2.5)
            text: Translation.tr("On a wide screen")
            description: Translation.tr("How much of it the bar and its drawers use")
            option: "bar.wideMiddle"
            options: [
                { displayName: Translation.tr("Whole width"), value: "" },
                { displayName: Translation.tr("21:9 middle"), value: "21:9" },
                { displayName: Translation.tr("16:9 middle"), value: "16:9" }
            ]
        }
    }
    ContentSection {
        title: Translation.tr("On the bar")
        icon: "widgets"
        ConfigSpinBox {
            text: Translation.tr("Workspaces")
            description: Translation.tr("How many dots")
            option: "bar.workspaces.shown"
            from: 1
            to: 20
            stepSize: 1
        }
        ConfigSwitch {
            text: Translation.tr("Battery")
            description: Translation.tr("Click it for the time left and what's using power")
            visible: Battery.available
            option: "bar.indicators.battery.show"
        }
        ConfigSwitch {
            text: Translation.tr("Unread count")
            description: Translation.tr("A number on the notification bell")
            option: "bar.indicators.notifications.showUnreadCount"
        }
        ConfigSwitch {
            text: Translation.tr("Screen sharing")
            description: Translation.tr("A red piece while an app shares your screen")
            option: "bar.screenShare"
        }
        ConfigChoiceRow { // Two options in one: the hours, and AM/PM after them
            text: Translation.tr("Time")
            description: Translation.tr("12 or 24 hours, with or without AM/PM")
            currentValue: !/AP/i.test(Config.options.time.format) ? "24" : Config.options.time.showAmPm ? "12 AM/PM" : "12"
            options: [{ displayName: "5:20", value: "12" }, { displayName: "5:20 PM", value: "12 AM/PM" }, { displayName: "17:20", value: "24" }]
            onSelected: choice => {
                Config.set("time.format", choice === "24" ? "HH:mm" : "h:mm AP");
                if (choice !== "24") Config.set("time.showAmPm", choice === "12 AM/PM");
            }
        }
        ConfigChoiceRow {
            text: Translation.tr("Date")
            description: Translation.tr("Day or month first, or no date")
            currentValue: Config.options.bar.showDate ? Config.options.time.dateFormat : ""
            options: ["ddd, dd/MM", "ddd, MM/dd"].map(f => ({ displayName: DateTime.shortDate(new Date(2026, 11, 25), f), value: f }))
                .concat([{ displayName: Translation.tr("Off"), value: "" }])
            onSelected: format => {
                Config.set("bar.showDate", format !== "");
                if (format !== "") Config.set("time.dateFormat", format); // Off keeps the order: the lock screen has it too
            }
        }
        ConfigChoiceRow {
            text: Translation.tr("Clock opens on")
            description: Translation.tr("The page its drawer starts with")
            option: "bar.clockPage"
            options: [
                { displayName: Translation.tr("Today"), value: "today" },
                { displayName: Translation.tr("Week"), value: "week" },
                { displayName: Translation.tr("Month"), value: "month" },
                { displayName: Translation.tr("Last used"), value: "last" }
            ]
        }
        ConfigSwitch {
            text: Translation.tr("Scroll to adjust")
            description: Translation.tr("Brightness on the left side, volume on the right")
            option: "bar.scroll"
        }
    }
    ContentSection {
        title: Translation.tr("Player")
        icon: "music_note"
        ConfigSwitch {
            text: Translation.tr("Show the player")
            description: Translation.tr("In the middle, while something plays")
            option: "media.showOnBar"
        }
        ConfigSwitch {
            text: Translation.tr("Cover's colours")
            description: Translation.tr("Off: the shell's accent")
            option: "media.coverColours"
        }
        ConfigChoiceRow { // Two options in one: the visualizer, else the steps
            visible: Config.options.media.showOnBar
            text: Translation.tr("At its end")
            description: Translation.tr("Without the track there, it's a ring round the cover")
            currentValue: Config.options.media.barVisualizer ? "visualizer" : Config.options.media.barSteps ? "track" : ""
            options: [
                { displayName: Translation.tr("Track"), icon: "linear_scale", value: "track" },
                { displayName: Translation.tr("Visualizer"), icon: "graphic_eq", value: "visualizer" },
                { displayName: Translation.tr("Nothing"), value: "" }
            ]
            onSelected: choice => {
                Config.set("media.barVisualizer", choice === "visualizer");
                if (choice !== "visualizer") Config.set("media.barSteps", choice === "track");
            }
        }
        ConfigSwitch {
            text: Translation.tr("Moving track")
            description: Translation.tr("In the media panel, the track moves with the sound")
            option: "media.trackMoves"
        }
    }
    ContentSection {
        title: Translation.tr("System tray")
        icon: "more_horiz"
        ConfigSwitch {
            text: Translation.tr("Hide idle icons")
            description: Translation.tr("Ones with nothing to show right now")
            option: "bar.tray.filterPassive"
        }
        ConfigSwitch {
            text: Translation.tr("Show unread notifications")
            description: Translation.tr("An app with something new gets a red dot, and stays out when the tray is folded")
            option: "bar.tray.showUnread"
        }
        ConfigSwitch {
            text: Translation.tr("Monochrome icons")
            description: Translation.tr("In one colour, to match the shell")
            option: "bar.tray.monochromeIcons"
        }
    }
    ContentSection {
        title: Translation.tr("Dock")
        icon: "dock_to_bottom"
        ConfigSwitch {
            text: Translation.tr("Show the dock")
            option: "dock.enable"
            description: Translation.tr("Running and pinned apps along the bottom")
        }
        ConfigSwitch {
            text: Translation.tr("Keep it open at login")
            description: Translation.tr("Off: hidden until you call it up")
            visible: Config.options.dock.enable
            option: "dock.pinnedOnStartup"
        }
        ConfigSwitch {
            text: Translation.tr("Show it on hover")
            description: Translation.tr("Point at the screen's bottom edge")
            visible: Config.options.dock.enable
            option: "dock.hoverToReveal"
        }
        ConfigSpinBox {
            text: Translation.tr("Hover area height")
            description: Translation.tr("How close the pointer has to be")
            visible: Config.options.dock.enable && Config.options.dock.hoverToReveal
            option: "dock.hoverRegionHeight"
            suffix: "px"
            from: 1
            to: 50
            stepSize: 1
        }
        ConfigSpinBox {
            text: Translation.tr("Height")
            visible: Config.options.dock.enable
            option: "dock.height"
            suffix: "px"
            from: 40
            to: 120
            stepSize: 5
        }
        ConfigSwitch {
            text: Translation.tr("Monochrome icons")
            description: Translation.tr("In one colour, to match the shell")
            visible: Config.options.dock.enable
            option: "dock.monochromeIcons"
        }
    }
}
