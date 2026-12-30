import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Settings → Input: keyboard, mouse, touchpad and the pointer. Saved in the shell config and applied live by
// services/DeviceSettings.qml (which also puts them back after a Hyprland reload)
ContentPage {
    id: page
    readonly property var input: Config.options.input

    // Only show the touchpad section when there is one
    property bool hasTouchpad: false
    Process {
        running: true
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.hasTouchpad = JSON.parse(text).mice.some(m => m.name.includes("touchpad"));
                } catch (e) {}
            }
        }
    }

    ContentSection {
        id: keyboardSection
        title: Translation.tr("Keyboard")
        icon: "keyboard"
        // Layouts: services/KeyboardLayout.qml writes hypr/hyprland/keyboard.lua, and the shortcuts move with it
        readonly property var layoutEntry: KeyboardLayout.layouts.find(l => l.layout === KeyboardLayout.layout)
        Component.onCompleted: { KeyboardLayout.loadLayouts(); KeyboardLayout.refreshLogin(); }
        ConfigComboBox {
            text: Translation.tr("Layout")
            tooltip: Translation.tr("Shortcuts stay on the same keys, wherever the letters move")
            currentValue: KeyboardLayout.layout
            fallbackText: KeyboardLayout.layout
            options: KeyboardLayout.layouts.map(l => ({ displayName: l.name, value: l.layout }))
            onSelected: v => KeyboardLayout.set(v, "")
        }
        ConfigComboBox {
            visible: (keyboardSection.layoutEntry?.variants.length ?? 0) > 0
            text: Translation.tr("Variant")
            description: Translation.tr("Another arrangement of it, like Dvorak")
            currentValue: KeyboardLayout.variant
            fallbackText: KeyboardLayout.variant
            options: [{ displayName: Translation.tr("Standard"), value: "" }]
                .concat((keyboardSection.layoutEntry?.variants ?? []).map(v => ({ displayName: v.name, value: v.variant })))
            onSelected: v => KeyboardLayout.set(KeyboardLayout.layout, v)
        }
        SettingRow {
            visible: KeyboardLayout.loginLayout !== "" && KeyboardLayout.loginLayout !== KeyboardLayout.current
            text: Translation.tr("The login screen uses a different layout")
            tooltip: Translation.tr("Asks for your password, then the login screen uses this layout from the next time it shows")
            RippleButtonWithIcon {
                materialIcon: "sync"
                mainText: Translation.tr("Use this one")
                onClicked: KeyboardLayout.setLoginScreen()
            }
        }
        ConfigSpinBox {
            text: Translation.tr("Repeat rate")
            description: Translation.tr("How fast a held key types")
            suffix: Translation.tr("/ s")
            option: "input.keyboard.repeatRate"
            from: 10
            to: 80
            stepSize: 5
        }
        ConfigSpinBox {
            text: Translation.tr("Delay before repeating")
            description: Translation.tr("How long you hold a key first")
            suffix: "ms"
            option: "input.keyboard.repeatDelay"
            from: 100
            to: 1000
            stepSize: 25
        }
        SettingRow { // Hold a key in the box to feel the two above
            text: Translation.tr("Try it")
            description: Translation.tr("Hold a key in the box to feel both")
            ChipField {
                Layout.preferredWidth: 260 // The controls' column
                icon: "keyboard"
                pencil: false
                placeholderText: Translation.tr("Type here")
            }
        }
        ConfigComboBox {
            text: Translation.tr("Caps Lock key")
            description: Translation.tr("What it does when you press it")
            currentValue: page.input.keyboard.capsLock
            options: [
                { displayName: "Caps Lock", value: "caps" },
                { displayName: "Escape", value: "escape" },
                { displayName: "Ctrl", value: "ctrl" }
            ]
            onSelected: v => Config.options.input.keyboard.capsLock = v
        }
        ConfigSwitch {
            text: Translation.tr("Num Lock on at login")
            description: Translation.tr("The number pad starts on numbers")
            option: "input.keyboard.numlockByDefault"
        }
    }

    SectionPair { // Mouse beside the touchpad
        ContentSection {
            id: mouseSection
            stretch: true // The touchpad has more
            title: Translation.tr("Mouse")
            icon: "mouse"
            readonly property var accelProfiles: [
                { displayName: Translation.tr("Flat"), icon: "trending_flat", value: "flat",
                    about: Translation.tr("the same distance at any speed, often preferred for games.\nAt 0 % speed it matches Windows with \"Enhance pointer precision\" off") },
                { displayName: Translation.tr("Adaptive"), icon: "trending_up", value: "adaptive",
                    about: Translation.tr("the pointer goes further the faster you move") }
            ]
            ConfigSpinBox {
                Layout.fillHeight: true
                text: Translation.tr("Pointer speed")
                description: Translation.tr("0 % is the mouse's own speed")
                option: "input.mouse.sensitivity"
                factor: 100
                suffix: "%"
                from: -100
                to: 100
                stepSize: 5
            }
            ConfigChoiceRow {
                Layout.fillHeight: true
                text: Translation.tr("Acceleration")
                option: "input.mouse.accelProfile"
                options: mouseSection.accelProfiles
                // One line for the chosen one (the column is narrow), both in full on the (i)
                description: Config.options.input.mouse.accelProfile === "flat" ? Translation.tr("The same at any speed, for games")
                    : Translation.tr("Further the faster you move")
                tooltip: mouseSection.accelProfiles.map(a => `${a.displayName}: ${a.about}`).join("\n")
            }
            ConfigSpinBox {
                Layout.fillHeight: true
                text: Translation.tr("Scroll speed")
                description: Translation.tr("How far one notch of the wheel goes")
                option: "input.mouse.scrollFactor"
                factor: 100
                suffix: "%"
                from: 10
                to: 300
                stepSize: 10
            }
            ConfigSwitch {
                Layout.fillHeight: true
                text: Translation.tr("Natural scrolling")
                option: "input.mouse.naturalScroll"
                tooltip: Translation.tr("The page follows the wheel, like on a phone")
            }
            ConfigSwitch {
                Layout.fillHeight: true
                text: Translation.tr("Left-handed")
                option: "input.mouse.leftHanded"
                tooltip: Translation.tr("Swaps the left and right buttons")
            }
        }

        ContentSection {
            visible: page.hasTouchpad
            title: Translation.tr("Touchpad")
            icon: "touchpad_mouse"
            ConfigSwitch {
                text: Translation.tr("Tap to click")
                description: Translation.tr("A light tap on the touchpad clicks")
                option: "input.touchpad.tapToClick"
            }
            ConfigSwitch {
                text: Translation.tr("Tap and drag")
                visible: page.input.touchpad.tapToClick
                option: "input.touchpad.tapAndDrag"
                tooltip: Translation.tr("Tap, then keep your finger down to drag")
            }
            ConfigSwitch {
                text: Translation.tr("Two-finger click to right-click")
                description: Translation.tr("Off: the touchpad's bottom-right corner right-clicks")
                option: "input.touchpad.clickfinger"
            }
            ConfigSwitch {
                text: Translation.tr("Ignore the touchpad while typing")
                description: Translation.tr("Stops your palm from moving the pointer mid-sentence")
                option: "input.touchpad.disableWhileTyping"
            }
            ConfigSpinBox {
                text: Translation.tr("Scroll speed")
                description: Translation.tr("How far a swipe moves the page")
                option: "input.touchpad.scrollFactor"
                factor: 100
                suffix: "%"
                from: 10
                to: 300
                stepSize: 10
            }
            ConfigSwitch {
                text: Translation.tr("Natural scrolling")
                option: "input.touchpad.naturalScroll"
                tooltip: Translation.tr("The page follows your fingers, like on a phone")
            }
        }
    }

    ContentSection { // The pointer itself, whichever moves it
        title: Translation.tr("Pointer")
        icon: "arrow_selector_tool"
        ConfigChoiceRow {
            text: Translation.tr("Size")
            description: Translation.tr("Some apps follow once you log in again")
            option: "input.pointer.size"
            options: [
                { displayName: Translation.tr("Small"), value: 24 },
                { displayName: Translation.tr("Medium"), value: 32 },
                { displayName: Translation.tr("Large"), value: 48 }
            ]
        }
        ConfigSwitch {
            text: Translation.tr("Point to focus")
            description: Translation.tr("The window under the pointer gets your typing. Off: click it first")
            option: "input.pointer.focus"
        }
        ConfigSwitch {
            text: Translation.tr("Hide while typing")
            description: Translation.tr("Comes back when you move the mouse")
            option: "input.pointer.hideWhileTyping"
        }
        ConfigSwitch {
            text: Translation.tr("Hide when still")
            description: Translation.tr("After 5 seconds without moving")
            option: "input.pointer.hideWhenStill"
        }
    }
}
