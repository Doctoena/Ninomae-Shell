pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * The apps things open in (Settings → Advanced), as tiles: yours, with their shortcuts, beside what files open in, then
 * what the shell's own buttons open. A click on one shows what could take its place, across the whole width under them.
 */
ColumnLayout {
    id: root
    property string opened: "" // The kind whose choices show
    property var openedTile: null
    property bool searching: false // "Another app": the search for one
    property var newTarget: null // What it has found (KeybindTarget's)
    readonly property var now: DefaultApps.kinds[opened] ?? null
    readonly property bool wide: width >= 1100
    readonly property bool shellKind: ["taskManager", "volumeMixer", "network", "bluetooth"].includes(opened)
    spacing: parent?.spacing ?? 14

    function toggle(tile) {
        root.searching = false;
        root.newTarget = null;
        root.openedTile = root.opened === tile.kind ? null : tile;
        root.opened = root.openedTile?.kind ?? "";
    }
    function choose(target, typed) { root.newTarget = target ? Object.assign({}, target, { typed: typed }) : null; } // For KeybindTarget
    function use(id, command) {
        DefaultApps.choose(root.opened, id, command);
        root.searching = false;
        root.newTarget = null;
    }

    component AppTile: RippleButton {
        id: tile
        required property string kind
        required property string name
        required property string symbol
        property string about: "" // What it's for, over its choices
        property string shortcut: "" // By its description in keybinds.lua
        readonly property var now: DefaultApps.kinds[kind] ?? null
        readonly property string app: DefaultApps.nameOf(kind)
        readonly property bool on: root.opened === kind
        readonly property var combo: { // Only when it's short enough to go beside the name
            const part = shortcut !== "" ? KeybindInfo.partOf(shortcut) : null;
            return part && !part.off && part.combos.length === 1 ? part.combos[0] : null;
        }
        Layout.fillWidth: true
        implicitWidth: 0
        implicitHeight: 68
        padding: 0
        horizontalPadding: 0 // Qt adds 2 px at the sides, which the outline showed
        buttonRadius: Appearance.rounding.inWell
        colBackground: on ? Appearance.colors.colLayer3Accent : Appearance.ink(0.04)
        colBackgroundHover: on ? Appearance.colors.colLayer3AccentHover : Appearance.ink(0.09)
        onClicked: root.toggle(tile)
        contentItem: Item {
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 12 }
                spacing: 12
                KeybindIcon {
                    size: 38
                    symbol: tile.symbol
                    picture: tile.now?.id ? KeybindInfo.appIcon(tile.now.id) : ""
                    opacity: tile.app !== "" ? 1 : Appearance.fadeOff
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: tile.name
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: tile.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: tile.app || (tile.now ? Translation.tr("Not chosen") : "")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: tile.app !== "" ? Appearance.colors.colSubtextGlass : Appearance.colors.colPrimary
                    }
                }
                Row {
                    visible: tile.combo !== null && tile.combo.mods.length <= 2 && tile.width >= 230
                    spacing: 3
                    Repeater {
                        model: tile.combo ? [...tile.combo.mods, tile.combo.key] : []
                        KeyChip {
                            required property string modelData
                            key: HyprlandKeybinds.chipText(modelData)
                            symbol: HyprlandKeybinds.chipIcon(modelData)
                        }
                    }
                }
            }
            Rectangle {
                anchors.fill: parent
                visible: tile.on
                radius: Appearance.rounding.inWell
                color: "transparent"
                border { width: 1.5; color: Appearance.colors.colPrimary }
            }
        }
    }
    component Tiles: GridLayout {
        Layout.fillWidth: true
        Layout.margins: 6
        columnSpacing: 4
        rowSpacing: 4
        uniformCellWidths: true
    }

    // A choice: an app, one to install (`get`), or the search for another
    component ChoiceTile: RippleButton {
        id: choice
        property string name
        property string app: ""
        property string symbol: "terminal"
        property bool on: false
        property bool get: false
        Layout.fillWidth: true
        implicitWidth: 0
        implicitHeight: 88
        padding: 0
        horizontalPadding: 0 // Qt adds 2 px at the sides, which the outline showed
        buttonRadius: Appearance.rounding.inWell
        colBackground: on ? Appearance.colors.colLayer3Accent : Appearance.ink(0.05)
        colBackgroundHover: on ? Appearance.colors.colLayer3AccentHover : Appearance.ink(0.1)
        contentItem: Item {
            KeybindIcon {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 13 }
                size: 36
                symbol: choice.symbol
                picture: choice.app !== "" ? KeybindInfo.appIcon(choice.app) : ""
            }
            StyledText {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 9 }
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: choice.name
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: choice.on ? Font.DemiBold : Font.Normal
                color: choice.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            }
            Rectangle {
                visible: choice.get
                anchors { top: parent.top; right: parent.right; margins: 7 }
                width: 20
                height: 20
                radius: 10
                color: Appearance.colors.colPrimary
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "download"
                    iconSize: 14
                    color: Appearance.colors.colOnPrimary
                }
            }
            Rectangle {
                anchors.fill: parent
                visible: choice.on
                radius: Appearance.rounding.inWell
                color: "transparent"
                border { width: 1.5; color: Appearance.colors.colPrimary }
            }
        }
    }
    component Choices: ContentSection {
        title: root.openedTile?.name ?? ""
        ColumnLayout { // One row to the section: no hairlines between its parts
            Layout.fillWidth: true
            spacing: 0
            StyledText {
                Layout.margins: 12
                Layout.bottomMargin: 0
                visible: text !== ""
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: DefaultApps.installing !== "" && DefaultApps.installing === root.opened ? Translation.tr("Installing. Answer dnf in the terminal, and it's chosen once it's done")
                    : root.openedTile?.about ?? ""
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtextGlass
            }
            GridLayout {
                id: grid
                readonly property var tiles: (root.now?.options ?? []).map(o => ({ app: o.id, name: DefaultApps.entry(o.id)?.name || o.id || o.command.split(" ")[0].split("/").pop(), command: o.command }))
                    .concat((root.now?.get ?? []).map(g => ({ get: g.package, name: Translation.tr("Get %1").arg(g.name) })), [{ other: true, name: Translation.tr("Another app") }])
                Layout.fillWidth: true
                Layout.margins: 12
                columns: width >= 1100 ? 8 : width >= 720 ? 6 : 4
                columnSpacing: 4
                rowSpacing: 4
                uniformCellWidths: true
                Repeater { // Holds the columns to the same width
                    model: grid.columns
                    Item {
                        required property int index
                        Layout.row: 0
                        Layout.column: index
                        Layout.fillWidth: true
                    }
                }
                Repeater {
                    model: grid.tiles
                    ChoiceTile {
                        required property var modelData
                        required property int index
                        Layout.row: 1 + Math.floor(index / grid.columns)
                        Layout.column: index % grid.columns
                        name: modelData.name
                        app: modelData.app ?? ""
                        symbol: modelData.other ? "search" : root.openedTile?.symbol ?? ""
                        get: modelData.get !== undefined
                        on: modelData.other ? root.searching : !root.searching && modelData.app !== undefined && modelData.app === root.now?.id && (modelData.app !== "" || modelData.command === root.now.command)
                        onClicked: {
                            if (modelData.other) root.searching = !root.searching;
                            else if (modelData.get) DefaultApps.install(root.opened, modelData.get);
                            else root.use(modelData.app, modelData.command);
                        }
                    }
                }
            }
            Loader {
                Layout.fillWidth: true
                Layout.margins: 12
                active: root.searching
                visible: active
                sourceComponent: ColumnLayout {
                    spacing: 12
                    KeybindTarget {
                        Layout.fillWidth: true
                        owner: root
                        sites: false
                        commands: DefaultApps.options[root.opened] !== undefined && root.opened !== "terminal"
                    }
                    RippleButtonWithIcon {
                        enabled: root.newTarget !== null && root.newTarget.kind !== "none"
                        opacity: enabled ? 1 : Appearance.fadeOff
                        materialIcon: "check"
                        mainText: enabled ? Translation.tr("Use %1").arg(root.newTarget.name) : Translation.tr("Use it")
                        onClicked: {
                            const target = root.newTarget;
                            root.use(target.app ?? "", root.opened === "terminal" ? target.command + " -e" : target.command);
                        }
                    }
                }
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: root.wide ? 2 : 1
        columnSpacing: 14
        rowSpacing: root.spacing
        uniformCellWidths: true
        ContentSection {
            title: Translation.tr("Your apps")
            Tiles {
                columns: 2
                AppTile {
                    kind: "browser"
                    name: Translation.tr("Browser")
                    symbol: "language"
                    about: Translation.tr("Opens links and web pages")
                }
                AppTile {
                    kind: "files"
                    name: Translation.tr("Files")
                    symbol: "folder"
                    about: Translation.tr("Opens folders, and its shortcut")
                    shortcut: "Apps: File manager"
                }
                AppTile {
                    kind: "terminal"
                    name: Translation.tr("Terminal")
                    symbol: "terminal"
                    about: Translation.tr("Its shortcut, and where the shell runs commands")
                    shortcut: "Apps: Terminal"
                }
                AppTile {
                    kind: "code"
                    name: Translation.tr("Code")
                    symbol: "code"
                    about: Translation.tr("What its shortcut opens")
                    shortcut: "Apps: Code editor"
                }
                AppTile {
                    kind: "text"
                    name: Translation.tr("Text")
                    symbol: "edit_note"
                    about: Translation.tr("Opens text files, and its shortcut")
                    shortcut: "Apps: Text editor"
                }
                AppTile {
                    kind: "office"
                    name: Translation.tr("Office")
                    symbol: "description"
                    about: Translation.tr("Opens documents, spreadsheets and presentations, and its shortcut")
                    shortcut: "Apps: Office software"
                }
            }
        }
        ContentSection {
            title: Translation.tr("What files open in")
            Tiles {
                columns: 2
                AppTile {
                    kind: "pictures"
                    name: Translation.tr("Pictures")
                    symbol: "image"
                }
                AppTile {
                    kind: "videos"
                    name: Translation.tr("Videos")
                    symbol: "movie"
                }
                AppTile {
                    kind: "music"
                    name: Translation.tr("Music")
                    symbol: "music_note"
                }
                AppTile {
                    kind: "pdf"
                    name: Translation.tr("PDFs")
                    symbol: "picture_as_pdf"
                }
                AppTile {
                    kind: "archives"
                    name: Translation.tr("Archives")
                    symbol: "folder_zip"
                    about: Translation.tr("Zip files and the like")
                }
                AppTile {
                    kind: "email"
                    name: Translation.tr("Email")
                    symbol: "mail"
                    about: Translation.tr("Opens email addresses")
                }
            }
        }
    }
    Loader {
        Layout.fillWidth: true
        Layout.topMargin: 14 // As a section's own, which a Loader leaves out
        active: root.opened !== "" && !root.shellKind
        visible: active
        sourceComponent: Choices {}
    }
    ContentSection {
        title: Translation.tr("What the shell opens")
        Tiles {
            columns: root.wide ? 4 : 2
            AppTile {
                kind: "taskManager"
                name: Translation.tr("Task manager")
                symbol: "monitoring"
                about: Translation.tr("From Tasks in the power menu, and its shortcut")
                shortcut: "Apps: Task manager"
            }
            AppTile {
                kind: "volumeMixer"
                name: Translation.tr("Volume mixer")
                symbol: "tune"
                about: Translation.tr("From Advanced mixer in the control centre")
            }
            AppTile {
                kind: "network"
                name: Translation.tr("Network settings")
                symbol: "lan"
                about: Translation.tr("From the control centre")
            }
            AppTile {
                kind: "bluetooth"
                name: Translation.tr("Bluetooth settings")
                symbol: "bluetooth"
                about: Translation.tr("From the control centre")
            }
        }
    }
    Loader {
        Layout.fillWidth: true
        Layout.topMargin: 14 // As a section's own, which a Loader leaves out
        active: root.shellKind
        visible: active
        sourceComponent: Choices {}
    }
}
