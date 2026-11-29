import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Widgets

// An app's volume in the in-game overlay's sound card (OverlayVolume), for all its streams (a browser often has
// several): its icon in a ring, its name and what it is (subtitle: the game, voice chat). The game's own sound shows as
// the game, with its art (gameName, gameArt)
OverlayVolume {
    id: root
    required property var nodes
    readonly property var node: nodes[0]
    property bool game: false
    property string gameName: ""
    property string gameArt: ""
    muted: nodes.every(n => n.audio?.muted ?? false)
    name: game ? (gameName || Translation.tr("The game")) : AppSearch.streamAppName(node)
    value: node.audio?.volume ?? 0
    onMoved: value => nodes.forEach(n => { if (n.audio) n.audio.volume = value; })
    onToggleMute: {
        const mute = !muted;
        nodes.forEach(n => { if (n.audio) n.audio.muted = mute; });
    }
    // The first of its names that has an icon. A Flatpak (Zen) names itself only "Zen"/"zen": its app id, which
    // its icon is installed under, is in the portal's property
    readonly property string iconName: [node.properties["application.icon-name"], node.properties["pipewire.access.portal.app_id"],
        node.properties["application.name"], node.properties["application.process.binary"], node.name]
        .filter(n => n).map(n => AppSearch.guessIcon(n)).find(i => AppSearch.iconExists(i)) ?? ""
    face: Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Appearance.m3colors.m3background
        border { width: 2; color: root.colour }
        ClippingRectangle {
            anchors { fill: parent; margins: 3 }
            radius: width / 2
            color: "transparent"
            Image { // The game's art
                id: gameArtImage
                anchors.fill: parent
                visible: root.game && root.gameArt !== ""
                source: visible ? "file://" + root.gameArt : ""
                fillMode: Image.PreserveAspectCrop // A cover's middle when there's no square icon
                sourceSize.width: 60
                asynchronous: true
            }
        }
        IconImage { // An app's icon, from the icon theme (as the dock's)
            anchors.centerIn: parent
            implicitSize: 20
            visible: !root.game && root.iconName !== ""
            source: visible ? Quickshell.iconPath(root.iconName, "application-x-executable") : ""
        }
        MaterialSymbol { // Nothing to show: the controller for the game, a sound wave for an app
            anchors.centerIn: parent
            visible: root.game ? gameArtImage.status !== Image.Ready : root.iconName === ""
            text: root.game ? "sports_esports" : "graphic_eq"
            iconSize: 18
            color: Appearance.colors.colSubtext
        }
    }
}
