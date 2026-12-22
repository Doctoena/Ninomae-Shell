import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
// Settings → Search: what app search finds, where its web searches go, your Bitwarden vault (services/Vault.qml) and
// the prefixes that search one kind of thing
ContentPage {
    id: page
    readonly property bool vaultOn: Config.options.search.vault.enable
    // This Settings window is its own process: the vault's asked here, once the settings say it's on
    readonly property bool askVault: Config.ready && vaultOn
    onAskVaultChanged: if (askVault) Vault.refresh(true)
    Component.onCompleted: if (askVault) Vault.refresh(true)
    // A search prefix as a settings row: its name on the left, its character in a small lit chip on the right (the
    // key-cap font). One the same as another's turns red and says whose
    readonly property var prefixNames: ({ app: Translation.tr("Apps"), action: Translation.tr("Actions"), clipboard: Translation.tr("Clipboard"),
        emojis: Translation.tr("Emoji"), math: Translation.tr("Calculator"), shellCommand: Translation.tr("Run a command"), webSearch: Translation.tr("Web search"),
        vault: Translation.tr("Vault") })
    function clashWith(key) {
        const mine = Config.options.search.prefix[key];
        if (!mine) return "";
        const other = Object.keys(page.prefixNames).find(k => k !== key && (k !== "vault" || page.vaultOn)
            && Config.options.search.prefix[k] === mine);
        return other ? page.prefixNames[other] : "";
    }
    component PrefixRow: SettingRow {
        id: row
        required property string key // In search.prefix
        required property string about
        readonly property string clash: page.clashWith(key)
        Layout.fillWidth: true
        Layout.preferredWidth: 1 // Two to a row, the same width
        text: page.prefixNames[key]
        description: clash !== "" ? Translation.tr("Clashes with %1").arg(clash) : about
        descriptionColor: clash !== "" ? Appearance.colors.colError : undefined
        TextField {
            id: prefixField
            readonly property color tint: row.clash !== "" ? Appearance.colors.colError : Appearance.colors.colPrimary
            implicitWidth: 44
            implicitHeight: 36
            padding: 0 // The field's own padding sat the character off the chip's middle
            leftPadding: 0
            rightPadding: 0
            topPadding: 0
            bottomPadding: 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            maximumLength: 3
            text: Config.options.search.prefix[row.key]
            onTextEdited: Config.options.search.prefix[row.key] = text
            color: row.clash !== "" ? Appearance.colors.colError : Appearance.colors.colOnLayer1
            font.family: Appearance.font.family.monospace
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.Bold
            selectionColor: Appearance.colors.colSecondaryContainer
            background: Item {
                Rectangle { // A flat disc, as the settings' buttons
                    anchors.fill: parent
                    radius: height / 2
                    color: Appearance.ink(prefixField.activeFocus || prefixField.hovered ? 0.11 : 0.07)
                }
                Rectangle { // A rim: typing, or a clash
                    anchors.fill: parent
                    radius: height / 2
                    color: "transparent"
                    visible: prefixField.activeFocus || row.clash !== ""
                    border { width: 1; color: ColorUtils.transparentize(prefixField.tint, 0.3) }
                }
            }
        }
    }

    ContentSection {
        title: Translation.tr("Results")
        icon: "search"
        spacing: 10
        ConfigSwitch {
            text: Translation.tr("Always offer to run, calculate and search the web")
            option: "search.prefix.showDefaultActionsWithoutPrefix"
            tooltip: Translation.tr("At the end of the results, without typing their prefix")
        }
        ConfigSwitch {
            text: Translation.tr("Forgiving matching")
            option: "search.sloppy"
            tooltip: Translation.tr("Finds results even with typos, but ranks them less tidily")
        }
        ConfigSpinBox {
            text: Translation.tr("Wait before results other than apps")
            tooltip: Translation.tr("Keeps typing smooth")
            option: "search.nonAppResultDelay"
            suffix: "ms"
            from: 0
            to: 500
            stepSize: 5
        }
        SettingRow {
            text: Translation.tr("Search the web with")
            description: Translation.tr("The search link. Your words go where %s is, or at the end")
            ChipField {
                icon: "link"
                Layout.preferredWidth: 320
                placeholderText: "https://duckduckgo.com/?q="
                text: Config.options.search.engineBaseUrl
                onTextChanged: Config.options.search.engineBaseUrl = text.trim()
            }
        }
        ContentSubsection {
            title: Translation.tr("Prefixes")
            tooltip: Translation.tr("Start a search with one of these to search only that kind of thing")
            GridLayout { // Two to a row: eight rows of one character each were long
                Layout.fillWidth: true
                columns: width >= 700 ? 2 : 1
                columnSpacing: 6
                rowSpacing: 6
                PrefixRow { key: "app"; about: Translation.tr("Only apps") }
                PrefixRow { key: "action"; about: Translation.tr("Commands such as /dark or /light") }
                PrefixRow { key: "clipboard"; about: Translation.tr("What you copied lately") }
                PrefixRow { key: "emojis"; about: Translation.tr("Find an emoji by name") }
                PrefixRow { key: "math"; about: Translation.tr("Work something out") }
                PrefixRow { key: "shellCommand"; about: Translation.tr("Run what you type in a shell") }
                PrefixRow { key: "webSearch"; about: Translation.tr("Search the web for what you type") }
                PrefixRow { visible: page.vaultOn; key: "vault"; about: Translation.tr("Only your Bitwarden logins") }
            }
        }
    }

    ContentSection {
        title: Translation.tr("Bitwarden")
        icon: "key"
        spacing: 10
        ConfigSwitch {
            text: Translation.tr("Bitwarden in app search")
            description: Translation.tr("A Vault segment for your logins. Off: no segment, and the shell never looks for Bitwarden")
            option: "search.vault.enable"
        }
        SettingRow { // Your account and where the vault stands: Sync, Lock or Unlock, Change account
            visible: page.vaultOn
            readonly property string st: Vault.vaultState
            readonly property bool ready: st === "locked" || st === "unlocked"
            text: ready ? Vault.email : st === "" ? Translation.tr("Checking your vault") : Translation.tr("Not set up")
            description: st === "unlocked" ? [Translation.tr("Unlocked"), Vault.entries.length === 1 ? Translation.tr("1 login")
                    : Translation.tr("%1 logins").arg(Vault.entries.length), Vault.server].join(" · ")
                : st === "locked" ? [Translation.tr("Locked"), Vault.server].join(" · ")
                : st === "missing" ? Translation.tr("Installs rbw, then logs in to search your logins from app search")
                : st === "setup" ? Translation.tr("Log in to search your logins from app search") : ""
            leading: Rectangle {
                readonly property string st: Vault.vaultState
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: st === "unlocked" ? Appearance.colors.colPrimary : Appearance.ink(0.1)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: parent.st === "unlocked" ? "lock_open" : parent.st === "locked" ? "lock" : "key_off"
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
                visible: Vault.vaultState === "unlocked" || Vault.vaultState === "locked"
                enabled: Vault.working === "" && !Vault.unlocking
                materialIcon: Vault.vaultState === "unlocked" ? "lock" : "lock_open"
                mainText: Vault.vaultState === "unlocked" ? Translation.tr("Lock") : Vault.unlocking ? Translation.tr("Unlocking") : Translation.tr("Unlock")
                onClicked: Vault.vaultState === "unlocked" ? Vault.lock() : Vault.unlock()
            }
            RippleButtonWithIcon {
                visible: Vault.vaultState === "unlocked" || Vault.vaultState === "locked"
                materialIcon: "swap_horiz"
                mainText: Translation.tr("Change account")
                onClicked: Vault.setUp()
            }
            LitButton {
                visible: Vault.vaultState === "setup" || Vault.vaultState === "missing"
                symbol: "login"
                label: Vault.vaultState === "missing" ? Translation.tr("Set up") : Translation.tr("Log in")
                onClicked: Vault.setUp()
            }
        }
        ConfigSwitch {
            visible: page.vaultOn
            text: Translation.tr("Passwords in All")
            description: Translation.tr("The best few logins under your apps, while the vault's unlocked")
            option: "search.vault.inAll"
        }
        ConfigSwitch {
            visible: page.vaultOn
            enabled: Config.options.search.vault.inAll
            text: Translation.tr("Hide them while you share your screen")
            description: Translation.tr("Only the Vault segment shows them then")
            option: "search.vault.hideWhileSharing"
        }
        ConfigComboBox {
            visible: page.vaultOn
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
            visible: page.vaultOn && Vault.vaultState !== "missing" && Vault.vaultState !== ""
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
