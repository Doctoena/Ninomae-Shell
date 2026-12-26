import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
// Settings → Search: the characters that search one kind of thing, what app search finds, where its web searches go,
// the clipboard history and your Bitwarden vault (services/Vault.qml)
ContentPage {
    id: page
    readonly property bool vaultOn: Config.options.search.vault.enable
    readonly property bool vaultReady: vaultOn && (Vault.vaultState === "locked" || Vault.vaultState === "unlocked")
    // This Settings window is its own process: the vault's asked here, once the settings say it's on
    readonly property bool askVault: Config.ready && vaultOn
    onAskVaultChanged: if (askVault) Vault.refresh(true)
    Component.onCompleted: {
        if (askVault) Vault.refresh(true);
        Cliphist.refresh();
    }
    ShellState { id: usage; target: "appUsage" }
    // The kinds a search can be only of, each with the character that starts it and something to type after it
    readonly property var kinds: ({
        app: { name: Translation.tr("Apps"), symbol: "grid_view", example: "steam" },
        action: { name: Translation.tr("Actions"), symbol: "settings_suggest", example: "dark" },
        clipboard: { name: Translation.tr("Clipboard"), symbol: "content_paste", example: "link" },
        emojis: { name: Translation.tr("Emoji"), symbol: "mood", example: "smile" },
        math: { name: Translation.tr("Calculator"), symbol: "calculate", example: "12 * 4" },
        shellCommand: { name: Translation.tr("Command"), symbol: "terminal", example: "htop" },
        webSearch: { name: Translation.tr("Web"), symbol: "travel_explore", example: "weather" },
        vault: { name: Translation.tr("Vault"), symbol: "key", example: "github" }
    })
    readonly property var kindKeys: Object.keys(kinds).filter(k => k !== "vault" || vaultOn)
    function clashWith(key) { // The kind that starts with the same character, "" when none does
        const mine = Config.options.search.prefix[key];
        return mine ? kindKeys.find(k => k !== key && Config.options.search.prefix[k] === mine) ?? "" : "";
    }
    // Web search: one of these, or an address of your own
    readonly property var engines: [
        { displayName: "Google", value: "https://www.google.com/search?q=" },
        { displayName: "DuckDuckGo", value: "https://duckduckgo.com/?q=" },
        { displayName: "Brave", value: "https://search.brave.com/search?q=" },
        { displayName: "Bing", value: "https://www.bing.com/search?q=" }
    ]
    property bool ownPicked: false // "My own" chosen, its address not typed yet
    readonly property bool ownEngine: ownPicked || !engines.some(e => e.value === Config.options.search.engineBaseUrl)

    // A kind as a tile: its icon and name, and its character in a chip to type over. Red when another has the same
    component KindTile: Rectangle {
        id: tile
        required property string modelData // In search.prefix
        readonly property var kind: page.kinds[modelData]
        readonly property bool clashes: page.clashWith(modelData) !== ""
        readonly property color tint: clashes ? Appearance.colors.colError : Appearance.colors.colPrimary
        Layout.fillWidth: true
        implicitHeight: 116
        radius: Appearance.rounding.inWell
        color: Appearance.ink(tileHover.hovered || field.activeFocus ? 0.07 : 0.04)
        HoverHandler { id: tileHover; cursorShape: Qt.IBeamCursor }
        TapHandler { onTapped: field.forceActiveFocus() }
        StyledToolTip {
            extraVisibleCondition: false
            alternativeVisibleCondition: tileHover.hovered && !field.activeFocus && field.text !== ""
            text: Translation.tr("Such as %1").arg(`${field.text} ${tile.kind.example}`)
        }
        ColumnLayout {
            anchors { fill: parent; topMargin: 14; bottomMargin: 12; leftMargin: 6; rightMargin: 6 }
            spacing: 4
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: tile.kind.symbol
                iconSize: 24
                fill: 1
                color: tile.tint
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: tile.kind.name
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
            }
            Item { Layout.fillHeight: true }
            TextField {
                id: field
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 52
                implicitHeight: 34
                padding: 0 // The field's own padding sat the character off the chip's middle
                leftPadding: 0
                rightPadding: 0
                topPadding: 0
                bottomPadding: 0
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                maximumLength: 3
                text: Config.options.search.prefix[tile.modelData]
                onTextEdited: Config.options.search.prefix[tile.modelData] = text.trim()
                onActiveFocusChanged: if (activeFocus) selectAll() // The next key replaces it
                onAccepted: focus = false
                Keys.onEscapePressed: focus = false
                color: tile.clashes ? Appearance.colors.colError : Appearance.colors.colOnLayer1
                font.family: Appearance.font.family.monospace
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.Bold
                selectionColor: Appearance.colors.colSecondaryContainer
                selectedTextColor: Appearance.colors.colOnSecondaryContainer
                background: Rectangle { // Rimmed while typing, or on a clash
                    radius: height / 2
                    color: Appearance.ink(field.activeFocus || tileHover.hovered ? 0.11 : 0.07)
                    border { width: field.activeFocus || tile.clashes ? 1 : 0; color: ColorUtils.transparentize(tile.tint, 0.3) }
                }
            }
        }
    }
    component OfferChip: SelectionGroupButton { // One of the things offered under your apps, on or off
        required property string key // In search.offer
        segmented: false
        Layout.fillWidth: false // A button group's first would fill the row
        Layout.fillHeight: false
        toggled: Config.options.search.offer[key]
        onClicked: Config.options.search.offer[key] = !toggled
    }

    ContentSection {
        title: Translation.tr("Shortcuts")
        tooltip: Translation.tr("Start a search with one of these characters to look for only that")
        icon: "keyboard_command_key"
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 6
            spacing: 0
            GridLayout { // All on one line, or four to a line
                Layout.fillWidth: true
                columns: width >= 800 ? page.kindKeys.length : 4
                columnSpacing: 4
                rowSpacing: 4
                uniformCellWidths: true
                Repeater {
                    model: page.kindKeys
                    KindTile {}
                }
            }
            StyledText { // Two with the same character: which
                readonly property string first: page.kindKeys.find(k => page.clashWith(k) !== "") ?? ""
                visible: first !== ""
                Layout.leftMargin: 10
                Layout.topMargin: 12
                Layout.bottomMargin: 8
                text: first === "" ? "" : Translation.tr("%1 and %2 have the same character").arg(page.kinds[first].name).arg(page.kinds[page.clashWith(first)].name)
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colError
            }
        }
    }

    ContentSection {
        title: Translation.tr("Results")
        icon: "search"
        SettingRow {
            text: Translation.tr("Also offer")
            description: Translation.tr("Under your apps, no character needed")
            OfferChip { key: "web"; buttonIcon: "travel_explore"; buttonText: Translation.tr("Web search") }
            OfferChip { key: "math"; buttonIcon: "calculate"; buttonText: Translation.tr("Calculator") }
            OfferChip { key: "command"; buttonIcon: "terminal"; buttonText: Translation.tr("Commands") }
        }
        SettingRow { // An empty search's apps: the shell counts what you open from it
            id: usageRow
            readonly property bool on: Config.options.search.mostUsedFirst
            readonly property int known: usage.value.apps ?? 0
            text: Translation.tr("Most used apps first")
            description: !on ? Translation.tr("A–Z before you type")
                : known === 0 ? Translation.tr("Before you type, once you've opened some")
                : known === 1 ? Translation.tr("Before you type. 1 app counted so far")
                : Translation.tr("Before you type. %1 apps counted so far").arg(known)
            RippleButtonWithIcon {
                visible: usageRow.on && usageRow.known > 0
                materialIcon: "restart_alt"
                mainText: Translation.tr("Start over")
                onClicked: usage.tell("forget")
            }
            StyledSwitch {
                checked: usageRow.on
                onClicked: Config.set("search.mostUsedFirst", !usageRow.on)
            }
        }
        ConfigChoiceRow {
            text: Translation.tr("Search the web with")
            currentValue: page.ownEngine ? "" : Config.options.search.engineBaseUrl
            options: [...page.engines, { displayName: Translation.tr("My own"), value: "" }]
            onSelected: v => {
                page.ownPicked = v === "";
                if (v !== "") Config.options.search.engineBaseUrl = v;
            }
        }
        SettingRow {
            id: ownRow
            property bool wrong: false
            visible: page.ownEngine
            text: Translation.tr("Its address")
            description: wrong ? Translation.tr("That isn't a web address") : Translation.tr("Your words go at the end, or where %s is")
            descriptionColor: wrong ? Appearance.colors.colError : undefined
            ChipField {
                readonly property string at: Config.options.search.engineBaseUrl
                onAtChanged: text = at
                Component.onCompleted: text = at
                icon: "link"
                Layout.preferredWidth: 320
                placeholderText: "https://example.com/search?q="
                onTextEdited: ownRow.wrong = false
                onEditingFinished: { // Kept once it's all typed, and only if it's an address
                    let link = text.trim();
                    if (link !== "" && !/^[a-z]+:/i.test(link)) link = "https://" + link;
                    ownRow.wrong = link !== "" && !/^https?:\/\/[^\s\/]+\.[^\s]+$/i.test(link) && !/^https?:\/\/localhost[:\/]\S*$/i.test(link);
                    if (ownRow.wrong) return;
                    if (link !== "" && link !== at) {
                        page.ownPicked = true; // Also when it's one of the four's
                        Config.options.search.engineBaseUrl = link;
                    }
                    text = at;
                }
            }
        }
        SettingRow { // Sites kept out of web searches: a press takes one off the list
            id: sitesRow
            property bool adding: false
            property bool wrong: false
            text: Translation.tr("Leave out")
            description: wrong ? Translation.tr("That isn't a site") : Translation.tr("Sites you never want in the results")
            descriptionColor: wrong ? Appearance.colors.colError : undefined
            function add(typed) {
                const site = typed.trim().toLowerCase().replace(/^https?:\/\//, "").replace(/^www\./, "").replace(/[\/?#].*$/, "");
                wrong = site !== "" && !/^[^\s.:]+(\.[^\s.:]+)+$/.test(site);
                if (wrong) return;
                const sites = Config.options.search.excludedSites;
                if (site !== "" && !sites.includes(site)) Config.options.search.excludedSites = [...sites, site];
                adding = false;
            }
            Flow {
                id: sites
                // As wide as they are on one line, up to 60 % of the row, then more lines
                readonly property real oneLine: {
                    let w = -spacing;
                    for (const c of children) if (c.visible && c.implicitWidth > 0) w += c.implicitWidth + spacing;
                    return w;
                }
                Layout.preferredWidth: Math.min(Math.ceil(oneLine), sitesRow.width * 0.6)
                spacing: 8
                Repeater {
                    model: Config.options.search.excludedSites
                    RippleButtonWithIcon {
                        required property string modelData
                        materialIcon: "close"
                        mainText: modelData
                        onClicked: Config.options.search.excludedSites = Config.options.search.excludedSites.filter(s => s !== modelData)
                    }
                }
                RippleButtonWithIcon {
                    visible: !sitesRow.adding
                    materialIcon: "add"
                    mainText: Translation.tr("Add")
                    onClicked: {
                        sitesRow.adding = true;
                        siteField.text = "";
                        siteField.forceActiveFocus();
                    }
                }
                ChipField {
                    id: siteField
                    visible: sitesRow.adding
                    implicitWidth: 200
                    icon: "public"
                    pencil: false
                    placeholderText: "example.com"
                    onTextEdited: sitesRow.wrong = false
                    onEditingFinished: if (sitesRow.adding) sitesRow.add(text)
                    Keys.onEscapePressed: {
                        sitesRow.wrong = false;
                        sitesRow.adding = false;
                    }
                }
            }
        }
    }

    ContentSection {
        title: Translation.tr("Clipboard history")
        icon: "content_paste"
        SettingRow { // Clearing asks first
            id: savedRow
            readonly property int saved: Cliphist.entries.length
            readonly property int pictures: Cliphist.entries.filter(e => Cliphist.entryIsImage(e)).length
            property bool asking: false
            text: asking ? Translation.tr("Clear everything you've copied?")
                : saved === 0 ? Translation.tr("Nothing saved") : saved === 1 ? Translation.tr("1 copy saved") : Translation.tr("%1 copies saved").arg(saved)
            description: asking ? Translation.tr("It can't be brought back")
                : pictures === 0 ? "" : pictures === 1 ? Translation.tr("1 of them a picture") : Translation.tr("%1 of them pictures").arg(pictures)
            RippleButtonWithIcon {
                visible: savedRow.asking
                materialIcon: "close"
                mainText: Translation.tr("Cancel")
                onClicked: savedRow.asking = false
            }
            RippleButtonWithIcon {
                visible: savedRow.saved > 0
                materialIcon: "delete"
                mainText: savedRow.asking ? Translation.tr("Clear all") : Translation.tr("Clear")
                onClicked: {
                    if (savedRow.asking) Cliphist.wipe();
                    savedRow.asking = !savedRow.asking;
                }
            }
        }
        ConfigChoiceRow {
            text: Translation.tr("Keep the last")
            description: Translation.tr("With up to 40 pictures. Older ones go the next time you copy")
            option: "search.clipboard.keep"
            options: [100, 300, 1000].map(n => ({ displayName: String(n), value: n }))
        }
    }

    ContentSection {
        title: Translation.tr("Bitwarden")
        icon: "key"
        SettingRow { // On or off, and Set up until you've logged in: the rest shows once you have
            text: Translation.tr("Your logins in app search")
            description: !page.vaultOn || page.vaultReady ? Translation.tr("In a Vault segment")
                : Vault.vaultState === "" ? Translation.tr("Checking your vault")
                : Translation.tr("Not set up yet")
            leading: Rectangle {
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: Appearance.ink(0.08)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "key"
                    iconSize: 18
                    fill: 1
                    color: Appearance.colors.colPrimary
                }
            }
            RippleButtonWithIcon {
                visible: page.vaultOn && (Vault.vaultState === "setup" || Vault.vaultState === "missing")
                materialIcon: "login"
                mainText: Vault.vaultState === "missing" ? Translation.tr("Set up") : Translation.tr("Log in")
                onClicked: Vault.setUp()
            }
            StyledSwitch {
                checked: page.vaultOn
                onClicked: Config.set("search.vault.enable", !page.vaultOn)
            }
        }
        SettingRow { // Your account and where the vault stands: Sync, Lock or Unlock, Change account
            visible: page.vaultReady
            readonly property string st: Vault.vaultState
            text: Vault.email
            description: st === "unlocked" ? [Translation.tr("Unlocked"), Vault.entries.length === 1 ? Translation.tr("1 login")
                    : Translation.tr("%1 logins").arg(Vault.entries.length), Vault.server].join(" · ")
                : [Translation.tr("Locked"), Vault.server].join(" · ")
            leading: Rectangle {
                readonly property string st: Vault.vaultState
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: st === "unlocked" ? Appearance.colors.colPrimary : Appearance.ink(0.1)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: parent.st === "unlocked" ? "lock_open" : "lock"
                    iconSize: 18
                    fill: 1
                    color: parent.st === "unlocked" ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
            }
            RippleButtonWithIcon {
                visible: Vault.vaultState === "unlocked"
                enabled: Vault.working === ""
                materialIcon: "sync"
                mainText: Vault.working === "sync" ? Translation.tr("Syncing") : Translation.tr("Sync")
                onClicked: Vault.sync()
            }
            RippleButtonWithIcon {
                enabled: Vault.working === "" && !Vault.unlocking
                materialIcon: Vault.vaultState === "unlocked" ? "lock" : "lock_open"
                mainText: Vault.vaultState === "unlocked" ? Translation.tr("Lock") : Vault.unlocking ? Translation.tr("Unlocking") : Translation.tr("Unlock")
                onClicked: Vault.vaultState === "unlocked" ? Vault.lock() : Vault.unlock()
            }
            RippleButtonWithIcon {
                materialIcon: "swap_horiz"
                mainText: Translation.tr("Change account")
                onClicked: Vault.setUp()
            }
        }
        ConfigSwitch {
            visible: page.vaultReady
            text: Translation.tr("Passwords in All")
            description: Translation.tr("The best few under your apps, while it's unlocked")
            option: "search.vault.inAll"
        }
        ConfigSwitch {
            visible: page.vaultReady
            enabled: Config.options.search.vault.inAll
            text: Translation.tr("Hide them while you share your screen")
            description: Translation.tr("Only the Vault segment shows them then")
            option: "search.vault.hideWhileSharing"
        }
        ConfigComboBox {
            visible: page.vaultReady
            text: Translation.tr("Clear a copied password after")
            description: Translation.tr("Unless you've copied something else by then")
            icon: "content_paste_off"
            currentValue: Config.options.search.vault.clearAfter
            onSelected: v => Config.options.search.vault.clearAfter = v
            options: [
                { displayName: Translation.tr("15 s"), value: 15 },
                { displayName: Translation.tr("30 s"), value: 30 },
                { displayName: Translation.tr("1 min"), value: 60 },
                { displayName: Translation.tr("Never"), value: 0 }
            ]
        }
        ConfigComboBox { // rbw's own lock timer, kept in its config
            visible: page.vaultReady
            text: Translation.tr("Lock the vault after")
            description: Translation.tr("Unlocking asks for your master password again")
            icon: "lock_clock"
            currentValue: Vault.lockTimeout
            fallbackText: Vault.lockTimeout > 0 ? Translation.tr("%1 min").arg(Math.round(Vault.lockTimeout / 60)) : ""
            onSelected: v => Vault.lockAfter(v)
            options: [
                { displayName: Translation.tr("15 min"), value: 900 },
                { displayName: Translation.tr("1 h"), value: 3600 },
                { displayName: Translation.tr("4 h"), value: 14400 },
                { displayName: Translation.tr("1 day"), value: 86400 }
            ]
        }
    }
}
