pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * The window rules the setup relies on (Settings → Windows), as six kinds, each a little screen showing what it does.
 * A click on one turns its rules on or off together. Its pencil opens them underneath, to change or turn off one by
 * one (a kind with a single rule opens that), or add your own to: those start with what the kind does. A shipped rule there's no name for here goes with App fixes.
 */
ColumnLayout {
    id: root
    required property var owner // WindowRulesConfig: the editor, and words for a rule
    property string opened: "" // The kind whose rules are listed
    spacing: 2
    readonly property var kinds: {
        const list = [
            { key: "shell", add: Translation.tr("Add a window"), fresh: { float: true, center: true },
                name: Translation.tr("The shell's windows"), icon: "settings", box: [0.56, 0.62],
                about: Translation.tr("Settings, Calendar and the rest float in the middle"), rules: [
                { key: "settings-window", name: Translation.tr("Settings"), icon: "settings" },
                { key: "transparent-settings", name: Translation.tr("See-through Settings"), icon: "opacity" },
                { key: "control-centre", name: Translation.tr("Control centre"), icon: "tune" },
                { key: "calendar", name: Translation.tr("Calendar"), icon: "calendar_month" },
                { key: "screen-recorder", name: Translation.tr("Screen recorder"), icon: "videocam" },
                { key: "welcome", name: Translation.tr("Welcome"), icon: "waving_hand" },
                { key: "shell-conflicts", name: Translation.tr("Shell conflicts"), icon: "warning" }] },
            { key: "dialogs", add: Translation.tr("Add a dialog"), fresh: { float: true, center: true },
                name: Translation.tr("Dialogs"), icon: "folder_open", box: [0.36, 0.42],
                about: Translation.tr("Open, save and pairing windows float"), rules: [
                { key: "file-dialogs", name: Translation.tr("Open and save"), icon: "folder_open" },
                { key: "browser-save-open-dialogs", name: Translation.tr("Browser downloads"), icon: "download" },
                { key: "wallpaper-chooser-size", name: Translation.tr("Choose a wallpaper"), icon: "wallpaper" },
                { key: "kde-portal", name: Translation.tr("KDE file picker"), icon: "folder" },
                { key: "kcm", name: Translation.tr("KDE settings pages"), icon: "display_settings" },
                { key: "plasmawindowed", name: Translation.tr("KDE widgets"), icon: "widgets" },
                { key: "bluedevilwizard", name: Translation.tr("Bluetooth pairing"), icon: "bluetooth" }] },
            { key: "pip", add: Translation.tr("Add an app"), fresh: WindowRules.defaults.find(d => d.name === "picture-in-picture")?.effects ?? {},
                name: Translation.tr("Picture-in-picture"), icon: "play_arrow", box: [0.27, 0.3],
                about: Translation.tr("Small, in the corner, on top of everything"), rules: [
                { key: "picture-in-picture", name: Translation.tr("Picture-in-picture"), icon: "picture_in_picture" }] },
            { key: "fullscreen", add: Translation.tr("Add an app"), fresh: { idle_inhibit: "focus" },
                name: Translation.tr("Fullscreen"), icon: "coffee", box: null,
                about: Translation.tr("Keeps the screen awake"), rules: [
                { key: "idle-inhibit-fullscreen", name: Translation.tr("Fullscreen"), icon: "coffee" }] },
            { key: "games", add: Translation.tr("Add a game"), fresh: { immediate: true },
                name: Translation.tr("Games"), icon: "sports_esports", box: null,
                about: Translation.tr("May tear a little, for less delay"), rules: [
                { key: "tearing-exe", name: Translation.tr("Windows games"), icon: "sports_esports" },
                { key: "tearing-steam-app", name: Translation.tr("Steam games"), icon: "stadia_controller" }] },
            { key: "fixes", add: Translation.tr("Add a fix"), fresh: {},
                name: Translation.tr("App fixes"), icon: "build", box: [0.3, 0.46],
                about: Translation.tr("Steam, JetBrains and menus of older apps"), rules: [
                { key: "steam-launching-dialog", name: Translation.tr("Steam's Starting game window"), icon: "visibility_off",
                    about: Translation.tr("Hidden, as the launcher shows how it's going") },
                { key: "xwayland-no-blur", name: Translation.tr("Menus of older apps"), icon: "blur_off" },
                { key: "jetbrains-focus-fix", name: Translation.tr("JetBrains pop-ups"), icon: "code" }] }
        ];
        const shipped = WindowRules.builtinNames;
        const known = list.reduce((all, kind) => all.concat(kind.rules.map(r => r.key)), []);
        list[5].rules = list[5].rules.concat(shipped.filter(n => !known.includes(n))
            .map(n => ({ key: n, name: root.owner.target(WindowRules.defaults.find(d => d.name === n)), icon: "select_window" })));
        for (const kind of list) kind.rules = kind.rules.filter(r => shipped.includes(r.key));
        return list.filter(kind => kind.rules.length > 0);
    }
    readonly property var openedKind: kinds.find(k => k.key === opened) ?? null
    function yours(key) { return WindowRules.rules.map((rule, index) => ({ rule: rule, index: index })).filter(item => item.rule.kind === key && !item.rule.builtin); }
    readonly property bool addingHere: owner.editing === -1 && owner.newKind !== "" && owner.newKind === opened
    function indexOf(name) { return WindowRules.rules.findIndex(r => r.name === name && r.builtin); }
    function toggleOpen(key) {
        root.owner.editing = -2;
        root.opened = root.opened === key ? "" : key;
        const rules = root.openedKind?.rules ?? [];
        if (rules.length === 1 && root.yours(key).length === 0 && root.indexOf(rules[0].key) >= 0) root.owner.edit(root.indexOf(rules[0].key));
    }

    component KindTile: RippleButton {
        id: tile
        required property var modelData
        readonly property var names: modelData.rules.map(r => r.key)
        readonly property var yours: root.yours(modelData.key)
        readonly property int count: names.length + yours.length
        readonly property int running: names.filter(n => WindowRules.shippedOn(n)).length + yours.filter(item => item.rule.enabled !== false).length
        readonly property bool on: running > 0
        readonly property bool some: on && running < count
        readonly property bool open: root.opened === modelData.key
        Layout.fillWidth: true
        implicitHeight: screen.height + 80
        padding: 0
        buttonRadius: Appearance.rounding.inWell
        colBackground: on ? Appearance.colors.colLayer3Accent : Appearance.ink(0.04)
        colBackgroundHover: on ? Appearance.colors.colLayer3AccentHover : Appearance.ink(0.09)
        onClicked: WindowRules.setShippedOn(names, running < count, modelData.key)
        contentItem: Item {
            ClippingRectangle {
                id: screen
                x: 6
                y: 6
                width: parent.width - 12
                height: Math.round(width * 0.5)
                radius: Appearance.rounding.inWell - 4
                color: Appearance.colors.colLayer0
                opacity: tile.on ? 1 : Appearance.fadeOff
                readonly property var box: tile.modelData.box // The window's part of it. None: all of it
                StyledImage {
                    anchors.fill: parent
                    source: Config.wallpaperPath
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 400 // Fixed: never bound to a size that changes
                }
                Rectangle { // The bar
                    visible: screen.box !== null
                    x: 5
                    y: 5
                    width: parent.width - 10
                    height: 8
                    radius: 4
                    color: Appearance.colors.colLayer0
                    opacity: 0.92
                }
                Repeater { // The windows under it
                    model: screen.box !== null ? 2 : 0
                    Rectangle {
                        required property int index
                        x: 5 + index * (screen.width / 2 - 3)
                        y: 18
                        width: screen.width / 2 - 7
                        height: screen.height - 23
                        radius: 6
                        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.4)
                    }
                }
                Rectangle { // The one it's about
                    readonly property bool corner: tile.modelData.key === "pip"
                    width: (screen.box?.[0] ?? 1) * screen.width
                    height: (screen.box?.[1] ?? 1) * screen.height
                    x: corner ? screen.width - width - 9 : (screen.width - width) / 2
                    y: corner ? screen.height - height - 9 : (screen.height - height) / 2 + (screen.box ? 6 : 0)
                    radius: screen.box ? 7 : 0
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0, screen.box ? 0.05 : 0.25)
                    border { width: screen.box ? 2 : 0; color: Appearance.colors.colPrimary }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: tile.modelData.icon
                        iconSize: Math.min(40, parent.height * 0.5)
                        fill: 1
                        color: Appearance.colors.colPrimary
                    }
                }
            }
            ColumnLayout {
                anchors { left: parent.left; right: parent.right; top: screen.bottom; leftMargin: 12; rightMargin: 8; topMargin: 4 }
                spacing: 0
                RowLayout {
                    spacing: 2
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: tile.modelData.name
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: tile.on ? Font.DemiBold : Font.Normal
                        color: tile.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                    }
                    RuleAction {
                        symbol: tile.open ? "expand_less" : "edit"
                        lit: tile.hovered || tile.open
                        tip: tile.open ? Translation.tr("Close") : Translation.tr("Change them one by one, or add your own")
                        onClicked: root.toggleOpen(tile.modelData.key)
                    }
                    MaterialSymbol {
                        Layout.rightMargin: 4
                        text: !tile.on ? "circle" : tile.some ? "do_not_disturb_on" : "check_circle" // Some: a dash
                        fill: tile.on ? 1 : 0
                        iconSize: 20
                        color: tile.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.rightMargin: 4
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: tile.some ? Translation.tr("%1 of %2 on").arg(tile.running).arg(tile.count) : tile.modelData.about
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
            }
            Rectangle { // Its rules are underneath: rimmed
                anchors.fill: parent
                visible: tile.open
                radius: Appearance.rounding.inWell
                color: "transparent"
                border { width: 1.5; color: Appearance.colors.colPrimary }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: width >= 1000 ? 6 : 3
        columnSpacing: 2
        rowSpacing: 2
        uniformCellWidths: true
        Repeater {
            model: root.kinds
            KindTile {}
        }
    }
    Repeater { // The opened kind's rules
        model: root.openedKind?.rules ?? []
        Loader {
            id: slot
            required property var modelData
            readonly property int ruleIndex: root.indexOf(modelData.key)
            readonly property bool settingsRow: true
            Layout.fillWidth: true
            sourceComponent: ruleIndex >= 0 ? listed : gone
            Component {
                id: listed
                WindowRuleRow {
                    stackItem: slot
                    owner: root.owner
                    modelData: ({ rule: WindowRules.rules[slot.ruleIndex] ?? {}, index: slot.ruleIndex })
                    name: slot.modelData.name
                    about: slot.modelData.about ?? ""
                    plain: true
                    symbol: slot.modelData.icon
                }
            }
            Component { // Removed before: on brings it back
                id: gone
                ConfigSwitch {
                    stackItem: slot
                    text: slot.modelData.name
                    description: Translation.tr("Removed")
                    checked: false
                    onCheckedChanged: if (checked) WindowRules.setShippedOn([slot.modelData.key], true)
                }
            }
        }
    }
    Repeater { // Yours of that kind
        model: root.openedKind ? root.yours(root.opened) : []
        WindowRuleRow {
            readonly property var titles: root.owner.titleList(modelData.rule.match?.title) ?? []
            owner: root.owner
            name: titles.length > 0 && !modelData.rule.match?.class ? titles.map(root.owner.titleName).join(", ") : ""
        }
    }
    SettingRow {
        visible: root.addingHere
        text: root.openedKind?.add ?? ""
        description: root.opened === "fixes" ? Translation.tr("Choose what it does") : Translation.tr("Starts out like the ones above. Change what you like")
    }
    Loader {
        Layout.fillWidth: true
        readonly property bool settingsRow: true
        active: root.addingHere
        visible: active
        sourceComponent: WindowRuleEditor { owner: root.owner }
    }
    SettingsCard {
        visible: (root.openedKind !== null && !root.addingHere) || WindowRules.builtinChanged
        padding: 10
        RowLayout {
            spacing: 8
            RippleButtonWithIcon {
                visible: root.openedKind !== null && !root.addingHere
                materialIcon: "add"
                mainText: root.openedKind?.add ?? ""
                onClicked: root.owner.add(root.opened, root.openedKind.fresh)
            }
            RippleButtonWithIcon {
                visible: WindowRules.builtinChanged
                materialIcon: "undo"
                mainText: Translation.tr("Put them back as they came")
                onClicked: {
                    root.owner.editing = -2;
                    WindowRules.restoreBuiltin();
                }
            }
        }
    }
}
