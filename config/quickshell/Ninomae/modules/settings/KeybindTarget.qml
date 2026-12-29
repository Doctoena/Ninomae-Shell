pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * What one of your own shortcuts opens (Settings → Keybinds): a field, and tiles under it. Empty, those are the apps you
 * use most. As you type they're the apps it could be, then opening it as a website or folder, or running it. The first
 * is chosen as you go, a click takes another. The page (`owner`) keeps the choice: `target`, its name and its command.
 */
ColumnLayout {
    id: root
    required property var owner
    property bool sites: true // Offers websites and folders too
    property bool commands: true
    property var without: [] // Apps not to offer: they're on the page's list already
    signal picked(var tile) // One was clicked, or Enter took the first
    readonly property string typed: owner.newTarget?.typed ?? ""
    readonly property int across: width >= 1100 ? 10 : width >= 720 ? 7 : 4
    readonly property var apps: Array.from(AppSearch.list).filter(e => !e.noDisplay && e.command.length > 0 && !root.without.includes(e.id))
        .map(e => ({ entry: e, score: AppSearch.usageScore(e) })).sort((a, b) => b.score - a.score).map(a => a.entry)
    readonly property var tiles: root.offers(root.typed)
    spacing: 8

    function quoted(text) { return /^[\w@%+=:,.\/-]+$/.test(text) ? text : "'" + text.replace(/'/g, "'\\''") + "'"; }
    function appTile(entry) {
        const command = entry.command.map(root.quoted).join(" ");
        return { kind: "app", app: entry.id, label: entry.name, name: entry.name, symbol: "", picture: KeybindInfo.appIcon(entry.id),
            command: (entry.workingDirectory ? `cd ${root.quoted(entry.workingDirectory)} && ` : "") + (entry.runInTerminal ? Config.options.apps.terminal + " " : "") + command };
    }
    function offers(text) {
        const typed = text.trim();
        if (typed === "") {
            const list = root.apps.slice(0, root.across === 10 ? 10 : root.across * 2);
            const chosen = root.apps.find(e => e.id === root.owner.newTarget?.app); // Not among them: first
            if (chosen && !list.includes(chosen)) list.splice(0, list.length, chosen, ...list.slice(0, -1));
            return list.map(root.appTile);
        }
        const q = typed.toLowerCase();
        const starts = e => e.name.toLowerCase().startsWith(q);
        let found = root.apps.filter(e => e.name.toLowerCase().includes(q));
        found = [...found.filter(starts), ...found.filter(e => !starts(e))];
        if (found.length === 0) found = AppSearch.typoMatches(typed, root.apps, e => [e.name]);
        const out = [];
        const link = /^https?:\/\/\S+$/i.test(typed), site = link || /^[\w-]+(\.[\w-]+)*\.[a-z]{2,}(:\d+)?([\/?#]\S*)?$/i.test(typed);
        if (root.sites && site) out.push({ kind: "web", label: Translation.tr("Open website"), name: typed.replace(/^https?:\/\/(www\.)?/i, "").replace(/\/$/, ""), symbol: "language",
            command: "xdg-open " + root.quoted(link ? typed : "https://" + typed) });
        if (root.sites && /^(~|\/)/.test(typed)) out.push({ kind: "folder", label: Translation.tr("Open folder or file"), name: typed.replace(/\/+$/, "").split("/").pop() || typed, symbol: "folder",
            command: "xdg-open " + (/^~(\/|$)/.test(typed) ? "~" + (typed.length > 2 ? "/" + root.quoted(typed.slice(2)) : "") : root.quoted(typed)) }); // ~ only means home outside quotes
        if (root.commands) out.push({ kind: "command", label: Translation.tr("Run command"), name: typed, symbol: "terminal", command: typed });
        return [...found.slice(0, root.across - out.length).map(root.appTile), ...out];
    }
    function isChosen(tile) {
        const now = root.owner.newTarget;
        return now !== null && now.kind === tile.kind && (tile.kind !== "app" || now.app === tile.app);
    }

    ChipField {
        Layout.fillWidth: true
        icon: "search"
        pencil: false
        placeholderText: root.sites ? Translation.tr("Search your apps, or type a website, a folder or a command")
            : root.commands ? Translation.tr("Search your apps, or type a command") : Translation.tr("Search your apps")
        text: root.typed
        onAccepted: if (root.owner.newTarget?.kind === "app") root.picked(root.owner.newTarget)
        onTextEdited: {
            const now = text.replace(/\n/g, "");
            if (now.trim() !== "") root.owner.choose(root.offers(now)[0] ?? { kind: "none", name: "", command: "" }, now);
            else if (root.owner.newTarget?.kind === "app") root.owner.choose(root.owner.newTarget, "");
            else root.owner.choose(null, "");
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: root.across
        columnSpacing: 4
        rowSpacing: 4
        uniformCellWidths: true
        Repeater { // Holds the columns to the same width, however few are found
            model: root.across
            Item {
                required property int index
                Layout.row: 0
                Layout.column: index
                Layout.fillWidth: true
            }
        }
        Repeater {
            model: root.tiles
            RippleButton {
                id: tile
                required property var modelData
                required property int index
                readonly property bool on: root.isChosen(modelData)
                Layout.row: 1 + Math.floor(index / root.across)
                Layout.column: index % root.across
                Layout.fillWidth: true
                implicitWidth: 0
                implicitHeight: 88
                padding: 0
                horizontalPadding: 0 // Qt adds 2 px at the sides, which the outline showed
                buttonRadius: Appearance.rounding.inWell
                colBackground: on ? Appearance.colors.colLayer3Accent : Appearance.ink(0.04)
                colBackgroundHover: on ? Appearance.colors.colLayer3AccentHover : Appearance.ink(0.09)
                onClicked: {
                    root.owner.choose(modelData, root.typed);
                    root.picked(modelData);
                }
                contentItem: Item {
                    KeybindIcon {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 13 }
                        size: 36
                        symbol: tile.modelData.symbol
                        picture: tile.modelData.picture ?? ""
                    }
                    StyledText {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 9 }
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: tile.modelData.label
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: tile.on ? Font.DemiBold : Font.Normal
                        color: tile.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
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
        }
    }
}
