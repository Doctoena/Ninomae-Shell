import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
// Settings → Search: what app search finds, where its web searches go and the prefixes that search one kind of thing
ContentPage {
    id: page
    // A search prefix as a settings row: its name on the left, its character in a small lit chip on the right (the
    // key-cap font). One the same as another's turns red and says whose
    readonly property var prefixNames: ({ app: Translation.tr("Apps"), action: Translation.tr("Actions"), clipboard: Translation.tr("Clipboard"),
        emojis: Translation.tr("Emoji"), math: Translation.tr("Calculator"), shellCommand: Translation.tr("Run a command"), webSearch: Translation.tr("Web search") })
    function clashWith(key) {
        const mine = Config.options.search.prefix[key];
        if (!mine) return "";
        const other = Object.keys(page.prefixNames).find(k => k !== key && Config.options.search.prefix[k] === mine);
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
                Rectangle { // A glass disc, as the settings' buttons
                    anchors.fill: parent
                    radius: height / 2
                    color: Appearance.ink(prefixField.activeFocus ? 0.09 : 0.04)
                    GlassFinish { radius: parent.radius; hovered: prefixField.hovered }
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
        ConfigChoiceRow {
            text: Translation.tr("Search the web with")
            description: Translation.tr("Where a web search from app search goes")
            option: "search.engineBaseUrl"
            options: [
                { displayName: "Google", value: "https://www.google.com/search?q=" },
                { displayName: "DuckDuckGo", value: "https://duckduckgo.com/?q=" },
                { displayName: "Brave", value: "https://search.brave.com/search?q=" },
                { displayName: "Bing", value: "https://www.bing.com/search?q=" }
            ]
        }
        ContentSubsection {
            title: Translation.tr("Prefixes")
            tooltip: Translation.tr("Start a search with one of these to search only that kind of thing")
            GridLayout { // Two to a row: seven rows of one character each were long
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
            }
        }
    }
}
